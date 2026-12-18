(function () {
  var THEME_KEY = "curio-site-theme";

  function applyTheme(theme) {
    document.documentElement.setAttribute("data-theme", theme);
    try {
      localStorage.setItem(THEME_KEY, theme);
    } catch (_) {}
  }

  function initTheme() {
    var saved = null;
    try {
      saved = localStorage.getItem(THEME_KEY);
    } catch (_) {}
    if (saved === "dark" || saved === "light") {
      applyTheme(saved);
    } else if (window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches) {
      applyTheme("dark");
    }
  }

  initTheme();

  document.addEventListener("DOMContentLoaded", function () {
    var toggleBtn = document.querySelector("[data-theme-toggle]");
    if (toggleBtn) {
      toggleBtn.addEventListener("click", function () {
        var current = document.documentElement.getAttribute("data-theme") === "dark" ? "dark" : "light";
        applyTheme(current === "dark" ? "light" : "dark");
      });
    }

    var views = document.querySelectorAll("[data-page-view]");
    if (!views.length) return;

    var titles = {
      overview: "Curio for Mac — Structured Local Database & Organizer",
      support: "Support & Help — Curio for Mac",
      privacy: "Privacy Policy — Curio for Mac",
      terms: "Terms of Use — Curio for Mac"
    };

    function resolveRequestedView() {
      var params = new URLSearchParams(window.location.search);
      var fromQuery = (params.get("page") || "").toLowerCase();
      if (titles[fromQuery]) return fromQuery;

      var fromHash = (window.location.hash || "").replace(/^#\/?/, "").toLowerCase();
      if (titles[fromHash]) return fromHash;

      return "overview";
    }

    function activateView(name, pushUrl) {
      var target = titles[name] ? name : "overview";
      views.forEach(function (el) {
        var match = el.getAttribute("data-page-view") === target;
        el.classList.toggle("active", match);
      });

      document.querySelectorAll("[data-nav-target]").forEach(function (btn) {
        var isMatch = btn.getAttribute("data-nav-target") === target;
        btn.classList.toggle("active", isMatch);
        if (isMatch) {
          btn.setAttribute("aria-current", "page");
        } else {
          btn.removeAttribute("aria-current");
        }
      });

      document.title = titles[target];

      if (pushUrl) {
        var url = new URL(window.location.href);
        if (target === "overview") {
          url.searchParams.delete("page");
          url.hash = "";
        } else {
          url.searchParams.set("page", target);
          url.hash = target;
        }
        window.history.pushState({ page: target }, "", url.toString());
        window.scrollTo({ top: 0, behavior: "smooth" });
      }
    }

    document.querySelectorAll("[data-nav-target]").forEach(function (el) {
      el.addEventListener("click", function (e) {
        var target = el.getAttribute("data-nav-target");
        if (target && views.length) {
          e.preventDefault();
          activateView(target, true);
        }
      });
    });

    window.addEventListener("popstate", function () {
      activateView(resolveRequestedView(), false);
    });

    window.addEventListener("hashchange", function () {
      activateView(resolveRequestedView(), false);
    });

    activateView(resolveRequestedView(), false);
  });
})();
