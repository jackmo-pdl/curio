/**
 * Curio Direct .dmg Online License Server (Cloudflare Worker / Web Standards Runtime)
 *
 * Powers online licensing for the Direct .dmg edition while the Mac App Store edition uses StoreKit 2 IAP.
 * Required Secret Environment Variables:
 *   - STRIPE_SECRET_KEY          (sk_live_...)
 *   - STRIPE_PRICE_ID            (price_... for $12.99 one-time Curio Pro Lifetime)
 *   - STRIPE_WEBHOOK_SECRET      (whsec_...)
 *   - CURIO_LICENSE_PRIVATE_KEY  (32-byte raw Ed25519 seed in Base64, generated via `swift scripts/manage_licenses.swift keygen`)
 * Optional Secret Environment Variables (for Curio Catalog & Brave Image Search Proxy):
 *   - BRAVE_SEARCH_API_KEY       (Brave Search Image API X-Subscription-Token for GET /brave/images)
 * Optional KV Namespace Binding:
 *   - LICENSES_KV                (maps order/session codes -> signed CURIO1-... tokens)
 */

const PRODUCT_ID = "com.curiodb.app.pro.lifetime";

function toBase64URL(bytes) {
  let binary = "";
  const arr = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
  for (let i = 0; i < arr.length; i++) binary += String.fromCharCode(arr[i]);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

function fromBase64(b64) {
  const bin = atob(b64);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

/**
 * Wraps a 32-byte raw Ed25519 private key seed in PKCS#8 ASN.1 DER so standard WebCrypto can import it,
 * producing signatures 100% compatible with Swift CryptoKit `Curve25519.Signing`.
 */
async function importEd25519PrivateKey(rawSeedBase64) {
  const seed = fromBase64(rawSeedBase64);
  if (seed.length !== 32) throw new Error("Expected 32-byte Ed25519 seed");
  const pkcs8Header = new Uint8Array([
    0x30, 0x2e, 0x02, 0x01, 0x00, 0x30, 0x05, 0x06,
    0x03, 0x2b, 0x65, 0x70, 0x04, 0x22, 0x04, 0x20
  ]);
  const pkcs8 = new Uint8Array(pkcs8Header.length + seed.length);
  pkcs8.set(pkcs8Header, 0);
  pkcs8.set(seed, pkcs8Header.length);
  return crypto.subtle.importKey("pkcs8", pkcs8.buffer, { name: "Ed25519" }, false, ["sign"]);
}

async function mintSignedCurioLicense({ licenseID, purchaserEmail, env }) {
  // Keys sorted alphabetically to match Swift JSONEncoder(.sortedKeys)
  const payload = {
    edition: "lifetime",
    issuedAt: Math.floor(Date.now() / 1000),
    licenseID,
    productID: PRODUCT_ID,
    purchaserEmail
  };
  const payloadBytes = new TextEncoder().encode(JSON.stringify(payload));
  const payloadB64URL = toBase64URL(payloadBytes);
  const signingInput = new TextEncoder().encode(`CURIO1.${payloadB64URL}`);
  const privateKey = await importEd25519PrivateKey(env.CURIO_LICENSE_PRIVATE_KEY);
  const signature = await crypto.subtle.sign("Ed25519", privateKey, signingInput);
  return `CURIO1.${payloadB64URL}.${toBase64URL(signature)}`;
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const corsHeaders = {
      "Access-Control-Allow-Origin": "https://curiodb.app",
      "Access-Control-Allow-Methods": "POST, OPTIONS",
      "Access-Control-Allow-Headers": "Content-Type"
    };

    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: corsHeaders });
    }

    // 1. Create One-Time $12.99 Stripe Checkout Session
    if (request.method === "POST" && url.pathname === "/api/checkout/create-session") {
      const body = await request.json();
      const email = String(body.email || "").trim();
      const params = new URLSearchParams({
        mode: "payment",
        "line_items[0][price]": env.STRIPE_PRICE_ID,
        "line_items[0][quantity]": "1",
        customer_email: email,
        success_url: "https://curiodb.app/pricing.html?checkout=success&session_id={CHECKOUT_SESSION_ID}",
        cancel_url: "https://curiodb.app/pricing.html#checkout"
      });

      const stripeRes = await fetch("https://api.stripe.com/v1/checkout/sessions", {
        method: "POST",
        headers: {
          Authorization: `Bearer ${env.STRIPE_SECRET_KEY}`,
          "Content-Type": "application/x-www-form-urlencoded"
        },
        body: params.toString()
      });
      const session = await stripeRes.json();
      if (!stripeRes.ok || !session.url) {
        return Response.json({ error: "Could not start checkout session." }, { status: 502, headers: corsHeaders });
      }
      return Response.json({ checkoutURL: session.url }, { headers: corsHeaders });
    }

    // 2. Exchange Order / Checkout Session ID -> Signed CURIO1-... License Token (called by Curio.app or post-checkout page)
    if (request.method === "POST" && url.pathname === "/api/licenses/activate") {
      const { code } = await request.json();
      const trimmed = String(code || "").trim();
      if (!trimmed) {
        return Response.json({ error: "Missing activation code." }, { status: 400, headers: corsHeaders });
      }
      if (env.LICENSES_KV) {
        const storedToken = await env.LICENSES_KV.get(`order:${trimmed}`);
        if (storedToken) {
          return Response.json({ licenseToken: storedToken }, { headers: corsHeaders });
        }
      }
      // Fallback: verify paid Stripe Checkout Session directly
      if (trimmed.startsWith("cs_") && env.STRIPE_SECRET_KEY) {
        const res = await fetch(`https://api.stripe.com/v1/checkout/sessions/${encodeURIComponent(trimmed)}`, {
          headers: { Authorization: `Bearer ${env.STRIPE_SECRET_KEY}` }
        });
        const session = await res.json();
        if (res.ok && session.payment_status === "paid") {
          const email = (session.customer_details && session.customer_details.email) || session.customer_email || "customer@curiodb.app";
          const token = await mintSignedCurioLicense({
            licenseID: `lic_${session.id.slice(-12)}`,
            purchaserEmail: email,
            env
          });
          if (env.LICENSES_KV) {
            await env.LICENSES_KV.put(`order:${trimmed}`, token);
          }
          return Response.json({
            licenseToken: token,
            deepLink: `curio://activate?license=${encodeURIComponent(token)}`
          }, { headers: corsHeaders });
        }
      }
      return Response.json(
        { error: "No paid license found for that code. Paste the full CURIO1-... key from your receipt." },
        { status: 404, headers: corsHeaders }
      );
    }

    // 3. Brave Search Image Proxy (`GET /brave/images?q=...&safesearch=strict&count=36`)
    if (request.method === "GET" && url.pathname === "/brave/images") {
      if (!env.BRAVE_SEARCH_API_KEY) {
        return Response.json({ error: "Brave Search proxy is not configured on this worker." }, { status: 503 });
      }
      const q = (url.searchParams.get("q") || "").trim().slice(0, 400);
      if (!q) {
        return Response.json({ results: [] });
      }
      const count = String(Math.min(50, Math.max(1, parseInt(url.searchParams.get("count") || "36", 10) || 36)));
      const safesearch = url.searchParams.get("safesearch") === "off" ? "off" : "strict";
      const upstream = new URL("https://api.search.brave.com/res/v1/images/search");
      upstream.searchParams.set("q", q);
      upstream.searchParams.set("count", count);
      upstream.searchParams.set("safesearch", safesearch);

      const braveRes = await fetch(upstream.toString(), {
        headers: {
          Accept: "application/json",
          "X-Subscription-Token": env.BRAVE_SEARCH_API_KEY
        }
      });
      const bodyText = await braveRes.text();
      return new Response(bodyText, {
        status: braveRes.status,
        headers: {
          "Content-Type": "application/json; charset=utf-8",
          "Cache-Control": "public, max-age=300"
        }
      });
    }

    return Response.json({ error: "Not found" }, { status: 404, headers: corsHeaders });
  }
};
