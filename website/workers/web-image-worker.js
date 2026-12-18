/**
 * Curio Stateless Web Image & TMDB Search Proxy Worker (Cloudflare Workers)
 *
 * Secret / Optional Environment Variables:
 *   - BRAVE_SEARCH_API_KEY       (X-Subscription-Token for strict-SafeSearch GET /web/images)
 *   - TMDB_API_KEY / TMDB_READ_ACCESS_TOKEN (optional TMDB key or v4 Bearer token for GET /tmdb/search)
 *   - CURIO_WORKER_AUTH_SECRET   (optional HMAC-SHA256 secret for verifying signed Pro tokens)
 *   - RATE_LIMITER               (optional Cloudflare Rate Limiting binding)
 *
 * Privacy Guarantees:
 *   - Zero user accounts, zero cookies, and zero persistent storage.
 *   - Enforces `safesearch=strict` / `include_adult=false` unconditionally and streams upstream JSON via Cloudflare Edge Cache.
 */

const WEB_EDGE_CACHE_TTL_SECONDS = 3600;
const MAX_QUERY_CHARS = 400;
const ALLOWED_ORIGINS = new Set(["https://curiodb.app"]);

const RATE_WINDOW_MS = 60_000;
const STANDARD_CLIENT_LIMIT_PER_WINDOW = 12;
const VERIFIED_PRO_LIMIT_PER_WINDOW = 60;
const MAX_TRACKED_IP_BUCKETS = 4096;
const isolateRateBuckets = new Map();

function buildCorsHeaders(origin) {
  const allowedOrigin = origin && ALLOWED_ORIGINS.has(origin) ? origin : "https://curiodb.app";
  return {
    "Access-Control-Allow-Origin": allowedOrigin,
    "Access-Control-Allow-Methods": "GET, OPTIONS",
    "Access-Control-Allow-Headers": "Accept, Authorization, X-Curio-Client"
  };
}

function extractBearerToken(request) {
  const raw = (request.headers.get("Authorization") || "").trim();
  if (!raw) return null;
  if (!raw.toLowerCase().startsWith("bearer ")) return "";
  return raw.slice(7).trim();
}

function looksLikePlausibleProToken(token) {
  if (!token || token.length < 12 || token.length > 8192) return false;
  // Accept StoreKit 2 JWS compact tokens (header.payload.signature) or CURIO1.<payload>.<sig> worker tokens
  if (/^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/.test(token)) {
    return true;
  }
  if (/^CURIO1\.[A-Za-z0-9._-]+$/.test(token)) {
    return true;
  }
  return false;
}

async function verifyOptionalHMACBearer(token, secret) {
  if (!token || !secret) return false;
  const parts = token.split(".");
  if (parts.length !== 3 || parts[0] !== "CURIO1") {
    return false;
  }
  const encoder = new TextEncoder();
  const key = await crypto.subtle.importKey(
    "raw",
    encoder.encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["verify"]
  );
  const sigB64 = parts[2].replace(/-/g, "+").replace(/_/g, "/");
  const padLen = (4 - (sigB64.length % 4)) % 4;
  let sigBytes;
  try {
    const bin = atob(sigB64 + "=".repeat(padLen));
    sigBytes = Uint8Array.from(bin, (ch) => ch.charCodeAt(0));
  } catch {
    return false;
  }
  const message = encoder.encode(`${parts[0]}.${parts[1]}`);
  return crypto.subtle.verify("HMAC", key, sigBytes, message);
}

async function authorizeClientRequest(request, env) {
  const origin = request.headers.get("Origin");
  if (origin && !ALLOWED_ORIGINS.has(origin)) {
    return { allowed: false, status: 403, reason: "Cross-origin browser requests are not permitted." };
  }

  const clientHeader = (request.headers.get("X-Curio-Client") || "").trim();
  const bearer = extractBearerToken(request);

  if (bearer !== null) {
    if (!bearer || !looksLikePlausibleProToken(bearer)) {
      return { allowed: false, status: 401, reason: "Invalid Authorization Bearer token." };
    }
    if (env && env.CURIO_WORKER_AUTH_SECRET && bearer.startsWith("CURIO1.") && bearer.split(".").length === 3) {
      const hmacValid = await verifyOptionalHMACBearer(bearer, env.CURIO_WORKER_AUTH_SECRET);
      if (!hmacValid) {
        return { allowed: false, status: 401, reason: "Invalid worker bearer signature." };
      }
    }
    return { allowed: true, tier: "pro" };
  }

  if (env && env.REQUIRE_PRO_AUTH === "true") {
    return { allowed: false, status: 401, reason: "Curio Pro authentication token required." };
  }

  if (clientHeader === "1" || (origin && ALLOWED_ORIGINS.has(origin))) {
    return { allowed: true, tier: "standard" };
  }

  return {
    allowed: false,
    status: 401,
    reason: "Missing Curio client authentication headers."
  };
}

function resolveClientRateKey(request, tier) {
  const ip =
    (request.headers.get("CF-Connecting-IP") ||
      (request.headers.get("X-Forwarded-For") || "").split(",")[0] ||
      "anon").trim() || "anon";
  return `${tier}:${ip}`;
}

async function enforceTieredRateLimit(request, env, tier) {
  const key = resolveClientRateKey(request, tier);
  const limit = tier === "pro" ? VERIFIED_PRO_LIMIT_PER_WINDOW : STANDARD_CLIENT_LIMIT_PER_WINDOW;

  if (env && env.RATE_LIMITER && typeof env.RATE_LIMITER.limit === "function") {
    const boundOutcome = await env.RATE_LIMITER.limit({ key });
    if (boundOutcome && boundOutcome.success === false) {
      return { limited: true, retryAfterSeconds: 30 };
    }
  }

  const now = Date.now();
  if (isolateRateBuckets.size > MAX_TRACKED_IP_BUCKETS) {
    for (const [k, entry] of isolateRateBuckets) {
      if (now >= entry.resetAt) isolateRateBuckets.delete(k);
    }
    if (isolateRateBuckets.size > MAX_TRACKED_IP_BUCKETS) {
      const oldestKey = isolateRateBuckets.keys().next().value;
      if (oldestKey) isolateRateBuckets.delete(oldestKey);
    }
  }

  let bucket = isolateRateBuckets.get(key);
  if (!bucket || now >= bucket.resetAt) {
    bucket = { count: 0, resetAt: now + RATE_WINDOW_MS };
    isolateRateBuckets.set(key, bucket);
  }
  bucket.count += 1;
  if (bucket.count > limit) {
    const retryAfterSeconds = Math.max(1, Math.ceil((bucket.resetAt - now) / 1000));
    return { limited: true, retryAfterSeconds };
  }
  return { limited: false, retryAfterSeconds: 0 };
}

async function serveEdgeCachedUpstream({ cacheNamespace, cacheParams, upstreamURL, upstreamHeaders, corsHeaders, ctx }) {
  const edgeCache = typeof caches !== "undefined" && caches && caches.default ? caches.default : null;
  const cacheKeyURL = new URL(`https://curiodb.app/__cache/${cacheNamespace}`);
  for (const [k, v] of Object.entries(cacheParams)) {
    cacheKeyURL.searchParams.set(k, v);
  }
  const cacheKeyReq = new Request(cacheKeyURL.toString(), { method: "GET" });

  if (edgeCache) {
    const cachedRes = await edgeCache.match(cacheKeyReq);
    if (cachedRes) {
      return new Response(cachedRes.body, {
        status: 200,
        headers: {
          ...corsHeaders,
          "Content-Type": "application/json; charset=utf-8",
          "Cache-Control": `public, max-age=900, s-maxage=${WEB_EDGE_CACHE_TTL_SECONDS}`,
          "X-Curio-Cache": "HIT"
        }
      });
    }
  }

  const upstreamRes = await fetch(upstreamURL.toString(), { headers: upstreamHeaders });
  const responseHeaders = {
    ...corsHeaders,
    "Content-Type": "application/json; charset=utf-8",
    "Cache-Control": upstreamRes.ok
      ? `public, max-age=900, s-maxage=${WEB_EDGE_CACHE_TTL_SECONDS}`
      : "no-store",
    "X-Curio-Cache": "MISS"
  };
  const upstreamRetryAfter = upstreamRes.headers && upstreamRes.headers.get("Retry-After");
  if (upstreamRetryAfter) {
    responseHeaders["Retry-After"] = upstreamRetryAfter;
  }

  if (upstreamRes.ok && edgeCache) {
    const clonedForCache = upstreamRes.clone();
    const cacheableRes = new Response(clonedForCache.body, {
      status: 200,
      headers: {
        "Content-Type": "application/json; charset=utf-8",
        "Cache-Control": `public, max-age=${WEB_EDGE_CACHE_TTL_SECONDS}`
      }
    });
    if (ctx && typeof ctx.waitUntil === "function") {
      ctx.waitUntil(edgeCache.put(cacheKeyReq, cacheableRes));
    } else {
      await edgeCache.put(cacheKeyReq, cacheableRes);
    }
  }

  return new Response(upstreamRes.body, {
    status: upstreamRes.status,
    headers: responseHeaders
  });
}

export default {
  async fetch(request, env = {}, ctx = {}) {
    const url = new URL(request.url);
    const origin = request.headers.get("Origin");
    const corsHeaders = buildCorsHeaders(origin);

    if (request.method === "OPTIONS") {
      if (origin && !ALLOWED_ORIGINS.has(origin)) {
        return Response.json({ error: "Cross-origin browser requests are not permitted." }, { status: 403, headers: corsHeaders });
      }
      return new Response(null, { status: 204, headers: corsHeaders });
    }

    if (request.method === "GET" && url.pathname === "/health") {
      return Response.json(
        {
          ok: true,
          service: "curio-web-images",
          configured: Boolean(env.BRAVE_SEARCH_API_KEY),
          tmdbConfigured: Boolean(env.TMDB_API_KEY || env.TMDB_READ_ACCESS_TOKEN)
        },
        { headers: { ...corsHeaders, "Cache-Control": "no-store" } }
      );
    }

    const isWebImagesRoute = request.method === "GET" && (url.pathname === "/web/images" || url.pathname === "/brave/images");
    const isTMDBSearchRoute = request.method === "GET" && (url.pathname === "/tmdb/search" || url.pathname === "/tmdb");

    if (isWebImagesRoute || isTMDBSearchRoute) {
      const auth = await authorizeClientRequest(request, env);
      if (!auth.allowed) {
        return Response.json(
          { error: auth.reason },
          { status: auth.status, headers: { ...corsHeaders, "Cache-Control": "no-store" } }
        );
      }

      const rate = await enforceTieredRateLimit(request, env, auth.tier);
      if (rate.limited) {
        return Response.json(
          { error: "Rate limit exceeded. Please retry after a brief pause." },
          {
            status: 429,
            headers: {
              ...corsHeaders,
              "Cache-Control": "no-store",
              "Retry-After": String(rate.retryAfterSeconds)
            }
          }
        );
      }

      if (isWebImagesRoute) {
        if (!env.BRAVE_SEARCH_API_KEY) {
          return Response.json(
            { error: "Web Image Search proxy is not configured on this worker." },
            { status: 503, headers: { ...corsHeaders, "Cache-Control": "no-store" } }
          );
        }

        const q = (url.searchParams.get("q") || "").trim().slice(0, MAX_QUERY_CHARS);
        if (!q) {
          return Response.json({ results: [] }, { headers: corsHeaders });
        }
        const count = String(Math.min(50, Math.max(1, parseInt(url.searchParams.get("count") || "36", 10) || 36)));

        const upstream = new URL("https://api.search.brave.com/res/v1/images/search");
        upstream.searchParams.set("q", q);
        upstream.searchParams.set("count", count);
        upstream.searchParams.set("safesearch", "strict");

        return serveEdgeCachedUpstream({
          cacheNamespace: "web/images",
          cacheParams: { q: q.toLowerCase(), count, safesearch: "strict" },
          upstreamURL: upstream,
          upstreamHeaders: {
            Accept: "application/json",
            "X-Subscription-Token": env.BRAVE_SEARCH_API_KEY
          },
          corsHeaders,
          ctx
        });
      }

      if (isTMDBSearchRoute) {
        const tmdbBearer = (env.TMDB_READ_ACCESS_TOKEN || "").trim();
        const tmdbKey = (env.TMDB_API_KEY || "").trim();
        if (!tmdbBearer && !tmdbKey) {
          return Response.json(
            { error: "TMDB search proxy is not configured on this worker." },
            { status: 503, headers: { ...corsHeaders, "Cache-Control": "no-store" } }
          );
        }

        const query = (url.searchParams.get("query") || url.searchParams.get("q") || "").trim().slice(0, MAX_QUERY_CHARS);
        if (!query) {
          return Response.json({ results: [] }, { headers: corsHeaders });
        }

        const upstream = new URL("https://api.themoviedb.org/3/search/multi");
        upstream.searchParams.set("query", query);
        upstream.searchParams.set("include_adult", "false");
        const useBearer = Boolean(tmdbBearer) || tmdbKey.length > 45;
        if (!useBearer) {
          upstream.searchParams.set("api_key", tmdbKey);
        }
        const upstreamHeaders = { Accept: "application/json" };
        if (useBearer) {
          upstreamHeaders["Authorization"] = `Bearer ${tmdbBearer || tmdbKey}`;
        }

        return serveEdgeCachedUpstream({
          cacheNamespace: "tmdb/search",
          cacheParams: { query: query.toLowerCase() },
          upstreamURL: upstream,
          upstreamHeaders,
          corsHeaders,
          ctx
        });
      }
    }

    return Response.json({ error: "Not found" }, { status: 404, headers: corsHeaders });
  }
};
