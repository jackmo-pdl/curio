// Curio Website Interactive Controls (Theme, Copy Snippets, CollectionsDB-Style Topic Router, Expandable Menus & FAQ)
(function () {
  const root = document.documentElement;
  const savedTheme = localStorage.getItem("curio-theme");
  if (savedTheme === "dark" || savedTheme === "light") {
    root.setAttribute("data-theme", savedTheme);
  }

  // Restart hero blur-in the first time a background-opened tab becomes visible
  if (document.visibilityState === "hidden") {
    const onFirstVisible = () => {
      if (document.visibilityState !== "visible") return;
      document.removeEventListener("visibilitychange", onFirstVisible);
      if (typeof document.getAnimations === "function") {
        document.getAnimations().forEach((anim) => {
          anim.cancel();
          anim.play();
        });
      }
    };
    document.addEventListener("visibilitychange", onFirstVisible);
  }

  // Mobile Drawer Controls
  const drawer = document.getElementById("cd-mobile-drawer");
  function openDrawer() {
    if (!drawer) return;
    drawer.classList.add("is-open");
    drawer.offsetHeight;
    drawer.classList.add("is-visible");
  }
  function closeDrawer() {
    if (!drawer || !drawer.classList.contains("is-open")) return;
    drawer.classList.remove("is-visible");
    setTimeout(() => {
      if (!drawer.classList.contains("is-visible")) {
        drawer.classList.remove("is-open");
      }
    }, 260);
  }

  document.addEventListener("click", (e) => {
    const toggle = e.target.closest("[data-theme-toggle]");
    if (toggle) {
      const isCurrentlyDark =
        root.getAttribute("data-theme") === "dark" ||
        (!root.getAttribute("data-theme") && window.matchMedia("(prefers-color-scheme: dark)").matches);
      const next = isCurrentlyDark ? "light" : "dark";
      root.setAttribute("data-theme", next);
      localStorage.setItem("curio-theme", next);
      return;
    }

    if (e.target.closest("[data-cd-open-drawer]")) {
      openDrawer();
      return;
    }

    if (e.target.closest("[data-cd-close-drawer]") || e.target.classList.contains("cd-drawer-overlay")) {
      closeDrawer();
      return;
    }

    const expandBtn = e.target.closest("[data-cd-expand]");
    if (expandBtn) {
      const subId = expandBtn.getAttribute("data-cd-expand");
      const isOpen = expandBtn.getAttribute("aria-expanded") === "true";
      const nextOpen = !isOpen;
      document.querySelectorAll(`[data-cd-expand="${subId}"]`).forEach((btn) => {
        btn.setAttribute("aria-expanded", nextOpen ? "true" : "false");
      });
      document.querySelectorAll(`[data-cd-submenu="${subId}"]`).forEach((ul) => {
        ul.classList.toggle("is-open", nextOpen);
      });
      return;
    }

    const faqBtn = e.target.closest(".cd-faq-btn");
    if (faqBtn) {
      const item = faqBtn.closest(".cd-faq-item");
      if (item) {
        const expanded = item.classList.toggle("is-expanded");
        faqBtn.setAttribute("aria-expanded", expanded ? "true" : "false");
      }
      return;
    }

    const copyBtn = e.target.closest("[data-copy]");
    if (copyBtn && navigator.clipboard) {
      const wrap = copyBtn.closest(".code-wrap, .cd-code-snippet");
      const codeEl = wrap ? wrap.querySelector("code, pre") : null;
      const text = copyBtn.getAttribute("data-copy") || (codeEl ? codeEl.textContent : "");
      if (text) {
        navigator.clipboard.writeText(text.trim()).then(() => {
          const prev = copyBtn.textContent;
          copyBtn.textContent = "Copied";
          setTimeout(() => {
            copyBtn.textContent = prev;
          }, 1400);
        });
      }
      return;
    }
  });

  // Single-Topic Help & Documentation Router (collectionsdb-style focused pages)
  const topics = Array.from(document.querySelectorAll(".cd-topic[id]"));
  if (topics.length) {
    const topicById = new Map();
    const aliasToTopicId = new Map();

    topics.forEach((t) => {
      topicById.set(t.id, t);
      aliasToTopicId.set(t.id.toLowerCase(), t.id);
      const aliases = (t.getAttribute("data-aliases") || "")
        .split(",")
        .map((s) => s.trim().toLowerCase())
        .filter(Boolean);
      aliases.forEach((a) => aliasToTopicId.set(a, t.id));
      // Also map any inner element IDs (such as sub-anchors) to their parent topic
      t.querySelectorAll("[id]").forEach((child) => {
        if (child.id) aliasToTopicId.set(child.id.toLowerCase(), t.id);
      });
    });

    const menuLinks = Array.from(document.querySelectorAll(".cd-menu-item[href^='#']"));
    const pagerEl = document.getElementById("cd-topic-pager");

    // Build ordered primary topic list from desktop sidebar for Prev / Next navigation
    const desktopSidebar = document.querySelector(".cd-column-sidebar");
    const orderedLinks = desktopSidebar
      ? Array.from(desktopSidebar.querySelectorAll(".cd-menu-item[href^='#']"))
      : menuLinks;
    const orderedTopics = [];
    const seenTopicIds = new Set();
    orderedLinks.forEach((link) => {
      const id = (link.getAttribute("href") || "").slice(1);
      if (id && topicById.has(id) && !seenTopicIds.has(id)) {
        seenTopicIds.add(id);
        orderedTopics.push({ id, title: link.textContent.trim() });
      }
    });

    function activateTopic(rawHash, scrollTop) {
      const clean = (rawHash || "").replace(/^#/, "").trim().toLowerCase();
      const resolvedId = aliasToTopicId.get(clean) || topics[0].id;

      topics.forEach((t) => {
        t.classList.toggle("is-active", t.id === resolvedId);
      });

      menuLinks.forEach((link) => {
        const hrefId = (link.getAttribute("href") || "").slice(1);
        const active = hrefId === resolvedId;
        link.classList.toggle("is-active", active);
        if (active) {
          link.setAttribute("aria-current", "location");
          const parentSub = link.closest(".cd-submenu");
          if (parentSub) {
            const subKey = parentSub.getAttribute("data-cd-submenu");
            if (subKey) {
              document.querySelectorAll(`[data-cd-expand="${subKey}"]`).forEach((btn) => {
                btn.setAttribute("aria-expanded", "true");
              });
              document.querySelectorAll(`[data-cd-submenu="${subKey}"]`).forEach((ul) => {
                ul.classList.add("is-open");
              });
            }
          }
        } else {
          link.removeAttribute("aria-current");
        }
      });

      if (pagerEl && orderedTopics.length > 1) {
        const idx = orderedTopics.findIndex((item) => item.id === resolvedId);
        const prev = idx > 0 ? orderedTopics[idx - 1] : null;
        const next = idx >= 0 && idx < orderedTopics.length - 1 ? orderedTopics[idx + 1] : null;
        let html = "";
        if (prev) {
          html += `<a href="#${prev.id}"><span class="cd-pager-caption">Previous</span><span>← ${prev.title}</span></a>`;
        } else {
          html += `<span></span>`;
        }
        if (next) {
          html += `<a href="#${next.id}" style="text-align:right;"><span class="cd-pager-caption">Next</span><span>${next.title} →</span></a>`;
        }
        pagerEl.innerHTML = html;
      }

      const activeTopicEl = topicById.get(resolvedId);
      const subTarget = clean && clean !== resolvedId.toLowerCase() ? document.getElementById(clean) : null;
      if (subTarget && activeTopicEl && activeTopicEl.contains(subTarget)) {
        subTarget.scrollIntoView({ block: "start" });
      } else if (scrollTop) {
        window.scrollTo({ top: 0, behavior: "instant" in window ? "instant" : "auto" });
      }

      if (desktopSidebar) {
        const activeSidebarLink = desktopSidebar.querySelector(`.cd-menu-item[href="#${resolvedId}"]`);
        if (activeSidebarLink && typeof activeSidebarLink.scrollIntoView === "function") {
          activeSidebarLink.scrollIntoView({ block: "nearest" });
        }
      }
    }

    activateTopic(window.location.hash, Boolean(window.location.hash));
    requestAnimationFrame(() => {
      root.setAttribute("data-cd-ready", "true");
    });

    window.addEventListener("hashchange", () => {
      closeDrawer();
      activateTopic(window.location.hash, true);
    });

    document.addEventListener("click", (e) => {
      const topicLink = e.target.closest("a[href^='#']");
      if (!topicLink) return;
      const hash = topicLink.getAttribute("href");
      if (!hash || hash === "#main") return;
      const clean = hash.replace(/^#/, "").trim().toLowerCase();
      if (aliasToTopicId.has(clean)) {
        e.preventDefault();
        closeDrawer();
        if (window.location.hash !== hash) {
          history.pushState(null, "", hash);
        }
        activateTopic(hash, true);
      }
    });

    // Sidebar Quick Filter (filters sidebar menu items and opens matching submenus)
    const filterInputs = Array.from(document.querySelectorAll("[data-cd-filter]"));
    filterInputs.forEach((input) => {
      input.addEventListener("input", () => {
        const q = input.value.trim().toLowerCase();
        filterInputs.forEach((other) => {
          if (other !== input) other.value = input.value;
        });

        document.querySelectorAll(".cd-menu").forEach((menu) => {
          const items = Array.from(menu.querySelectorAll(".cd-menu-item[href^='#']"));
          items.forEach((link) => {
            const targetId = (link.getAttribute("href") || "").slice(1);
            const topic = topicById.get(targetId);
            const haystack = (link.textContent + " " + (topic ? topic.textContent : "")).toLowerCase();
            const match = !q || haystack.includes(q);
            const li = link.closest("li");
            if (li) li.style.display = match ? "" : "none";
          });

          // Show/expand submenus that have visible children during filter
          menu.querySelectorAll(".cd-submenu").forEach((sub) => {
            const subKey = sub.getAttribute("data-cd-submenu");
            const anyChildVisible = Array.from(sub.querySelectorAll("li")).some(
              (li) => li.style.display !== "none"
            );
            const expandTriggerLi = sub.closest("li");
            if (q) {
              sub.classList.toggle("is-open", anyChildVisible);
              if (expandTriggerLi) expandTriggerLi.style.display = anyChildVisible ? "" : "none";
            } else {
              if (expandTriggerLi) expandTriggerLi.style.display = "";
              const btn = menu.querySelector(`[data-cd-expand="${subKey}"]`);
              const shouldStayOpen = btn && btn.getAttribute("aria-expanded") === "true";
              sub.classList.toggle("is-open", Boolean(shouldStayOpen));
            }
          });

          // Hide group titles & separators whose group has zero visible links
          menu.querySelectorAll("[data-cd-group]").forEach((grp) => {
            const anyVisible = Array.from(grp.querySelectorAll(".cd-menu-item")).some((a) => {
              const li = a.closest("li");
              return !li || li.style.display !== "none";
            });
            grp.style.display = anyVisible ? "" : "none";
          });
        });
      });
    });

    document.addEventListener("keydown", (e) => {
      if (e.key === "Escape") {
        closeDrawer();
        return;
      }
      if (e.key === "/" || ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "k")) {
        const visibleFilter = filterInputs.find((inp) => inp.offsetParent !== null);
        if (visibleFilter && document.activeElement !== visibleFilter) {
          e.preventDefault();
          visibleFilter.focus();
        }
      }
    });
  }
})();
