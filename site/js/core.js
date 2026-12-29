(() => {
  'use strict';

  /* ========================================================================
     1. Global Site Config & Clipboard Utility (Exported Immediately)
     ======================================================================== */

  const MEON_CONFIG = Object.freeze({
    SITE_URL: 'https://nest.meon.uno',
    GITHUB_REPO: 'https://github.com/heyMeons/Meonest',
    RELEASES_URL: 'https://github.com/heyMeons/Meonest/releases/latest',
    CHANGELOG_URL: 'https://github.com/heyMeons/Meonest/releases',
    LICENSE_URL: 'https://github.com/heyMeons/Meonest/blob/main/LICENSE',
    AUTHOR_URL: 'https://meon.uno'
  });

  window.MEON_CONFIG = MEON_CONFIG;

  function announceLive(message) {
    const region = document.getElementById('meon-live-region');
    if (!region) return;
    region.textContent = '';
    requestAnimationFrame(() => {
      region.textContent = message;
    });
  }

  async function writeClipboard(text) {
    if (navigator.clipboard && typeof navigator.clipboard.writeText === 'function') {
      try {
        await navigator.clipboard.writeText(text);
        return true;
      } catch (_) {
        /* Fall through to textarea copy for local file:// or non-secure context */
      }
    }

    const ta = document.createElement('textarea');
    ta.value = text;
    ta.setAttribute('readonly', '');
    ta.style.position = 'fixed';
    ta.style.top = '-9999px';
    ta.style.left = '-9999px';
    ta.style.opacity = '0';
    document.body.appendChild(ta);
    ta.select();

    let ok = false;
    try {
      ok = document.execCommand('copy');
    } catch (_) {
      ok = false;
    }
    document.body.removeChild(ta);
    return ok;
  }

  window.meonCopyText = async function meonCopyText(text, triggerEl) {
    const value = String(text || '');
    if (!value) return false;

    const ok = await writeClipboard(value);
    announceLive(ok ? '已复制到剪贴板' : '复制未能完成');

    if (triggerEl && triggerEl instanceof Element) {
      const explicitLabel = triggerEl.querySelector('.copy-label');
      const canSwapText =
        triggerEl.dataset.copyFeedback !== 'none' &&
        (Boolean(explicitLabel) || triggerEl.children.length === 0);
      const labelTarget = explicitLabel || triggerEl;

      if (canSwapText) {
        if (triggerEl.dataset.copyOrigText === undefined) {
          triggerEl.dataset.copyOrigText = labelTarget.textContent || '';
        }
        const successText = triggerEl.dataset.copySuccess || '已复制 ✓';
        labelTarget.textContent = ok ? successText : '复制失败';
      }

      triggerEl.classList.add('is-copied');
      triggerEl.dataset.copied = ok ? 'true' : 'false';

      if (triggerEl._meonCopyTimer) {
        clearTimeout(triggerEl._meonCopyTimer);
      }
      triggerEl._meonCopyTimer = setTimeout(() => {
        if (canSwapText && triggerEl.dataset.copyOrigText !== undefined) {
          labelTarget.textContent = triggerEl.dataset.copyOrigText;
        }
        triggerEl.classList.remove('is-copied');
        delete triggerEl.dataset.copied;
      }, 1800);
    }

    return ok;
  };

  /* ========================================================================
     2. DOM-Ready Initializers
     ======================================================================== */

  function initConfigLinks() {
    document.querySelectorAll('[data-config-href]').forEach((el) => {
      const key = el.getAttribute('data-config-href');
      if (key && MEON_CONFIG[key]) {
        el.setAttribute('href', MEON_CONFIG[key]);
      }
    });
  }

  function initCopyButtons() {
    document.querySelectorAll('[data-copy]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const text = btn.getAttribute('data-copy');
        if (text) window.meonCopyText(text, btn);
      });
    });
  }

  function initThemeToggle() {
    const toggle = document.getElementById('theme-toggle');
    const themeMeta = document.getElementById('meon-theme-color');
    if (!toggle) return;

    const labelEl = toggle.querySelector('.theme-label');

    function syncUI() {
      const isDark = document.documentElement.dataset.theme === 'dark';
      toggle.setAttribute('aria-pressed', String(isDark));
      if (labelEl) {
        labelEl.textContent = isDark ? '日间模式' : '深色模式';
      }
      if (themeMeta) {
        themeMeta.setAttribute('content', isDark ? '#0e0f12' : '#ffffff');
      }
    }

    syncUI();

    toggle.addEventListener('click', () => {
      const nextDark = document.documentElement.dataset.theme !== 'dark';
      if (nextDark) {
        document.documentElement.dataset.theme = 'dark';
      } else {
        delete document.documentElement.dataset.theme;
      }
      try {
        localStorage.setItem('meon-theme', nextDark ? 'dark' : 'light');
      } catch (_) {}
      syncUI();
      announceLive(nextDark ? '已切换至深色模式' : '已切换至纯白日间模式');
    });
  }

  function initNavPastCta() {
    const nav = document.getElementById('site-nav');
    const heroCta = document.getElementById('hero-primary-cta');
    if (!nav || !heroCta) return;

    function updateNavState() {
      const scrolled = window.scrollY > 12;
      document.documentElement.classList.toggle('is-scrolled', scrolled);

      const rect = heroCta.getBoundingClientRect();
      const past = rect.bottom < 72;
      nav.classList.toggle('is-past-cta', past);
      document.documentElement.classList.toggle('is-past-cta', past);
    }

    if ('IntersectionObserver' in window) {
      const io = new IntersectionObserver(
        () => {
          updateNavState();
        },
        { rootMargin: '-72px 0px 0px 0px', threshold: [0, 0.05, 1] }
      );
      io.observe(heroCta);
    }

    window.addEventListener('scroll', updateNavState, { passive: true });
    window.addEventListener('resize', updateNavState, { passive: true });
    updateNavState();
  }

  function initMobileDrawer() {
    const burger = document.getElementById('nav-burger');
    const drawer = document.getElementById('mobile-drawer');
    const backdrop = document.getElementById('mobile-backdrop');
    if (!burger || !drawer || !backdrop) return;

    let closeTimer = null;

    function openDrawer() {
      if (closeTimer) {
        clearTimeout(closeTimer);
        closeTimer = null;
      }
      drawer.hidden = false;
      backdrop.hidden = false;
      burger.setAttribute('aria-expanded', 'true');
      burger.setAttribute('aria-label', '关闭导航菜单');
      requestAnimationFrame(() => {
        drawer.classList.add('is-open');
        backdrop.classList.add('is-open');
      });
    }

    function closeDrawer() {
      burger.setAttribute('aria-expanded', 'false');
      burger.setAttribute('aria-label', '打开导航菜单');
      drawer.classList.remove('is-open');
      backdrop.classList.remove('is-open');
      closeTimer = setTimeout(() => {
        drawer.hidden = true;
        backdrop.hidden = true;
      }, 260);
    }

    burger.addEventListener('click', () => {
      const isOpen = burger.getAttribute('aria-expanded') === 'true';
      if (isOpen) closeDrawer();
      else openDrawer();
    });

    backdrop.addEventListener('click', closeDrawer);

    drawer.querySelectorAll('a').forEach((link) => {
      link.addEventListener('click', closeDrawer);
    });

    document.addEventListener('keydown', (e) => {
      if (e.key === 'Escape' && burger.getAttribute('aria-expanded') === 'true') {
        closeDrawer();
        burger.focus();
      }
    });

    window.addEventListener('resize', () => {
      if (window.innerWidth > 900 && !drawer.hidden) {
        closeDrawer();
      }
    });
  }

  function initHeroFocusAndRotator() {
    const stickers = Array.from(document.querySelectorAll('.hero-sticker[data-hero-mode]'));
    const rotator = document.getElementById('hero-rotator');
    const stageMount = document.getElementById('hero-stage-mount');
    const jumpBtn = document.getElementById('hero-jump-btn');
    const jumpLabel = jumpBtn ? jumpBtn.querySelector('.hero-jump-label') : null;
    const items = rotator ? Array.from(rotator.querySelectorAll('.hero-rotator-item')) : [];
    const modes = ['meonest', 'meonow', 'meonum'];
    const modeNames = {
      meonest: 'Meonest',
      meonow: 'Meonow',
      meonum: 'Meonum'
    };

    if (!items.length) return;

    const prefersReduced = window.matchMedia('(prefers-reduced-motion: reduce)');
    let currentIndex = 0;
    let rotateTimer = null;
    let isHovered = false;
    let userPinned = false;

    function syncStickersAndJump(mode) {
      stickers.forEach((btn) => {
        const active = btn.dataset.heroMode === mode;
        btn.classList.toggle('is-active', active);
        btn.setAttribute('aria-pressed', String(active));
      });
      if (jumpBtn && modeNames[mode]) {
        jumpBtn.setAttribute('href', '#' + mode);
        if (jumpLabel) {
          jumpLabel.textContent = '深入了解 ' + modeNames[mode];
        }
      }
    }

    function setSlide(nextIndex, emitStageEvent) {
      if (nextIndex < 0 || nextIndex >= items.length) return;
      const mode = modes[nextIndex];

      if (nextIndex !== currentIndex) {
        const prev = items[currentIndex];
        const next = items[nextIndex];

        prev.classList.remove('is-active');
        prev.classList.add('is-leaving');
        setTimeout(() => {
          prev.classList.remove('is-leaving');
        }, 420);

        next.classList.remove('is-leaving');
        next.classList.add('is-active');

        currentIndex = nextIndex;
      }

      syncStickersAndJump(mode);

      if (emitStageEvent) {
        window.dispatchEvent(
          new CustomEvent('meon:hero-focus', {
            detail: { mode, source: emitStageEvent }
          })
        );
      }
    }

    function stopAuto() {
      if (rotateTimer) {
        clearInterval(rotateTimer);
        rotateTimer = null;
      }
    }

    function canAutoRotate() {
      return !prefersReduced.matches && !document.hidden && !isHovered && !userPinned && window.scrollY <= 140;
    }

    function startAuto() {
      stopAuto();
      if (!canAutoRotate()) return;
      rotateTimer = setInterval(() => {
        if (!canAutoRotate()) {
          stopAuto();
          return;
        }
        const nextIdx = (currentIndex + 1) % items.length;
        setSlide(nextIdx, 'hero-autorotate');
      }, 4800);
    }

    stickers.forEach((btn) => {
      btn.addEventListener('click', () => {
        const mode = btn.dataset.heroMode;
        const idx = modes.indexOf(mode);
        if (idx === -1) return;

        const inBodyContent = window.scrollY > 260;
        const alreadyActive = idx === currentIndex && userPinned;
        userPinned = true;
        stopAuto();

        if (inBodyContent || alreadyActive) {
          setSlide(idx, 'hero-icons');
          const target = document.getElementById(mode);
          if (target) {
            const top = Math.max(0, Math.round(target.getBoundingClientRect().top + window.scrollY - 104));
            window.scrollTo({ top, behavior: prefersReduced.matches ? 'instant' : 'smooth' });
            if (window.location.hash !== '#' + mode) {
              history.pushState(null, '', '#' + mode);
            }
          }
          return;
        }

        setSlide(idx, 'hero-icons');
      });
    });

    window.addEventListener('meon:hero-focus', (e) => {
      const detail = e && e.detail;
      if (!detail || !detail.mode) return;
      if (detail.source === 'hero-icons' || detail.source === 'hero-autorotate') return;
      const idx = modes.indexOf(detail.mode);
      if (idx !== -1) {
        if (detail.source !== 'deeplink') {
          userPinned = true;
          stopAuto();
        }
        setSlide(idx, null);
      }
    });

    if (stageMount) {
      stageMount.addEventListener(
        'pointerdown',
        () => {
          userPinned = true;
          stopAuto();
        },
        { passive: true }
      );
    }

    window.addEventListener(
      'scroll',
      () => {
        if (window.scrollY > 140) {
          stopAuto();
        } else if (!rotateTimer && canAutoRotate()) {
          startAuto();
        }
      },
      { passive: true }
    );

    if (rotator) {
      rotator.addEventListener('mouseenter', () => {
        isHovered = true;
        stopAuto();
      });
      rotator.addEventListener('mouseleave', () => {
        isHovered = false;
        startAuto();
      });
    }

    document.addEventListener('visibilitychange', () => {
      if (document.hidden) stopAuto();
      else startAuto();
    });

    syncStickersAndJump(modes[0]);
    startAuto();
  }

  function initStickyFocusListeners() {
    function bindSectionFocus(eventName, containerId, totalCount) {
      const box = document.getElementById(containerId);
      if (!box) return;

      const idxEl = box.querySelector('[data-focus-index]');
      const titleEl = box.querySelector('[data-focus-title]');
      const summaryEl = box.querySelector('[data-focus-summary]');
      let swapTimer = null;

      window.addEventListener(eventName, (e) => {
        const d = e && e.detail;
        if (!d) return;

        const rawIndex = typeof d.index === 'number' ? d.index : 0;
        const displayNum = rawIndex >= 1 && rawIndex <= totalCount && d.oneBased ? rawIndex : rawIndex + 1;
        const clamped = Math.max(1, Math.min(totalCount, displayNum));
        const formattedIdx = String(clamped).padStart(2, '0') + ' / ' + String(totalCount).padStart(2, '0');

        if (titleEl && d.title && titleEl.textContent === d.title && idxEl && idxEl.textContent === formattedIdx) {
          return;
        }

        box.classList.add('is-updating');
        if (swapTimer) clearTimeout(swapTimer);
        swapTimer = setTimeout(() => {
          if (idxEl) idxEl.textContent = formattedIdx;
          if (titleEl && d.title) titleEl.textContent = d.title;
          if (summaryEl && d.summary) summaryEl.textContent = d.summary;
          box.classList.remove('is-updating');
        }, 120);
      });
    }

    bindSectionFocus('meon:meonest-active-tile', 'meonest-focus', 5);
    bindSectionFocus('meon:meonow-active-tile', 'meonow-focus', 4);
  }

  function initNavActiveHighlight() {
    const links = Array.from(document.querySelectorAll('.nav-links a[href^="#"]'));
    const navStickers = Array.from(document.querySelectorAll('.nav-stickers .hero-sticker[data-hero-mode]'));
    if (!links.length && !navStickers.length) return;

    const linkById = new Map();
    links.forEach((a) => {
      const id = (a.getAttribute('href') || '').slice(1);
      if (id) linkById.set(id, a);
    });

    const sectionIds = ['top', 'meonest', 'meonow', 'meonum', 'architecture', 'questions', 'download'];
    const sections = sectionIds
      .map((id) => ({ id, el: document.getElementById(id) }))
      .filter((item) => Boolean(item.el));

    let rafId = null;

    function updateSpy() {
      rafId = null;
      const docEl = document.documentElement;
      const atBottom = window.scrollY + window.innerHeight >= docEl.scrollHeight - 40;
      let activeId = 'top';

      if (atBottom) {
        activeId = 'download';
      } else {
        const probeY = Math.max(144, Math.min(280, window.innerHeight * 0.3));
        for (let i = 0; i < sections.length; i += 1) {
          const rect = sections[i].el.getBoundingClientRect();
          if (rect.top <= probeY) {
            activeId = sections[i].id;
          }
        }
      }

      links.forEach((a) => a.classList.remove('is-current'));
      const matched = linkById.get(activeId);
      if (matched) matched.classList.add('is-current');

      if (activeId === 'meonest' || activeId === 'meonow' || activeId === 'meonum') {
        navStickers.forEach((btn) => {
          const active = btn.dataset.heroMode === activeId;
          btn.classList.toggle('is-active', active);
          btn.setAttribute('aria-pressed', String(active));
        });
      }
    }

    function scheduleSpy() {
      if (rafId !== null) return;
      rafId = requestAnimationFrame(updateSpy);
    }

    window.addEventListener('scroll', scheduleSpy, { passive: true });
    window.addEventListener('resize', scheduleSpy, { passive: true });
    window.addEventListener('load', scheduleSpy, { once: true });
    updateSpy();
  }

  function initDeepLinks() {
    const validTargets = new Set(['meonest', 'meonow', 'meonum', 'architecture', 'questions', 'download']);
    const heroModes = new Set(['meonest', 'meonow', 'meonum']);
    const navOffset = 104;
    let highlightTimer = null;
    let userScrolled = false;
    let settleObserver = null;
    let settleStopTimer = null;

    function markUserScroll() {
      userScrolled = true;
      stopSettleWatcher();
    }

    function stopSettleWatcher() {
      if (settleObserver) {
        settleObserver.disconnect();
        settleObserver = null;
      }
      if (settleStopTimer) {
        clearTimeout(settleStopTimer);
        settleStopTimer = null;
      }
    }

    window.addEventListener('wheel', markUserScroll, { passive: true, once: true });
    window.addEventListener('touchstart', markUserScroll, { passive: true, once: true });
    window.addEventListener(
      'keydown',
      (e) => {
        if (['ArrowDown', 'ArrowUp', 'PageDown', 'PageUp', 'Space', 'Home', 'End'].includes(e.code)) {
          markUserScroll();
        }
      },
      { passive: true }
    );

    function highlightSection(el) {
      document.querySelectorAll('section.is-deeplink-target').forEach((s) => {
        s.classList.remove('is-deeplink-target');
      });
      el.classList.add('is-deeplink-target');
      if (highlightTimer) clearTimeout(highlightTimer);
      highlightTimer = setTimeout(() => {
        el.classList.remove('is-deeplink-target');
      }, 2400);
    }

    function getAbsoluteTop(el) {
      const rect = el.getBoundingClientRect();
      return Math.max(0, Math.round(rect.top + window.scrollY - navOffset));
    }

    function scrollToHash(hash, behavior, notifyHero) {
      const id = (hash || '').replace(/^#/, '');
      if (!id || !validTargets.has(id)) return false;
      const target = document.getElementById(id);
      if (!target) return false;

      const reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
      const effectiveBehavior = reduced || behavior === 'instant' ? 'instant' : behavior;
      const top = getAbsoluteTop(target);

      window.scrollTo({
        top,
        behavior: effectiveBehavior
      });

      highlightSection(target);

      if (notifyHero && heroModes.has(id)) {
        window.dispatchEvent(
          new CustomEvent('meon:hero-focus', {
            detail: { mode: id, source: 'deeplink' }
          })
        );
      }
      return true;
    }

    /* Cold load: keep re-snapping instantaneously while deferred widgets expand document height */
    if (window.location.hash) {
      const initialHash = window.location.hash;
      const id = initialHash.replace(/^#/, '');
      if (validTargets.has(id)) {
        const alignIfUnscrolled = (notifyHero) => {
          if (userScrolled || window.location.hash !== initialHash) {
            stopSettleWatcher();
            return;
          }
          scrollToHash(initialHash, 'instant', notifyHero);
        };

        if ('ResizeObserver' in window) {
          settleObserver = new ResizeObserver(() => {
            alignIfUnscrolled(false);
          });
          settleObserver.observe(document.body);
          settleStopTimer = setTimeout(stopSettleWatcher, 1600);
        }

        requestAnimationFrame(() => {
          alignIfUnscrolled(true);
          requestAnimationFrame(() => alignIfUnscrolled(false));
        });

        setTimeout(() => alignIfUnscrolled(false), 120);
        setTimeout(() => alignIfUnscrolled(false), 360);
        window.addEventListener(
          'load',
          () => {
            alignIfUnscrolled(false);
            setTimeout(() => alignIfUnscrolled(false), 80);
          },
          { once: true }
        );
      }
    }

    window.addEventListener('hashchange', () => {
      stopSettleWatcher();
      const targetHash = window.location.hash;
      /* Instant snap prevents fighting native browser fragment scroll when location.hash changes */
      scrollToHash(targetHash, 'instant', true);
      requestAnimationFrame(() => {
        if (window.location.hash === targetHash) {
          scrollToHash(targetHash, 'instant', false);
        }
      });
    });

    document.querySelectorAll('a[href^="#"]').forEach((anchor) => {
      anchor.addEventListener('click', (e) => {
        const href = anchor.getAttribute('href');
        if (!href || href === '#') return;
        stopSettleWatcher();
        if (href === '#top') {
          e.preventDefault();
          const reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
          window.scrollTo({ top: 0, behavior: reduced ? 'instant' : 'smooth' });
          if (window.location.hash) {
            history.replaceState(null, '', window.location.pathname + window.location.search);
          }
          return;
        }
        const id = href.slice(1);
        if (validTargets.has(id)) {
          e.preventDefault();
          if (window.location.hash !== href) {
            history.pushState(null, '', href);
          }
          scrollToHash(href, 'smooth', true);
        }
      });
    });
  }

  function boot() {
    initConfigLinks();
    initCopyButtons();
    initThemeToggle();
    initNavPastCta();
    initMobileDrawer();
    initHeroFocusAndRotator();
    initStickyFocusListeners();
    initNavActiveHighlight();
    initDeepLinks();
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', boot);
  } else {
    boot();
  }
})();
