/* ==========================================================================
   Meon Family v2 — Hero Optical Depth Stage (hero-stage.js)
   Fixed 9.5px optical bokeh, 1:1 macOS 26 Liquid Glass Dock,
   live WebGL2 GPU Metal task shader & liquid orb via window.MeonShaders.
   ========================================================================== */

(function () {
  "use strict";

  var VALID_MODES = ["meonest", "meonow", "meonum"];

  var MODE_LINKS = {
    meonest: { href: "#meonest", label: "查看 Meonest 详解" },
    meonow: { href: "#meonow", label: "查看 Meonow 详解" },
    meonum: { href: "#meonum", label: "查看 Meonum 详解" }
  };

  var WATCH_SNAPSHOTS = [
    { pct: 81, fiveH: 81, week: 51, today: "652K", label: "刚刚" },
    { pct: 80, fiveH: 80, week: 51, today: "658K", label: "刚刷新" },
    { pct: 81, fiveH: 81, week: 52, today: "664K", label: "刚刷新" }
  ];

  function prefersReducedMotion() {
    return Boolean(
      window.matchMedia &&
      window.matchMedia("(prefers-reduced-motion: reduce)").matches
    );
  }

  function clamp(val, min, max) {
    return Math.min(max, Math.max(min, val));
  }

  function normalizeMode(raw) {
    var val = typeof raw === "string" ? raw.toLowerCase().trim() : "";
    return VALID_MODES.indexOf(val) !== -1 ? val : null;
  }

  /* Precision Apple Finder SVG (curved S-bridge + sky/ice-white split + nose shadow) */
  function buildFinderSvg() {
    return [
      '<svg width="42" height="42" viewBox="0 0 44 44" fill="none" aria-hidden="true">',
      '  <defs>',
      '    <clipPath id="hsFindClip"><rect width="44" height="44" rx="11"/></clipPath>',
      '    <linearGradient id="hsFindL" x1="10" y1="0" x2="14" y2="44" gradientUnits="userSpaceOnUse">',
      '      <stop offset="0%" stop-color="#52CEFF"/>',
      '      <stop offset="52%" stop-color="#2290FF"/>',
      '      <stop offset="100%" stop-color="#0D63EA"/>',
      '    </linearGradient>',
      '    <linearGradient id="hsFindR" x1="28" y1="0" x2="32" y2="44" gradientUnits="userSpaceOnUse">',
      '      <stop offset="0%" stop-color="#FFFFFF"/>',
      '      <stop offset="68%" stop-color="#EEF3FA"/>',
      '      <stop offset="100%" stop-color="#DFE7F4"/>',
      '    </linearGradient>',
      '    <filter id="hsFindSh" x="-4" y="-4" width="52" height="52" filterUnits="userSpaceOnUse">',
      '      <feDropShadow dx="-1.6" dy="0.8" stdDeviation="1.5" flood-color="#082a6b" flood-opacity="0.22"/>',
      '    </filter>',
      '  </defs>',
      '  <g clip-path="url(#hsFindClip)">',
      '    <rect width="44" height="44" fill="url(#hsFindL)"/>',
      '    <path d="M23.4 -1H45V45H22.4C19.8 36.2 19.6 29.4 22.8 25.8H18.4C18.2 17.4 19.8 7.8 23.4 -1Z" fill="url(#hsFindR)" filter="url(#hsFindSh)"/>',
      '    <rect x="12.2" y="13.8" width="2.7" height="5.4" rx="1.35" fill="#13233F"/>',
      '    <rect x="29.3" y="13.8" width="2.7" height="5.4" rx="1.35" fill="#13233F"/>',
      '    <path d="M11.6 29.6C15.4 34.4 28.6 34.4 32.4 29.6" stroke="#13233F" stroke-width="2.1" stroke-linecap="round"/>',
      '  </g>',
      '  <rect x="0.5" y="0.5" width="43" height="43" rx="10.5" stroke="rgba(255,255,255,0.48)"/>',
      '</svg>'
    ].join("");
  }

  /* Precision Apple Safari SVG (36 alternating radial dial ticks + 3D faceted needle) */
  function buildSafariSvg() {
    var ticks = [];
    for (var i = 0; i < 36; i++) {
      var angle = (i * 10 * Math.PI) / 180;
      var major = i % 2 === 0;
      var rOut = 15.8;
      var rIn = major ? 13.4 : 14.5;
      var x1 = (22 + Math.cos(angle) * rIn).toFixed(2);
      var y1 = (22 + Math.sin(angle) * rIn).toFixed(2);
      var x2 = (22 + Math.cos(angle) * rOut).toFixed(2);
      var y2 = (22 + Math.sin(angle) * rOut).toFixed(2);
      ticks.push(
        '<line x1="' + x1 + '" y1="' + y1 + '" x2="' + x2 + '" y2="' + y2 +
        '" stroke="rgba(255,255,255,' + (major ? "0.9" : "0.52") +
        ')" stroke-width="' + (major ? "0.95" : "0.65") + '" stroke-linecap="round"/>'
      );
    }

    return [
      '<svg width="36" height="36" viewBox="0 0 44 44" fill="none" aria-hidden="true">',
      '  <defs>',
      '    <radialGradient id="hsSafDial" cx="50%" cy="22%" r="82%">',
      '      <stop offset="0%" stop-color="#53C7FF"/>',
      '      <stop offset="48%" stop-color="#2281FF"/>',
      '      <stop offset="100%" stop-color="#0D4FD1"/>',
      '    </radialGradient>',
      '    <filter id="hsSafNeedleSh" x="8" y="8" width="28" height="28" filterUnits="userSpaceOnUse">',
      '      <feDropShadow dx="0" dy="1.4" stdDeviation="1.3" flood-color="#041c4d" flood-opacity="0.38"/>',
      '    </filter>',
      '  </defs>',
      '  <circle cx="22" cy="22" r="18.2" fill="url(#hsSafDial)" stroke="rgba(255,255,255,0.65)" stroke-width="1"/>',
      ticks.join(""),
      '  <g filter="url(#hsSafNeedleSh)">',
      '    <polygon points="22,22 31.8,12.2 24.4,24.4" fill="#FF5447"/>',
      '    <polygon points="22,22 31.8,12.2 19.6,19.6" fill="#D92E24"/>',
      '    <polygon points="22,22 12.2,31.8 19.6,19.6" fill="#FFFFFF"/>',
      '    <polygon points="22,22 12.2,31.8 24.4,24.4" fill="#D3DCEB"/>',
      '    <circle cx="22" cy="22" r="1.7" fill="#EEF3FA"/>',
      '  </g>',
      '</svg>'
    ].join("");
  }

  /* Glossy Chat / WeChat Overlapping Bubbles SVG */
  function buildChatSvg() {
    return [
      '<svg width="30" height="30" viewBox="0 0 32 32" fill="none" aria-hidden="true">',
      '  <path d="M13.2 6.8C7.9 6.8 3.6 10.3 3.6 14.7c0 2.4 1.3 4.6 3.4 6.1l-.8 2.9 3.1-1.5c1.2.4 2.5.6 3.9.6 5.3 0 9.6-3.5 9.6-7.9s-4.3-8.1-9.6-8.1z" fill="#ffffff" fill-opacity="0.96"/>',
      '  <circle cx="10.2" cy="13.4" r="1.2" fill="#18B84A"/>',
      '  <circle cx="16.2" cy="13.4" r="1.2" fill="#18B84A"/>',
      '  <path d="M21 13.6c-4.3 0-7.7 2.8-7.7 6.3s3.4 6.3 7.7 6.3c1.1 0 2.1-.2 3-.5l2.5 1.3-.7-2.4c1.7-1.2 2.9-2.8 2.9-4.7 0-3.5-3.4-6.3-7.7-6.3z" fill="#ffffff" stroke="#18B84A" stroke-width="0.9"/>',
      '  <circle cx="18.6" cy="19.1" r="1.05" fill="#18B84A"/>',
      '  <circle cx="23.4" cy="19.1" r="1.05" fill="#18B84A"/>',
      '</svg>'
    ].join("");
  }

  /* Action Mail White Layered Envelope Card SVG */
  function buildActionMailSvg() {
    return [
      '<svg width="24" height="24" viewBox="0 0 26 26" fill="none" aria-hidden="true">',
      '  <rect x="4" y="4.5" width="18" height="17" rx="4.2" fill="rgba(255,255,255,0.22)"/>',
      '  <path d="M6.2 7.2C6.2 6.1 7.1 5.2 8.2 5.2h9.6c1.1 0 2 .9 2 2v9.4c0 1.4-1.1 2.5-2.5 2.5H8.7c-1.4 0-2.5-1.1-2.5-2.5V7.2z" fill="#ffffff"/>',
      '  <path d="M6.5 12.2l5.4 3.5c.7.45 1.5.45 2.2 0l5.4-3.5" stroke="#193A8A" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>',
      '  <path d="M10.2 9.4h5.6" stroke="#93B4EE" stroke-width="1.4" stroke-linecap="round"/>',
      '</svg>'
    ].join("");
  }

  /* Remote Display Host Dual-Screen + 3 Policy Bars SVG */
  function buildRemoteHostSvg() {
    return [
      '<svg width="30" height="30" viewBox="0 0 32 32" fill="none" aria-hidden="true">',
      '  <rect x="4.5" y="9.5" width="13.5" height="9.5" rx="2.4" fill="#93C5FD"/>',
      '  <rect x="13" y="6.2" width="14.5" height="10.2" rx="2.6" fill="#2563EB" stroke="#ffffff" stroke-width="1.2"/>',
      '  <path d="M11.2 19.2v2.4M8.8 21.8h4.8" stroke="#2563EB" stroke-width="1.5" stroke-linecap="round"/>',
      '  <rect x="7" y="25.2" width="5.2" height="2" rx="1" fill="#2563EB"/>',
      '  <rect x="13.6" y="25.2" width="5.2" height="2" rx="1" fill="#CBD5E1"/>',
      '  <rect x="20.2" y="25.2" width="5.2" height="2" rx="1" fill="#CBD5E1"/>',
      '</svg>'
    ].join("");
  }

  /* Transfer Station Folded Paper Pocket SVG */
  function buildStashSvg() {
    return [
      '<svg width="38" height="38" viewBox="0 0 42 42" fill="none" aria-hidden="true">',
      '  <defs>',
      '    <linearGradient id="hsStashBg" x1="21" y1="6" x2="21" y2="38" gradientUnits="userSpaceOnUse">',
      '      <stop offset="0%" stop-color="#4B4F58"/>',
      '      <stop offset="100%" stop-color="#22252B"/>',
      '    </linearGradient>',
      '  </defs>',
      '  <rect x="4" y="6" width="34" height="31" rx="9" fill="url(#hsStashBg)"/>',
      '  <path d="M11 11.5l18.5-2.6c1-.1 1.9.6 2 1.6l1.3 10.2-22.2 2.4-1-9.6c-.1-1 .5-1.9 1.4-2z" fill="#E6EBF3"/>',
      '  <path d="M9.5 14.2h21.5c1 0 1.8.8 1.8 1.8v7.6H7.7V16c0-1 .8-1.8 1.8-1.8z" fill="#FFFFFF"/>',
      '  <path d="M4 18.8h10.5c1.1 0 2 .8 2.4 1.8.5 1.3 2 2.2 4.1 2.2s3.6-.9 4.1-2.2c.4-1 1.3-1.8 2.4-1.8H38V28c0 5-4 9-9 9H13c-5 0-9-4-9-9v-9.2z" fill="url(#hsStashBg)"/>',
      '  <rect x="4.5" y="6.5" width="33" height="30" rx="8.5" stroke="rgba(255,255,255,0.16)"/>',
      '</svg>'
    ].join("");
  }

  /* Authentic macOS Sky-Blue Downloads Folder SVG */
  function buildDownloadsFolderSvg() {
    return [
      '<svg width="40" height="38" viewBox="0 0 44 40" fill="none" aria-hidden="true">',
      '  <defs>',
      '    <linearGradient id="hsFoldBack" x1="22" y1="3" x2="22" y2="16" gradientUnits="userSpaceOnUse">',
      '      <stop offset="0%" stop-color="#5EC2FF"/>',
      '      <stop offset="100%" stop-color="#359CF1"/>',
      '    </linearGradient>',
      '    <linearGradient id="hsFoldFront" x1="22" y1="10" x2="22" y2="37" gradientUnits="userSpaceOnUse">',
      '      <stop offset="0%" stop-color="#85D7FF"/>',
      '      <stop offset="48%" stop-color="#55B9FA"/>',
      '      <stop offset="100%" stop-color="#369BEB"/>',
      '    </linearGradient>',
      '  </defs>',
      '  <path d="M3 9.5C3 6.5 5.4 4.2 8.4 4.2h7.6c1.5 0 2.9.7 3.8 1.9l1.3 1.7c.5.7 1.3 1.1 2.2 1.1h12.3c3 0 5.4 2.4 5.4 5.4v17.2c0 3-2.4 5.4-5.4 5.4H8.4C5.4 36.9 3 34.5 3 31.5V9.5z" fill="url(#hsFoldBack)"/>',
      '  <rect x="3" y="10.4" width="38" height="26.5" rx="5.4" fill="url(#hsFoldFront)"/>',
      '  <path d="M6.5 11.1h31" stroke="rgba(255,255,255,0.65)" stroke-width="1" stroke-linecap="round"/>',
      '  <circle cx="22" cy="24.2" r="7.2" stroke="rgba(21,98,176,0.48)" stroke-width="1.5"/>',
      '  <path d="M22 20.2v7.6M18.9 25l3.1 3.1 3.1-3.1" stroke="rgba(21,98,176,0.6)" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round"/>',
      '</svg>'
    ].join("");
  }

  /* Authentic macOS Translucent Metallic Mesh Trash Can SVG */
  function buildTrashSvg() {
    return [
      '<svg width="36" height="38" viewBox="0 0 38 40" fill="none" aria-hidden="true">',
      '  <defs>',
      '    <linearGradient id="hsTrashBody" x1="6" y1="10" x2="32" y2="36" gradientUnits="userSpaceOnUse">',
      '      <stop offset="0%" stop-color="#EEF2F8" stop-opacity="0.92"/>',
      '      <stop offset="50%" stop-color="#D2D9E4" stop-opacity="0.82"/>',
      '      <stop offset="100%" stop-color="#B8C1CF" stop-opacity="0.88"/>',
      '    </linearGradient>',
      '    <linearGradient id="hsTrashRim" x1="5" y1="6" x2="33" y2="11" gradientUnits="userSpaceOnUse">',
      '      <stop offset="0%" stop-color="#FFFFFF"/>',
      '      <stop offset="50%" stop-color="#D3DAE5"/>',
      '      <stop offset="100%" stop-color="#A8B2C2"/>',
      '    </linearGradient>',
      '  </defs>',
      '  <ellipse cx="19" cy="10.2" rx="12.2" ry="3.2" fill="#9AA5B7" fill-opacity="0.45"/>',
      '  <path d="M11.5 9.8l3.5-3.4 4.2 1.8 4.4-2.1 3.2 3.7z" fill="#FFFFFF" fill-opacity="0.92"/>',
      '  <path d="M14.2 9.4l2.2-2.6 2.8 2.4z" fill="#60A5FA" fill-opacity="0.72"/>',
      '  <path d="M21 9.5l2.8-2.4 2.2 2.2z" fill="#FBBF24" fill-opacity="0.78"/>',
      '  <path d="M6.8 10.2L10 34.4c.3 2.1 4.1 3.4 9 3.4s8.7-1.3 9-3.4l3.2-24.2H6.8z" fill="url(#hsTrashBody)" stroke="rgba(255,255,255,0.75)" stroke-width="0.8"/>',
      '  <path d="M11 12l2.1 24.4M15.2 12.6l1.1 24.6M19 12.8v24.6M22.8 12.6l-1.1 24.6M27 12l-2.1 24.4" stroke="rgba(120,132,152,0.34)" stroke-width="0.8"/>',
      '  <path d="M7.8 17.5c6 1.6 16.4 1.6 22.4 0M8.8 24.5c5.4 1.4 15 1.4 20.4 0M9.8 31.2c4.8 1.2 13.6 1.2 18.4 0" stroke="rgba(120,132,152,0.26)" stroke-width="0.75"/>',
      '  <ellipse cx="19" cy="10.2" rx="12.4" ry="3.2" fill="none" stroke="url(#hsTrashRim)" stroke-width="1.6"/>',
      '</svg>'
    ].join("");
  }

  function buildStageMarkup() {
    return [
      '<div class="hs-root" data-mode="meonest" data-mac-locked="false" data-watch-pulling="false">',

      '  <div class="hs-controls">',
      '    <div class="hs-mode-bar" role="tablist" aria-label="切换桌面、手机或手表演示视角">',
      '      <span class="hs-mode-pill" aria-hidden="true"></span>',
      '      <button type="button" class="hs-mode-btn" role="tab" data-mode="meonest" aria-selected="true">',
      '        <span class="hs-mode-dot hs-mode-dot--blue" aria-hidden="true"></span>',
      '        <span>Meonest · 桌面</span>',
      '      </button>',
      '      <button type="button" class="hs-mode-btn" role="tab" data-mode="meonow" aria-selected="false">',
      '        <span class="hs-mode-dot hs-mode-dot--orange" aria-hidden="true"></span>',
      '        <span>Meonow · 手机</span>',
      '      </button>',
      '      <button type="button" class="hs-mode-btn" role="tab" data-mode="meonum" aria-selected="false">',
      '        <span class="hs-mode-dot hs-mode-dot--ink" aria-hidden="true"></span>',
      '        <span>Meonum · 手表</span>',
      '      </button>',
      '    </div>',
      '  </div>',

      '  <div class="hs-stage-shell">',
      '    <div class="hs-stage" data-hs-stage>',

      /* --- Masked Pastel Sky-Lilac-Apricot Atmosphere + Daylight macOS Desktop --- */
      '      <div class="hs-atmosphere-wrap" aria-hidden="true">',
      '        <div class="hs-blur-plane">',
      '          <div class="hs-sky"></div>',
      '          <div class="hs-desktop-bg">',

      '            <div class="hs-menubar">',
      '              <div class="hs-mb-left">',
      '                <svg width="11" height="13" viewBox="0 0 12 14" fill="currentColor" aria-hidden="true">',
      '                  <path d="M9.7 7.4c0-1.5 1.2-2.2 1.3-2.3-.7-1-1.8-1.2-2.2-1.2-.9-.1-1.8.6-2.3.6-.5 0-1.2-.5-2-.5-1 0-2 .6-2.5 1.5-1.1 1.9-.3 4.7.8 6.2.5.7 1.1 1.6 1.9 1.5.8 0 1.1-.5 2-.5.9 0 1.2.5 2 .5.8 0 1.4-.7 1.9-1.5.6-.9.8-1.7.8-1.8 0 0-1.7-.6-1.7-2.5zM8.1 2.8c.4-.5.7-1.2.6-1.9-.6 0-1.4.4-1.8.9-.4.4-.7 1.1-.6 1.8.7.1 1.4-.3 1.8-.8z"/>',
      '                </svg>',
      '                <span class="hs-mb-app">Meonest</span>',
      '                <span class="hs-mb-muted">文件</span>',
      '                <span class="hs-mb-muted">编辑</span>',
      '                <span class="hs-mb-muted">视图</span>',
      '                <span class="hs-mb-muted">窗口</span>',
      '              </div>',
      '              <div class="hs-mb-right">',
      '                <span class="hs-mb-status"><span class="hs-mb-status-dot"></span>在线就绪</span>',
      '                <svg width="13" height="10" viewBox="0 0 16 12" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round">',
      '                  <path d="M1.5 4.2a9.2 9.2 0 0 1 13 0M4.2 7a5.4 5.4 0 0 1 7.6 0M7 9.8a1.4 1.4 0 0 1 2 0"/>',
      '                </svg>',
      '                <span class="hs-mb-time">周二 09:41</span>',
      '              </div>',
      '            </div>',

      '            <div class="hs-win hs-win-figma">',
      '              <div class="hs-win-chrome">',
      '                <span class="hs-lights"><i></i><i></i><i></i></span>',
      '                <span class="hs-win-title">Design_System_v3</span>',
      '                <span class="hs-win-pill">100%</span>',
      '              </div>',
      '              <div class="hs-figma-body">',
      '                <div class="hs-figma-layers">',
      '                  <div class="hs-figma-layer-hd">图层</div>',
      '                  <div class="hs-figma-layer is-active">Hero_Stage</div>',
      '                  <div class="hs-figma-layer">Dock_Glass_v2</div>',
      '                  <div class="hs-figma-layer">Color_Tokens</div>',
      '                  <div class="hs-figma-layer">App_Icons</div>',
      '                </div>',
      '                <div class="hs-figma-canvas">',
      '                  <div class="hs-artboard">',
      '                    <span class="hs-artboard-tag">Meon Family · UI Tokens</span>',
      '                    <div class="hs-swatch-row">',
      '                      <div class="hs-swatch hs-swatch--blue"></div>',
      '                      <div class="hs-swatch hs-swatch--orange"></div>',
      '                      <div class="hs-swatch hs-swatch--cloud"></div>',
      '                    </div>',
      '                    <div class="hs-figma-bars">',
      '                      <div class="hs-figma-bar"></div>',
      '                      <div class="hs-figma-bar hs-figma-bar--mid"></div>',
      '                      <div class="hs-figma-bar hs-figma-bar--short"></div>',
      '                    </div>',
      '                  </div>',
      '                </div>',
      '              </div>',
      '            </div>',

      '            <div class="hs-win hs-win-term">',
      '              <div class="hs-win-chrome">',
      '                <span class="hs-lights"><i></i><i></i><i></i></span>',
      '                <span class="hs-win-title">meonest — zsh · 任务会话</span>',
      '                <span class="hs-win-pill">2 进行中</span>',
      '              </div>',
      '              <div class="hs-term-body">',
      '                <div class="hs-term-line"><span class="hs-term-prompt">~</span><span>swift build -c release --target MeonBar</span></div>',
      '                <div class="hs-term-line"><span class="hs-term-ok">✓</span><span>Build complete (1.84s) · arm64</span></div>',
      '                <div class="hs-term-line"><span class="hs-term-ok">✓</span><span>cargo test -p rc-core <span class="hs-term-dim">— 42 passed</span></span></div>',
      '                <div class="hs-term-block" data-term-codex>',
      '                  <span class="hs-term-badge" data-term-codex-state>● Codex · 等你在底栏确认</span>',
      '                  <span class="hs-term-dim">$ ./Scripts/build_and_run.sh --verify</span>',
      '                </div>',
      '              </div>',
      '            </div>',

      '            <div class="hs-desktop-lock-veil">',
      '              <span class="hs-desktop-lock-badge">Mac 屏幕已锁 · 指令刚生效</span>',
      '            </div>',

      '          </div>',
      '        </div>',
      '        <div class="hs-grain"></div>',
      '      </div>',

      /* --- Subtle Optical Connection Curves --- */
      '      <svg class="hs-bridge-svg" viewBox="0 0 1200 680" preserveAspectRatio="none" aria-hidden="true">',
      '        <path class="hs-bridge-path hs-bridge-path--desk-phone" d="M 730 572 C 878 556, 948 446, 992 326" />',
      '        <path class="hs-bridge-path hs-bridge-path--desk-watch" d="M 755 578 C 915 572, 1020 526, 1074 442" />',
      '        <path class="hs-bridge-path hs-bridge-path--active-phone" d="M 600 578 L 600 478" />',
      '        <path id="hs-watch-beam-path" class="hs-bridge-path hs-bridge-path--active-watch" d="M 600 578 C 588 518, 612 484, 600 420" />',
      '        <circle class="hs-bridge-photon" r="5" cx="600" cy="578" data-watch-photon />',
      '      </svg>',

      /* --- Foreground Layer A: Meonest 1:1 macOS 26 Dock + Approval Toast --- */
      '      <div class="hs-dock-layer" data-dock-layer>',
      '        <div class="hs-dock-stage-anchor">',

      '          <div class="hs-toast-wrap">',
      '            <div class="hs-toast" data-toast data-approval="pending" role="region" aria-label="Codex 快捷命令确认">',
      '              <div class="hs-toast-top">',
      '                <div class="hs-toast-head">',
      '                  <div class="hs-orb-wrap" aria-hidden="true">',
      '                    <canvas class="hs-orb-shader-canvas" data-orb-shader width="68" height="68"></canvas>',
      '                  </div>',
      '                  <div class="hs-toast-meta">',
      '                    <div class="hs-toast-kicker">',
      '                      <span class="hs-toast-tool">Codex</span>',
      '                      <span class="hs-toast-state" data-toast-state>等你确认</span>',
      '                    </div>',
      '                    <div class="hs-toast-title">Meonest · 构建校验</div>',
      '                    <div class="hs-toast-sub" data-toast-sub>请求在终端运行构建脚本</div>',
      '                  </div>',
      '                </div>',
      '                <button type="button" class="hs-toast-close" data-toast-close aria-label="收起确认浮层">×</button>',
      '              </div>',
      '              <div class="hs-toast-cmd">./Scripts/build_and_run.sh --verify</div>',
      '              <div class="hs-toast-progress" aria-hidden="true"><div class="hs-toast-progress-bar"></div></div>',
      '              <div class="hs-toast-actions" data-toast-actions>',
      '                <div class="hs-toast-btn-group">',
      '                  <button type="button" class="hs-toast-btn hs-toast-btn--allow" data-approve-action="allow">允许</button>',
      '                  <button type="button" class="hs-toast-btn hs-toast-btn--soft" data-approve-action="session">本会话</button>',
      '                  <button type="button" class="hs-toast-btn hs-toast-btn--soft" data-approve-action="deny">拒绝</button>',
      '                </div>',
      '                <span class="hs-toast-footnote">不切窗口直接批</span>',
      '              </div>',
      '            </div>',
      '          </div>',

      '          <div class="hs-dock-wrap" data-dock-wrap>',
      '            <div class="hs-dock" data-dock role="toolbar" aria-label="Meonest macOS 液态玻璃底栏">',

      /* 1. Active AI Task Capsule (WebGL2 Metal Shader + Real Antigravity Icon) */
      '              <div class="hs-dock-item" data-dock-mag="1" data-mag-max="1.05" data-lift-max="-3">',
      '                <button type="button" class="hs-dock-ai-pill" data-ai-pill data-approval="pending" aria-expanded="true" title="点按展开或收起确认浮层">',
      '                  <canvas class="hs-ai-shader-canvas" data-task-shader aria-hidden="true"></canvas>',
      '                  <span class="hs-dock-ai-content">',
      '                    <span class="hs-dock-ai-row">',
      '                      <span class="hs-dock-ai-name">三端协议校验与构建</span>',
      '                      <span class="hs-dock-ai-right">',
      '                        <span class="hs-dock-ai-count">1/2</span>',
      '                        <span class="hs-dock-ai-provider"><img src="./assets/providers/antigravity.png" alt="" width="12" height="12" /></span>',
      '                      </span>',
      '                    </span>',
      '                    <span class="hs-dock-ai-subrow">',
      '                      <span class="hs-dock-ai-sub"><span class="hs-dock-ai-phase" data-ai-phase>思考中</span><span data-ai-pill-sub> · 检查跨端同步与单测…</span></span>',
      '                      <span class="hs-dock-ai-age">4m</span>',
      '                    </span>',
      '                  </span>',
      '                </button>',
      '              </div>',

      /* 2. AI Quota Crystal Hex Tile (56% / 5d) */
      '              <div class="hs-dock-item" data-dock-mag="1" data-tip="AI 额度 · 剩 56%（5 天重置）">',
      '                <button type="button" class="hs-squircle hs-tile-quota" data-dock-jump="meonum" aria-label="AI 额度剩余 56%">',
      '                  <strong data-dock-quota-pct>56%</strong>',
      '                  <span>5d</span>',
      '                </button>',
      '              </div>',

      /* 3. Hardware Monitor Crystal Hex Tile (46° / 27% + cyan dot) */
      '              <div class="hs-dock-item hs-dock-item--hide-mobile" data-dock-mag="1" data-tip="本机状态 · 46°C · 占用 27%">',
      '                <button type="button" class="hs-squircle hs-tile-sys" aria-label="本机温度 46 度 CPU 占用 27%">',
      '                  <strong>46°</strong>',
      '                  <span>27%</span>',
      '                </button>',
      '                <span class="hs-app-dot hs-app-dot--cyan" aria-hidden="true"></span>',
      '              </div>',

      /* 4. Precision Apple Finder */
      '              <div class="hs-dock-item" data-dock-mag="1" data-tip="访达">',
      '                <button type="button" class="hs-squircle hs-app-finder" aria-label="访达">' + buildFinderSvg() + '</button>',
      '                <span class="hs-app-dot" aria-hidden="true"></span>',
      '              </div>',

      /* 5. Precision Apple Safari (36 radial ticks + faceted needle) */
      '              <div class="hs-dock-item hs-dock-item--hide-mobile" data-dock-mag="1" data-tip="Safari 浏览器">',
      '                <button type="button" class="hs-squircle hs-app-safari" aria-label="Safari 浏览器">' + buildSafariSvg() + '</button>',
      '                <span class="hs-app-dot" aria-hidden="true"></span>',
      '              </div>',

      /* 6. Antigravity Official Icon + Active Pill Bar */
      '              <div class="hs-dock-item hs-dock-item--hide-tablet hs-dock-item--hide-mobile" data-dock-mag="1" data-tip="Antigravity">',
      '                <button type="button" class="hs-squircle hs-app-agy" aria-label="Antigravity">',
      '                  <img src="./assets/providers/antigravity.png" alt="" width="28" height="28" />',
      '                </button>',
      '                <span class="hs-app-dot hs-app-dot--bar" aria-hidden="true"></span>',
      '              </div>',

      /* 7. Figma Official 5-Petal Geometry */
      '              <div class="hs-dock-item hs-dock-item--hide-sm-mobile" data-dock-mag="1" data-tip="Figma · Design_System_v3">',
      '                <button type="button" class="hs-squircle hs-app-figma" aria-label="Figma">',
      '                  <svg width="20" height="28" viewBox="0 0 38 57" fill="none" aria-hidden="true">',
      '                    <path d="M19 28.5A9.5 9.5 0 1 1 28.5 19 9.5 9.5 0 0 1 19 28.5Z" fill="#1ABCFE"/>',
      '                    <path d="M9.5 47.5A9.5 9.5 0 0 1 19 38v9.5a9.5 9.5 0 0 1-9.5 0Z" fill="#0ACF83"/>',
      '                    <path d="M19 0v19h9.5a9.5 9.5 0 1 0 0-19H19Z" fill="#FF7262"/>',
      '                    <path d="M0 9.5A9.5 9.5 0 0 0 9.5 19H19V0H9.5A9.5 9.5 0 0 0 0 9.5Z" fill="#F24E1E"/>',
      '                    <path d="M0 28.5A9.5 9.5 0 0 0 9.5 38H19V19H9.5A9.5 9.5 0 0 0 0 28.5Z" fill="#A259FF"/>',
      '                  </svg>',
      '                </button>',
      '                <span class="hs-app-dot" aria-hidden="true"></span>',
      '              </div>',

      /* 8. Chat / WeChat Glossy Emerald + Badge 2 */
      '              <div class="hs-dock-item hs-dock-item--hide-tablet hs-dock-item--hide-mobile" data-dock-mag="1" data-tip="消息 · 2 条未读">',
      '                <button type="button" class="hs-squircle hs-app-chat" aria-label="消息 2 条未读">' + buildChatSvg() + '<span class="hs-badge-count">2</span></button>',
      '                <span class="hs-app-dot" aria-hidden="true"></span>',
      '              </div>',

      /* 9. Active Terminal Frosted Glass Capsule (>_ Meonest · Glass) */
      '              <div class="hs-dock-item hs-dock-item--hide-md hs-dock-item--hide-tablet hs-dock-item--hide-mobile" data-dock-mag="1" data-mag-max="1.06" data-lift-max="-3" data-tip="终端 · Meonest Glass">',
      '                <button type="button" class="hs-dock-glass-pill" aria-label="终端 Meonest Glass">',
      '                  <span class="hs-term-mini-ico" aria-hidden="true">',
      '                    <svg width="15" height="15" viewBox="0 0 18 18" fill="none">',
      '                      <path d="M4.5 6L8 9l-3.5 3" stroke="#ffffff" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>',
      '                      <path d="M9.5 12h4" stroke="#93c5fd" stroke-width="1.8" stroke-linecap="round"/>',
      '                    </svg>',
      '                  </span>',
      '                  <span class="hs-dock-glass-label">Meonest · Glass</span>',
      '                </button>',
      '              </div>',

      /* 10. Action Mail Sapphire Hex Tile (badge 5 + green dot) */
      '              <div class="hs-dock-item" data-dock-mag="1" data-tip="行动邮件 · 5 封待看">',
      '                <button type="button" class="hs-squircle hs-tile-mail" aria-label="行动邮件 5 封待看">' + buildActionMailSvg() + '<span class="hs-badge-count">5</span></button>',
      '                <span class="hs-app-dot hs-app-dot--green" aria-hidden="true"></span>',
      '              </div>',

      /* 11. Remote Display Host Porcelain Tile */
      '              <div class="hs-dock-item" data-dock-mag="1" data-tip="远控连入 · 点一下切手机视角">',
      '                <button type="button" class="hs-squircle hs-tile-remote" data-dock-jump="meonow" aria-label="远控在线，点按切换至手机视角">' + buildRemoteHostSvg() + '</button>',
      '              </div>',

      /* 12. Hairline Divider -> Transfer Station -> Downloads Folder -> Trash Can */
      '              <span class="hs-dock-sep hs-dock-item--hide-mobile" aria-hidden="true"></span>',

      '              <div class="hs-dock-item hs-dock-item--hide-md hs-dock-item--hide-tablet hs-dock-item--hide-mobile" data-dock-mag="1" data-tip="临时中转站">',
      '                <button type="button" class="hs-tile-raw" aria-label="临时中转站">' + buildStashSvg() + '</button>',
      '              </div>',

      '              <div class="hs-dock-item hs-dock-item--hide-tablet hs-dock-item--hide-mobile" data-dock-mag="1" data-tip="下载文件夹">',
      '                <button type="button" class="hs-tile-raw" aria-label="下载文件夹">' + buildDownloadsFolderSvg() + '</button>',
      '              </div>',

      '              <div class="hs-dock-item hs-dock-item--hide-mobile" data-dock-mag="1" data-tip="废纸篓">',
      '                <button type="button" class="hs-tile-raw" aria-label="废纸篓">' + buildTrashSvg() + '</button>',
      '              </div>',

      '            </div>',
      '          </div>',

      '        </div>',
      '      </div>',

      /* --- Foreground Layer B: Interactive Meonow Floating Mobile Stage --- */
      '      <div class="hs-phone-layer" data-phone-layer>',
      '        <div class="hs-phone-shell" data-phone-shell>',
      '          <div class="hs-phone" role="region" aria-label="Meonow 手机轻工作台演示">',
      '            <div class="hs-phone-screen">',
      '              <div class="hs-phone-notch" aria-hidden="true"></div>',
      '              <div class="hs-phone-statusbar" aria-hidden="true">',
      '                <span>09:41</span>',
      '                <span>5G · 94%</span>',
      '              </div>',

      '              <div class="hs-phone-head">',
      '                <div class="hs-phone-host">',
      '                  <img src="./assets/icon-meonow.webp" alt="" width="20" height="20" />',
      '                  <span>Meon MacBook Pro</span>',
      '                </div>',
      '                <span class="hs-phone-conn" data-phone-conn>',
      '                  <span class="hs-phone-conn-dot"></span>',
      '                  <span data-phone-conn-text>局域网 · 2ms</span>',
      '                </span>',
      '              </div>',

      '              <div class="hs-phone-primary-row">',
      '                <button type="button" class="hs-phone-cta" data-phone-action="stream" aria-pressed="false">',
      '                  <svg width="13" height="13" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">',
      '                    <path d="M2.5 6V3.5A1 1 0 0 1 3.5 2.5H6M10 2.5h2.5a1 1 0 0 1 1 1V6M13.5 10v2.5a1 1 0 0 1-1 1H10M6 13.5H3.5a1 1 0 0 1-1-1V10"/>',
      '                  </svg>',
      '                  <span data-stream-label>进入全屏</span>',
      '                </button>',
      '                <button type="button" class="hs-phone-wake" data-phone-action="wake">唤醒</button>',
      '              </div>',

      '              <div class="hs-phone-card">',
      '                <div class="hs-phone-card-hd">',
      '                  <span>不用开画面，直接控 Mac</span>',
      '                  <span class="hs-phone-tag">零视频流</span>',
      '                </div>',
      '                <div class="hs-phone-quick-grid">',
      '                  <button type="button" class="hs-phone-qbtn is-active" data-phone-action="landscape">横屏</button>',
      '                  <button type="button" class="hs-phone-qbtn" data-phone-action="portrait">竖屏</button>',
      '                  <button type="button" class="hs-phone-qbtn" data-phone-action="lock">锁屏</button>',
      '                </div>',
      '                <div class="hs-phone-receipt" data-phone-receipt aria-live="polite">小事直接发指令，不拉画面更省电</div>',
      '              </div>',

      '              <div class="hs-phone-ai" data-phone-ai>',
      '                <span class="hs-phone-ai-l">',
      '                  <span class="hs-phone-ai-dot" aria-hidden="true"></span>',
      '                  <span data-phone-ai-text>Codex · 1 条等你确认</span>',
      '                </span>',
      '                <span class="hs-phone-ai-r" data-phone-ai-pct>AGY 81%</span>',
      '              </div>',

      '            </div>',
      '          </div>',
      '          <div class="hs-bridge-pill" aria-hidden="true">',
      '            <span>连着桌上的 Mac，随时接着用</span>',
      '          </div>',
      '        </div>',
      '      </div>',

      /* --- Foreground Layer C: Sculptural Minimal Meonum Circular OLED Watch --- */
      '      <div class="hs-watch-layer" data-watch-layer>',
      '        <div class="hs-watch-shell" data-watch-shell>',
      '          <div class="hs-watch" role="region" aria-label="Meonum 抬腕查额度演示">',
      '            <div class="hs-watch-oled">',
      '              <svg class="hs-watch-ring-svg" viewBox="0 0 192 192" aria-hidden="true">',
      '                <circle cx="96" cy="96" r="89" fill="none" stroke="rgba(255,255,255,0.1)" stroke-width="5" />',
      '                <circle class="hs-watch-arc-5h" data-watch-arc-5h cx="96" cy="96" r="89" fill="none" stroke="#2575fc" stroke-width="5" stroke-linecap="round" stroke-dasharray="559.20" stroke-dashoffset="106.25" />',
      '                <circle cx="96" cy="96" r="80" fill="none" stroke="rgba(255,255,255,0.08)" stroke-width="3.8" />',
      '                <circle class="hs-watch-arc-wk" data-watch-arc-wk cx="96" cy="96" r="80" fill="none" stroke="#f57e20" stroke-width="3.8" stroke-linecap="round" stroke-dasharray="502.65" stroke-dashoffset="246.30" />',
      '              </svg>',
      '              <div class="hs-watch-face">',
      '                <span class="hs-watch-src">',
      '                  <span class="hs-watch-src-dot" aria-hidden="true"></span>',
      '                  <span data-watch-src>MacBook Pro · 刚刚</span>',
      '                </span>',
      '                <span class="hs-watch-kicker">AGY</span>',
      '                <strong class="hs-watch-pct" data-watch-pct>81%</strong>',
      '                <span class="hs-watch-sub" data-watch-sub>5h 81% · 周限 51%</span>',
      '                <span class="hs-watch-chord" data-watch-chord>1 待确认 · 652K 今日</span>',
      '              </div>',
      '            </div>',
      '          </div>',

      '          <div class="hs-watch-controls">',
      '            <button type="button" class="hs-watch-pull-btn" data-watch-pull>',
      '              <span class="hs-watch-pull-dot" aria-hidden="true"></span>',
      '              <span>按需直拉</span>',
      '            </button>',
      '            <span class="hs-watch-pull-status" data-watch-status aria-live="polite">抬腕查一眼，看完就断开</span>',
      '          </div>',
      '        </div>',
      '      </div>',

      '    </div>',
      '  </div>',
      '</div>'
    ].join("\n");
  }

  function initHeroStage() {
    var mount = document.getElementById("hero-stage-mount");
    if (!mount || mount.dataset.hsMounted === "true") return;
    mount.dataset.hsMounted = "true";
    mount.innerHTML = buildStageMarkup();

    var root = mount.querySelector(".hs-root");
    var modeBar = mount.querySelector(".hs-mode-bar");
    var modePill = mount.querySelector(".hs-mode-pill");
    var modeButtons = Array.prototype.slice.call(mount.querySelectorAll(".hs-mode-btn"));
    var detailLink = mount.querySelector("[data-detail-link]");
    var detailLabel = mount.querySelector("[data-detail-label]");

    var toast = mount.querySelector("[data-toast]");
    var toastStateEl = mount.querySelector("[data-toast-state]");
    var toastSubEl = mount.querySelector("[data-toast-sub]");
    var toastActionsEl = mount.querySelector("[data-toast-actions]");
    var toastCloseBtn = mount.querySelector("[data-toast-close]");
    var orbCanvas = mount.querySelector("[data-orb-shader]");

    var aiPill = mount.querySelector("[data-ai-pill]");
    var aiPhaseEl = mount.querySelector("[data-ai-phase]");
    var aiPillSub = mount.querySelector("[data-ai-pill-sub]");
    var taskShaderCanvas = mount.querySelector("[data-task-shader]");
    var dock = mount.querySelector("[data-dock]");
    var dockWrap = mount.querySelector("[data-dock-wrap]");

    var termCodexBlock = mount.querySelector("[data-term-codex]");
    var termCodexState = mount.querySelector("[data-term-codex-state]");

    var phoneShell = mount.querySelector("[data-phone-shell]");
    var phoneConnText = mount.querySelector("[data-phone-conn-text]");
    var phoneReceipt = mount.querySelector("[data-phone-receipt]");
    var phoneAi = mount.querySelector("[data-phone-ai]");
    var phoneAiText = mount.querySelector("[data-phone-ai-text]");
    var phoneAiPct = mount.querySelector("[data-phone-ai-pct]");
    var streamBtn = mount.querySelector('[data-phone-action="stream"]');
    var streamLabel = mount.querySelector("[data-stream-label]");

    var watchShell = mount.querySelector("[data-watch-shell]");
    var watchPullBtn = mount.querySelector("[data-watch-pull]");
    var watchStatusEl = mount.querySelector("[data-watch-status]");
    var watchSrcEl = mount.querySelector("[data-watch-src]");
    var watchPctEl = mount.querySelector("[data-watch-pct]");
    var watchSubEl = mount.querySelector("[data-watch-sub]");
    var watchChordEl = mount.querySelector("[data-watch-chord]");
    var watchArc5h = mount.querySelector("[data-watch-arc-5h]");
    var watchArcWk = mount.querySelector("[data-watch-arc-wk]");
    var watchPhoton = mount.querySelector("[data-watch-photon]");
    var watchBeamPath = mount.querySelector("#hs-watch-beam-path");

    var state = {
      mode: "meonest",
      approval: "pending", // pending | approved | denied
      toastOpen: true,
      streaming: false,
      wakeTimer: null,
      pulling: false,
      pullTimers: [],
      pullRaf: null,
      snapshotIndex: 0,
      userLockedMode: false,
      stageHovered: false
    };

    /* ----------------------------------------------------------------------
       A. Mount Real WebGL2 Metal Shaders (Safe Integration with window.MeonShaders)
       ---------------------------------------------------------------------- */
    var taskShaderCtrl = null;
    var orbShaderCtrl = null;

    function mountWebGLShaders() {
      var api = window.MeonShaders;
      if (!api) return;
      if (!taskShaderCtrl && taskShaderCanvas && typeof api.mountTaskShader === "function") {
        try {
          taskShaderCtrl = api.mountTaskShader(taskShaderCanvas, {
            style: 0,
            state: state.approval === "approved" ? "working" : "thinking",
            front: 0.78
          });
        } catch (err) {
          taskShaderCtrl = null;
        }
      }
      if (!orbShaderCtrl && orbCanvas && typeof api.mountOrbShader === "function") {
        try {
          orbShaderCtrl = api.mountOrbShader(orbCanvas, {
            state: state.approval === "approved" ? "working" : "waiting"
          });
        } catch (err) {
          orbShaderCtrl = null;
        }
      }
    }

    mountWebGLShaders();

    function notifyStageInteract() {
      state.userLockedMode = true;
      try {
        window.dispatchEvent(
          new CustomEvent("meon:hero-focus", {
            detail: { mode: state.mode, source: "hero-stage", userInteract: true }
          })
        );
      } catch (err) {}
    }

    root.addEventListener("pointerenter", function () {
      state.stageHovered = true;
    });

    root.addEventListener("pointerleave", function () {
      state.stageHovered = false;
    });

    /* ----------------------------------------------------------------------
       B. Fixed 9.5px Optical Bokeh per Mode + 3-Device Switcher
       ---------------------------------------------------------------------- */
    function applyModeOpticalDepth() {
      var bgBlur = 9.5;
      if (state.mode === "meonow") bgBlur = 14.5;
      else if (state.mode === "meonum") bgBlur = 15.5;
      mount.style.setProperty("--hs-bg-blur", bgBlur.toFixed(1) + "px");

      var linkMeta = MODE_LINKS[state.mode] || MODE_LINKS.meonest;
      if (detailLink) detailLink.setAttribute("href", linkMeta.href);
      if (detailLabel) detailLabel.textContent = linkMeta.label;
    }

    function positionModePill() {
      var activeBtn = modeBar.querySelector('.hs-mode-btn[aria-selected="true"]');
      if (!activeBtn || !modePill) return;
      var barRect = modeBar.getBoundingClientRect();
      var btnRect = activeBtn.getBoundingClientRect();
      if (!btnRect.width) return;
      var offsetX = btnRect.left - barRect.left - 3;
      modePill.style.width = btnRect.width + "px";
      modePill.style.transform = "translate3d(" + offsetX.toFixed(1) + "px, 0, 0)";
    }

    function setMode(nextMode, emitEvent) {
      var normalized = normalizeMode(nextMode);
      if (!normalized) return;
      state.mode = normalized;
      root.setAttribute("data-mode", normalized);

      modeButtons.forEach(function (btn) {
        var selected = btn.getAttribute("data-mode") === normalized;
        btn.setAttribute("aria-selected", selected ? "true" : "false");
      });

      positionModePill();
      applyModeOpticalDepth();

      if (emitEvent) {
        try {
          window.dispatchEvent(
            new CustomEvent("meon:hero-focus", {
              detail: { mode: normalized, source: "hero-stage" }
            })
          );
        } catch (err) {}
      }
    }

    modeButtons.forEach(function (btn) {
      btn.addEventListener("click", function () {
        state.userLockedMode = true;
        setMode(btn.getAttribute("data-mode"), true);
      });
    });

    /* Sync with Hero 3 official icons & auto-rotator via `meon:hero-focus` */
    window.addEventListener("meon:hero-focus", function (e) {
      var detail = e && e.detail;
      if (detail && detail.source === "hero-stage") return;
      var isAuto = Boolean(
        detail && (
          detail.auto === true ||
          detail.source === "auto" ||
          detail.source === "hero-auto" ||
          detail.source === "hero-autorotate"
        )
      );
      if (isAuto && (state.userLockedMode || state.stageHovered)) {
        return;
      }
      var target = typeof detail === "string" ? detail : (detail && detail.mode);
      var normalized = normalizeMode(target);
      if (normalized) {
        if (!isAuto) state.userLockedMode = true;
        setMode(normalized, false);
      }
    });

    /* Click defocused peripheral devices to switch focus directly */
    phoneShell.addEventListener("click", function (e) {
      if (state.mode !== "meonow") {
        e.preventDefault();
        e.stopPropagation();
        state.userLockedMode = true;
        setMode("meonow", true);
      }
    });

    watchShell.addEventListener("click", function (e) {
      if (state.mode !== "meonum") {
        e.preventDefault();
        e.stopPropagation();
        state.userLockedMode = true;
        setMode("meonum", true);
      }
    });

    dockWrap.addEventListener("click", function (e) {
      if (state.mode !== "meonest") {
        e.preventDefault();
        e.stopPropagation();
        state.userLockedMode = true;
        setMode("meonest", true);
      }
    });

    mount.querySelectorAll("[data-dock-jump]").forEach(function (btn) {
      btn.addEventListener("click", function (e) {
        if (state.mode !== "meonest") return;
        e.stopPropagation();
        var target = btn.getAttribute("data-dock-jump");
        if (target) {
          state.userLockedMode = true;
          setMode(target, true);
        }
      });
    });

    /* ----------------------------------------------------------------------
       C. Cross-Device Approval Flow + Live GPU Shader State Transitions
       ---------------------------------------------------------------------- */
    function syncShaderStates() {
      if (state.approval === "approved") {
        if (orbShaderCtrl && typeof orbShaderCtrl.setState === "function") orbShaderCtrl.setState("working");
        if (taskShaderCtrl && typeof taskShaderCtrl.setState === "function") taskShaderCtrl.setState("working");
      } else if (state.approval === "denied") {
        if (orbShaderCtrl && typeof orbShaderCtrl.setState === "function") orbShaderCtrl.setState("waiting");
        if (taskShaderCtrl && typeof taskShaderCtrl.setState === "function") taskShaderCtrl.setState("waiting");
      } else {
        if (orbShaderCtrl && typeof orbShaderCtrl.setState === "function") orbShaderCtrl.setState("waiting");
        if (taskShaderCtrl && typeof taskShaderCtrl.setState === "function") taskShaderCtrl.setState("thinking");
      }
    }

    function renderCrossDeviceApproval() {
      var snap = WATCH_SNAPSHOTS[state.snapshotIndex];
      toast.setAttribute("data-approval", state.approval);
      aiPill.setAttribute("data-approval", state.approval);
      syncShaderStates();

      if (state.approval === "pending") {
        toastStateEl.textContent = "等你确认";
        toastSubEl.textContent = "请求在终端运行构建脚本";
        toastActionsEl.innerHTML = [
          '<div class="hs-toast-btn-group">',
          '  <button type="button" class="hs-toast-btn hs-toast-btn--allow" data-approve-action="allow">允许</button>',
          '  <button type="button" class="hs-toast-btn hs-toast-btn--soft" data-approve-action="session">本会话</button>',
          '  <button type="button" class="hs-toast-btn hs-toast-btn--soft" data-approve-action="deny">拒绝</button>',
          '</div>',
          '<span class="hs-toast-footnote">不切窗口直接批</span>'
        ].join("");

        aiPhaseEl.textContent = "思考中";
        aiPillSub.textContent = " · 检查跨端同步与单测…";
        termCodexBlock.classList.remove("is-approved", "is-denied");
        termCodexState.textContent = "● Codex · 等你在底栏确认";

        phoneAi.classList.remove("is-calm");
        phoneAiText.textContent = "Codex · 1 条等你确认";
        watchChordEl.textContent = "1 待确认 · " + snap.today + " 今日";
      } else if (state.approval === "approved") {
        toastStateEl.textContent = "已放行 · 执行中";
        toastSubEl.textContent = "已通知终端继续运行";
        toastActionsEl.innerHTML = [
          '<div class="hs-toast-btn-group">',
          '  <button type="button" class="hs-toast-btn hs-toast-btn--replay" data-approve-action="replay">重演</button>',
          '</div>',
          '<span class="hs-toast-footnote">终端已继续跑</span>'
        ].join("");

        aiPhaseEl.textContent = "执行中";
        aiPillSub.textContent = " · ./Scripts/build_and_run.sh";
        termCodexBlock.classList.add("is-approved");
        termCodexBlock.classList.remove("is-denied");
        termCodexState.textContent = "✓ Codex · 已放行，正在跑校验";

        phoneAi.classList.add("is-calm");
        phoneAiText.textContent = "Codex · 正在跑构建";
        watchChordEl.textContent = "执行中 · " + snap.today + " 今日";
      } else {
        toastStateEl.textContent = "已拒绝 · 未执行";
        toastSubEl.textContent = "已原地拦下，没有执行";
        toastActionsEl.innerHTML = [
          '<div class="hs-toast-btn-group">',
          '  <button type="button" class="hs-toast-btn hs-toast-btn--replay" data-approve-action="replay">重演</button>',
          '</div>',
          '<span class="hs-toast-footnote">随时可重演</span>'
        ].join("");

        aiPhaseEl.textContent = "已中止";
        aiPillSub.textContent = " · 点按可重演审批";
        termCodexBlock.classList.add("is-denied");
        termCodexBlock.classList.remove("is-approved");
        termCodexState.textContent = "× Codex · 已在底栏拒绝";

        phoneAi.classList.add("is-calm");
        phoneAiText.textContent = "Codex · 0 条待确认";
        watchChordEl.textContent = "空闲 · " + snap.today + " 今日";
      }
    }

    function setToastOpen(open) {
      state.toastOpen = Boolean(open);
      toast.classList.toggle("is-collapsed", !state.toastOpen);
      aiPill.setAttribute("aria-expanded", state.toastOpen ? "true" : "false");
    }

    toastActionsEl.addEventListener("click", function (e) {
      var btn = e.target.closest("[data-approve-action]");
      if (!btn || state.mode !== "meonest") return;
      notifyStageInteract();
      var action = btn.getAttribute("data-approve-action");
      if (action === "allow" || action === "session") {
        state.approval = "approved";
        renderCrossDeviceApproval();
      } else if (action === "deny") {
        state.approval = "denied";
        renderCrossDeviceApproval();
      } else if (action === "replay") {
        state.approval = "pending";
        setToastOpen(true);
        renderCrossDeviceApproval();
      }
    });

    toastCloseBtn.addEventListener("click", function () {
      if (state.mode !== "meonest") return;
      notifyStageInteract();
      setToastOpen(false);
    });

    aiPill.addEventListener("click", function (e) {
      if (state.mode !== "meonest") return;
      e.stopPropagation();
      notifyStageInteract();
      setToastOpen(!state.toastOpen);
    });

    /* ----------------------------------------------------------------------
       D. Zero-Jitter Cosine-Wave macOS Dock Magnification
       ---------------------------------------------------------------------- */
    var dockItems = Array.prototype.slice.call(dock.querySelectorAll('[data-dock-mag="1"]'));
    var restingCenters = [];
    var dockRaf = null;
    var lastPointerX = null;

    function measureDockCenters() {
      var dockRect = dock.getBoundingClientRect();
      restingCenters = dockItems.map(function (el) {
        var r = el.getBoundingClientRect();
        return {
          el: el,
          visible: r.width > 0,
          centerX: r.left - dockRect.left + r.width / 2,
          maxMag: parseFloat(el.getAttribute("data-mag-max")) || 1.3,
          maxLift: parseFloat(el.getAttribute("data-lift-max")) || -8
        };
      });
    }

    function resetDockMag() {
      if (dockRaf) {
        cancelAnimationFrame(dockRaf);
        dockRaf = null;
      }
      lastPointerX = null;
      dockItems.forEach(function (el) {
        el.style.setProperty("--mag", "1");
        el.style.setProperty("--lift", "0px");
        el.style.setProperty("--pad", "0px");
      });
    }

    function updateDockMag() {
      dockRaf = null;
      if (lastPointerX === null || prefersReducedMotion() || state.mode !== "meonest") return;
      var dockRect = dock.getBoundingClientRect();
      var localX = lastPointerX - dockRect.left;
      var radius = 128;

      for (var i = 0; i < restingCenters.length; i++) {
        var item = restingCenters[i];
        if (!item.visible) continue;
        var dist = Math.abs(localX - item.centerX);
        if (dist < radius) {
          var wave = Math.cos((dist / radius) * (Math.PI / 2));
          var smooth = wave * wave;
          var mag = 1 + (item.maxMag - 1) * smooth;
          var lift = item.maxLift * smooth;
          var pad = (mag - 1) * 13;
          item.el.style.setProperty("--mag", mag.toFixed(3));
          item.el.style.setProperty("--lift", lift.toFixed(2) + "px");
          item.el.style.setProperty("--pad", pad.toFixed(2) + "px");
        } else {
          item.el.style.setProperty("--mag", "1");
          item.el.style.setProperty("--lift", "0px");
          item.el.style.setProperty("--pad", "0px");
        }
      }
    }

    dock.addEventListener("pointerenter", function (e) {
      if (e.pointerType === "touch" || prefersReducedMotion() || state.mode !== "meonest") return;
      resetDockMag();
      measureDockCenters();
    });

    dock.addEventListener("pointermove", function (e) {
      if (e.pointerType === "touch" || prefersReducedMotion() || state.mode !== "meonest") return;
      if (!restingCenters.length) measureDockCenters();
      lastPointerX = e.clientX;
      if (!dockRaf) dockRaf = requestAnimationFrame(updateDockMag);
    });

    dock.addEventListener("pointerleave", resetDockMag);

    /* ----------------------------------------------------------------------
       E. Interactive Meonow Floating Mobile Actions
       ---------------------------------------------------------------------- */
    var quickBtns = Array.prototype.slice.call(mount.querySelectorAll(".hs-phone-qbtn"));

    function setQuickActive(actionName) {
      quickBtns.forEach(function (btn) {
        btn.classList.toggle("is-active", btn.getAttribute("data-phone-action") === actionName);
      });
    }

    mount.querySelectorAll("[data-phone-action]").forEach(function (btn) {
      btn.addEventListener("click", function (e) {
        if (state.mode !== "meonow") return;
        e.stopPropagation();
        notifyStageInteract();
        var action = btn.getAttribute("data-phone-action");

        if (action === "stream") {
          state.streaming = !state.streaming;
          streamBtn.classList.toggle("is-streaming", state.streaming);
          streamBtn.setAttribute("aria-pressed", state.streaming ? "true" : "false");
          if (state.streaming) {
            root.setAttribute("data-mac-locked", "false");
            streamLabel.textContent = "退出全屏 · 1080p";
            phoneConnText.textContent = "1080p · 60fps";
            phoneReceipt.textContent = "已进 1080p 全屏桌面，弱网也保字清晰";
          } else {
            streamLabel.textContent = "进入全屏";
            phoneConnText.textContent = "局域网 · 2ms";
            phoneReceipt.textContent = "已退回轻面板，视频流已停";
          }
          return;
        }

        if (action === "wake") {
          if (state.wakeTimer) clearTimeout(state.wakeTimer);
          phoneConnText.textContent = "唤醒中";
          phoneReceipt.textContent = "正在发唤醒包叫醒桌上的 Mac…";
          state.wakeTimer = setTimeout(function () {
            root.setAttribute("data-mac-locked", "false");
            phoneConnText.textContent = state.streaming ? "1080p · 60fps" : "局域网 · 2ms";
            phoneReceipt.textContent = "Mac 已醒，桌面状态刚同步过来";
            setQuickActive("landscape");
          }, prefersReducedMotion() ? 180 : 950);
          return;
        }

        if (action === "landscape") {
          root.setAttribute("data-mac-locked", "false");
          setQuickActive("landscape");
          phoneReceipt.textContent = "已把 Mac 虚拟屏切成横屏，没开视频流";
        } else if (action === "portrait") {
          root.setAttribute("data-mac-locked", "false");
          setQuickActive("portrait");
          phoneReceipt.textContent = "已把 Mac 虚拟屏切成竖屏，没开视频流";
        } else if (action === "lock") {
          if (state.streaming) {
            state.streaming = false;
            streamBtn.classList.remove("is-streaming");
            streamBtn.setAttribute("aria-pressed", "false");
            streamLabel.textContent = "进入全屏";
            phoneConnText.textContent = "局域网 · 2ms";
          }
          root.setAttribute("data-mac-locked", "true");
          setQuickActive("lock");
          phoneReceipt.textContent = "已锁上 Mac 屏幕，点「唤醒」或「横屏」恢复";
        }
      });
    });

    /* ----------------------------------------------------------------------
       F. Interactive Meonum Watch On-Demand Pull + Warm Orange Signal Photon
       ---------------------------------------------------------------------- */
    function renderWatchSnapshot() {
      var snap = WATCH_SNAPSHOTS[state.snapshotIndex];
      var circ5h = 559.20;
      var circWk = 502.65;

      watchPctEl.textContent = snap.pct + "%";
      watchSubEl.textContent = "5h " + snap.fiveH + "% · 周限 " + snap.week + "%";
      watchSrcEl.textContent = "MacBook Pro · " + snap.label;
      watchArc5h.setAttribute("stroke-dashoffset", (circ5h * (1 - snap.fiveH / 100)).toFixed(2));
      watchArcWk.setAttribute("stroke-dashoffset", (circWk * (1 - snap.week / 100)).toFixed(2));

      phoneAiPct.textContent = "AGY " + snap.pct + "%";
      renderCrossDeviceApproval();
    }

    function animateWatchPhoton(durationMs) {
      if (!watchPhoton || !watchBeamPath || prefersReducedMotion()) return;
      if (state.pullRaf) cancelAnimationFrame(state.pullRaf);

      var totalLen = 0;
      try { totalLen = watchBeamPath.getTotalLength(); } catch (err) { return; }
      var startTs = performance.now();

      function tick(now) {
        var t = clamp((now - startTs) / durationMs, 0, 1);
        var eased = 1 - Math.pow(1 - t, 3);
        var pt = watchBeamPath.getPointAtLength(totalLen * eased);
        watchPhoton.setAttribute("cx", pt.x.toFixed(1));
        watchPhoton.setAttribute("cy", pt.y.toFixed(1));
        if (t < 1 && state.pulling) {
          state.pullRaf = requestAnimationFrame(tick);
        } else {
          state.pullRaf = null;
        }
      }

      state.pullRaf = requestAnimationFrame(tick);
    }

    function triggerWatchPull() {
      if (state.pulling) return;
      state.pulling = true;
      state.pullTimers.forEach(clearTimeout);
      state.pullTimers = [];

      root.setAttribute("data-watch-pulling", "true");
      watchPullBtn.disabled = true;
      watchSrcEl.textContent = "正在连 Mac…";
      watchStatusEl.textContent = "临时连上 Mac 读取余量…";

      var reduced = prefersReducedMotion();
      animateWatchPhoton(reduced ? 100 : 720);

      state.pullTimers.push(
        setTimeout(function () {
          state.snapshotIndex = (state.snapshotIndex + 1) % WATCH_SNAPSHOTS.length;
          renderWatchSnapshot();
          watchStatusEl.textContent = "已更新 · 马上断开";
        }, reduced ? 120 : 740)
      );

      state.pullTimers.push(
        setTimeout(function () {
          state.pulling = false;
          root.setAttribute("data-watch-pulling", "false");
          watchPullBtn.disabled = false;
          watchStatusEl.textContent = "抬腕查一眼，看完就断开";
        }, reduced ? 240 : 1480)
      );
    }

    watchPullBtn.addEventListener("click", function (e) {
      if (state.mode !== "meonum") return;
      e.stopPropagation();
      notifyStageInteract();
      triggerWatchPull();
    });

    /* ----------------------------------------------------------------------
       G. Initial Layout & Resize Sync
       ---------------------------------------------------------------------- */
    applyModeOpticalDepth();
    renderWatchSnapshot();

    requestAnimationFrame(positionModePill);
    window.addEventListener("resize", function () {
      positionModePill();
      restingCenters = [];
    });

    if (document.fonts && document.fonts.ready) {
      document.fonts.ready.then(positionModePill);
    }
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", initHeroStage);
  } else {
    initHeroStage();
  }
})();
