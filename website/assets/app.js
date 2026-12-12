// Curio Website Interactive Controls (Zero External Dependencies)
(function () {
  // 1. Theme initialization & toggle
  const root = document.documentElement;
  const savedTheme = localStorage.getItem("curio-theme");
  if (savedTheme === "dark" || (!savedTheme && window.matchMedia("(prefers-color-scheme: dark)").matches)) {
    root.setAttribute("data-theme", "dark");
  }

  document.addEventListener("click", (e) => {
    const toggle = e.target.closest("[data-theme-toggle]");
    if (toggle) {
      const next = root.getAttribute("data-theme") === "dark" ? "light" : "dark";
      root.setAttribute("data-theme", next);
      localStorage.setItem("curio-theme", next);
      return;
    }

    const copyBtn = e.target.closest("[data-copy-text]");
    if (copyBtn && navigator.clipboard) {
      const val = copyBtn.getAttribute("data-copy-text") || "";
      const original = copyBtn.textContent;
      navigator.clipboard.writeText(val).then(() => {
        copyBtn.textContent = "Copied!";
        setTimeout(() => { copyBtn.textContent = original; }, 1600);
      });
      return;
    }

    // 2. Accessible Product Pages dropdown
    const dropBtn = e.target.closest("[data-dropdown-btn]");
    const allDrops = document.querySelectorAll(".nav-dropdown");
    if (dropBtn) {
      const parent = dropBtn.closest(".nav-dropdown");
      const isOpen = parent.getAttribute("data-open") === "true";
      allDrops.forEach((d) => d.setAttribute("data-open", "false"));
      parent.setAttribute("data-open", isOpen ? "false" : "true");
      dropBtn.setAttribute("aria-expanded", isOpen ? "false" : "true");
      return;
    }
    if (!e.target.closest(".nav-dropdown")) {
      allDrops.forEach((d) => d.setAttribute("data-open", "false"));
    }
  });

  document.addEventListener("keydown", (e) => {
    if (e.key === "Escape") {
      document.querySelectorAll(".nav-dropdown").forEach((d) => d.setAttribute("data-open", "false"));
    }
    // Quick focus docs search on "/" or Cmd+K
    if ((e.key === "/" || ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "k"))) {
      const docSearch = document.getElementById("docs-search-input");
      if (docSearch && document.activeElement !== docSearch) {
        e.preventDefault();
        docSearch.focus();
      }
    }
  });

  // 3. Hero Workspace Showcase Switcher
  const tabs = document.querySelectorAll("[data-showcase-src]");
  const showcaseImg = document.getElementById("hero-showcase-img");
  const showcaseCaption = document.getElementById("hero-showcase-caption");
  if (tabs.length && showcaseImg) {
    tabs.forEach((tab) => {
      tab.addEventListener("click", () => {
        tabs.forEach((t) => t.setAttribute("aria-selected", "false"));
        tab.setAttribute("aria-selected", "true");
        showcaseImg.src = tab.getAttribute("data-showcase-src");
        showcaseImg.alt = tab.getAttribute("data-showcase-alt") || "";
        if (showcaseCaption) {
          showcaseCaption.textContent = tab.getAttribute("data-showcase-caption") || "";
        }
      });
    });
  }

  // 4. Documentation Live Filter
  const searchInput = document.getElementById("docs-search-input");
  if (searchInput) {
    const sections = Array.from(document.querySelectorAll(".docs-article section"));
    const navLinks = Array.from(document.querySelectorAll(".docs-nav-link"));
    searchInput.addEventListener("input", () => {
      const q = searchInput.value.trim().toLowerCase();
      sections.forEach((sec) => {
        const match = !q || sec.textContent.toLowerCase().includes(q);
        sec.style.display = match ? "" : "none";
      });
      navLinks.forEach((link) => {
        const targetId = (link.getAttribute("href") || "").replace("#", "");
        const targetSec = document.getElementById(targetId);
        if (targetSec) {
          link.style.display = targetSec.style.display;
        }
      });
    });
  }

  // 5. Direct .dmg Online License Checkout Handler (pricing.html)
  const checkoutForm = document.getElementById("direct-license-checkout-form");
  if (checkoutForm) {
    checkoutForm.addEventListener("submit", async (e) => {
      e.preventDefault();
      const emailInput = document.getElementById("checkout-email");
      const statusEl = document.getElementById("checkout-status");
      const email = (emailInput ? emailInput.value : "").trim();
      if (!email) return;

      const endpoint = checkoutForm.getAttribute("data-checkout-endpoint") || "/api/checkout/create-session";
      if (statusEl) {
        statusEl.hidden = false;
        statusEl.textContent = "Creating secure Stripe Checkout session for " + email + "…";
      }

      try {
        const res = await fetch(endpoint, {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({
            email,
            productID: "com.curiodb.app.pro.lifetime",
            priceUSD: 12.99
          })
        });
        if (res.ok) {
          const data = await res.json();
          if (data.checkoutURL) {
            window.location.href = data.checkoutURL;
            return;
          }
        }
        throw new Error("Local static preview");
      } catch (_) {
        if (statusEl) {
          statusEl.innerHTML =
            "<strong>Checkout Ready to Connect:</strong> Deploy <code>website/workers/stripe-license-worker.js</code> with your <code>STRIPE_SECRET_KEY</code> and <code>CURIO_LICENSE_PRIVATE_KEY</code> to redirect straight to Stripe Checkout ($12.99 once) and auto-deliver signed <code>CURIO1.…</code> keys + <code>curio://activate?license=…</code> 1-click links.";
        }
      }
    });
  }
})();
