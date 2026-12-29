/* ==========================================================================
   Meon Family v2 — Hero Optical Depth Bridge Stage (hero-stage.js)
   Mounts into #hero-stage-mount. Zero external dependencies.
   Listens for `meon:hero-focus` (`{ detail: { mode: 'meonest'|'meonow'|'meonum' } }`).
   ========================================================================== */

(function () {
  "use strict";

  var VALID_MODES = ["meonest", "meonow", "meonum"];
  var DEFAULT_BLUR = 9;
  var MIN_BLUR = 0;
  var MAX_BLUR = 18;

  var WATCH_SNAPSHOTS = [
    { pct: 81, fiveH: 81, week: 51, today: "652K", label: "刚刚" },
    { pct: 80, fiveH: 80, week: 51, today: "658K", label: "刚刚刷新" },
    { pct: 81, fiveH: 81, week: 52, today: "664K", label: "刚刚刷新" }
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

  function buildStageMarkup() {
    return [
      '<div class="hs-root" data-mode="meonest" data-dragging="false" data-mac-locked="false" data-watch-pulling="false">',

      '  <div class="hs-controls">',
      '    <div class="hs-mode-bar" role="tablist" aria-label="三端焦点切换">',
      '      <span class="hs-mode-pill" aria-hidden="true"></span>',
      '      <button type="button" class="hs-mode-btn" role="tab" data-mode="meonest" aria-selected="true">',
      '        <span class="hs-mode-dot hs-mode-dot--blue" aria-hidden="true"></span>',
      '        <span>桌前 · Meonest</span>',
      '      </button>',
      '      <button type="button" class="hs-mode-btn" role="tab" data-mode="meonow" aria-selected="false">',
      '        <span class="hs-mode-dot hs-mode-dot--orange" aria-hidden="true"></span>',
      '        <span>离席 · Meonow</span>',
      '      </button>',
      '      <button type="button" class="hs-mode-btn" role="tab" data-mode="meonum" aria-selected="false">',
      '        <span class="hs-mode-dot hs-mode-dot--ink" aria-hidden="true"></span>',
      '        <span>抬腕 · Meonum</span>',
      '      </button>',
      '    </div>',

      '    <div class="hs-blur-ctrl">',
      '      <button type="button" class="hs-blur-label" data-blur-toggle title="点按在清晰桌面与光学虚化之间切换">',
      '        <span>光学虚化</span>',
      '        <span class="hs-blur-val" data-blur-val>9px</span>',
      '      </button>',
      '      <div class="hs-dot-slider" role="slider" tabindex="0" aria-label="背景光学虚化强度" aria-valuemin="0" aria-valuemax="18" aria-valuenow="9" aria-valuetext="9 像素">',
      '        <div class="hs-dot-rail">',
      '          <div class="hs-dot-fill" data-slider-fill></div>',
      '          <div class="hs-dot-knob" data-slider-knob></div>',
      '        </div>',
      '      </div>',
      '    </div>',
      '  </div>',

      '  <div class="hs-stage-shell">',
      '    <div class="hs-stage" data-hs-stage>',

      /* --- Masked Sky-Cloud-Apricot Light Field + Daylight macOS Desktop --- */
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
      '                <span class="hs-mb-status"><span class="hs-mb-status-dot"></span>宿主就绪</span>',
      '                <svg width="13" height="10" viewBox="0 0 16 12" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round">',
      '                  <path d="M1.5 4.2a9.2 9.2 0 0 1 13 0M4.2 7a5.4 5.4 0 0 1 7.6 0M7 9.8a1.4 1.4 0 0 1 2 0"/>',
      '                </svg>',
      '                <span class="hs-mb-time">周二 09:41</span>',
      '              </div>',
      '            </div>',

      /* Left-Rear: Minimal Light Figma Window */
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
      '                  <div class="hs-figma-layer">Bridge_Tokens</div>',
      '                  <div class="hs-figma-layer">Icon_Stickers</div>',
      '                  <div class="hs-figma-layer">Watch_Chord</div>',
      '                </div>',
      '                <div class="hs-figma-canvas">',
      '                  <div class="hs-artboard">',
      '                    <span class="hs-artboard-tag">Meon Family · Daylight Tokens</span>',
      '                    <span class="hs-anchor hs-anchor--tl"></span>',
      '                    <span class="hs-anchor hs-anchor--tr"></span>',
      '                    <span class="hs-anchor hs-anchor--bl"></span>',
      '                    <span class="hs-anchor hs-anchor--br"></span>',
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
      '                    <span class="hs-artboard-dim">320 × 148</span>',
      '                  </div>',
      '                  <span class="hs-figma-cursor">Design</span>',
      '                </div>',
      '              </div>',
      '            </div>',

      /* Right-Rear: Clean Daylight Terminal / Agent Build Log Window */
      '            <div class="hs-win hs-win-term">',
      '              <div class="hs-win-chrome">',
      '                <span class="hs-lights"><i></i><i></i><i></i></span>',
      '                <span class="hs-win-title">meonest — zsh · Agent 活动</span>',
      '                <span class="hs-win-pill">2 活跃</span>',
      '              </div>',
      '              <div class="hs-term-body">',
      '                <div class="hs-term-line"><span class="hs-term-prompt">~</span><span>swift build -c release --target MeonBar</span></div>',
      '                <div class="hs-term-line"><span class="hs-term-ok">✓</span><span>Build complete (1.84s) · arm64</span></div>',
      '                <div class="hs-term-line"><span class="hs-term-ok">✓</span><span>cargo test -p rc-core <span class="hs-term-dim">— 42 passed</span></span></div>',
      '                <div class="hs-term-line"><span class="hs-term-ok">✓</span><span>watch-ai-quota.json <span class="hs-term-dim">— 0600 原子导出</span></span></div>',
      '                <div class="hs-term-block" data-term-codex>',
      '                  <span class="hs-term-badge" data-term-codex-state>● Codex · 等待底栏审批</span>',
      '                  <span class="hs-term-dim">$ ./Scripts/build_and_run.sh --verify</span>',
      '                </div>',
      '              </div>',
      '            </div>',

      '            <div class="hs-desktop-lock-veil">',
      '              <span class="hs-desktop-lock-badge">Mac 已锁屏 · 零视频流指令生效</span>',
      '            </div>',

      '          </div>',
      '        </div>',
      '        <div class="hs-grain"></div>',
      '      </div>',

      /* --- Luminous Bridge Curves SVG --- */
      '      <svg class="hs-bridge-svg" viewBox="0 0 1200 680" preserveAspectRatio="none" aria-hidden="true">',
      '        <path class="hs-bridge-path hs-bridge-path--desk-phone" d="M 730 572 C 878 556, 948 446, 992 326" />',
      '        <path class="hs-bridge-path hs-bridge-path--desk-watch" d="M 755 578 C 915 572, 1020 526, 1074 442" />',
      '        <path class="hs-bridge-path hs-bridge-path--active-phone" d="M 600 578 L 600 478" />',
      '        <path id="hs-watch-beam-path" class="hs-bridge-path hs-bridge-path--active-watch" d="M 600 578 C 588 518, 612 484, 600 420" />',
      '        <circle class="hs-bridge-photon" r="5" cx="600" cy="578" data-watch-photon />',
      '      </svg>',

      /* --- Foreground Layer A: Meonest Dock + Interactive Approval Banner --- */
      '      <div class="hs-dock-layer" data-dock-layer>',
      '        <div class="hs-dock-stage-anchor">',

      '          <div class="hs-toast-wrap">',
      '            <div class="hs-toast" data-toast data-approval="pending" role="region" aria-label="Codex 内联命令审批">',
      '              <div class="hs-toast-top">',
      '                <div class="hs-toast-head">',
      '                  <div class="hs-orb" aria-hidden="true"></div>',
      '                  <div class="hs-toast-meta">',
      '                    <div class="hs-toast-kicker">',
      '                      <span class="hs-toast-tool">Codex</span>',
      '                      <span class="hs-toast-state" data-toast-state>等待你的确认</span>',
      '                    </div>',
      '                    <div class="hs-toast-title">Meonest · 验证构建</div>',
      '                    <div class="hs-toast-sub" data-toast-sub>Bash 请求执行构建校验</div>',
      '                  </div>',
      '                </div>',
      '                <button type="button" class="hs-toast-close" data-toast-close aria-label="收起审批横幅">×</button>',
      '              </div>',
      '              <div class="hs-toast-cmd">./Scripts/build_and_run.sh --verify</div>',
      '              <div class="hs-toast-progress" aria-hidden="true"><div class="hs-toast-progress-bar"></div></div>',
      '              <div class="hs-toast-actions" data-toast-actions>',
      '                <div class="hs-toast-btn-group">',
      '                  <button type="button" class="hs-toast-btn hs-toast-btn--allow" data-approve-action="allow">允许</button>',
      '                  <button type="button" class="hs-toast-btn hs-toast-btn--soft" data-approve-action="session">本会话</button>',
      '                  <button type="button" class="hs-toast-btn hs-toast-btn--soft" data-approve-action="deny">拒绝</button>',
      '                </div>',
      '                <span class="hs-toast-footnote">本地 Hook 挂起</span>',
      '              </div>',
      '            </div>',
      '          </div>',

      '          <div class="hs-dock-wrap" data-dock-wrap>',
      '            <div class="hs-dock" data-dock role="toolbar" aria-label="Meonest macOS 液态玻璃底栏">',

      /* Segment 1: Active AI Task Strip + Dual-Ring AI Quota Tile */
      '              <div class="hs-dock-item" data-dock-mag="1" data-mag-max="1.05" data-lift-max="-3">',
      '                <button type="button" class="hs-dock-ai-pill" data-ai-pill data-approval="pending" aria-expanded="true" title="点击展开或收起内联审批浮层">',
      '                  <span class="hs-dock-orb" aria-hidden="true"></span>',
      '                  <span class="hs-dock-ai-text">',
      '                    <span class="hs-dock-ai-row">',
      '                      <span class="hs-dock-ai-name">Meonest · 验证构建</span>',
      '                      <span class="hs-dock-ai-count">1/2</span>',
      '                    </span>',
      '                    <span class="hs-dock-ai-sub" data-ai-pill-sub>等待确认 · 点按收起或展开</span>',
      '                  </span>',
      '                </button>',
      '              </div>',

      '              <div class="hs-dock-item" data-dock-mag="1" data-tip="AI 额度 · AGY 81% (周限 51%)">',
      '                <button type="button" class="hs-squircle hs-tile-quota" data-dock-jump="meonum" aria-label="AI 额度 81%">',
      '                  <svg class="hs-quota-ring-svg" viewBox="0 0 42 42" aria-hidden="true">',
      '                    <circle cx="21" cy="21" r="17.5" fill="none" stroke="rgba(255,255,255,0.12)" stroke-width="2.4" />',
      '                    <circle cx="21" cy="21" r="17.5" fill="none" stroke="#2575fc" stroke-width="2.4" stroke-linecap="round" stroke-dasharray="110" stroke-dashoffset="21" />',
      '                    <circle cx="21" cy="21" r="13.5" fill="none" stroke="rgba(255,255,255,0.08)" stroke-width="2" />',
      '                    <circle cx="21" cy="21" r="13.5" fill="none" stroke="#f57e20" stroke-width="2" stroke-linecap="round" stroke-dasharray="84.8" stroke-dashoffset="41.5" />',
      '                  </svg>',
      '                  <span class="hs-quota-num"><strong data-dock-quota-pct>81%</strong><span>5h</span></span>',
      '                </button>',
      '              </div>',

      '              <span class="hs-dock-sep" aria-hidden="true"></span>',

      /* Segment 2: macOS Core Apps (Finder, Safari, Figma, Terminal) */
      '              <div class="hs-dock-item" data-dock-mag="1" data-tip="访达">',
      '                <button type="button" class="hs-squircle hs-app-finder" aria-label="访达">',
      '                  <svg width="26" height="26" viewBox="0 0 28 28" fill="none" aria-hidden="true">',
      '                    <path d="M14 3h9a2 2 0 0 1 2 2v18a2 2 0 0 1-2 2h-9V3z" fill="rgba(255,255,255,0.28)"/>',
      '                    <circle cx="9.5" cy="11.5" r="1.4" fill="#ffffff"/>',
      '                    <circle cx="18.5" cy="11.5" r="1.4" fill="#ffffff"/>',
      '                    <path d="M14.6 7.5c-1.2 2.4-1.8 5.2-1.7 7.8h2.6" stroke="#ffffff" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/>',
      '                    <path d="M8.5 18.2c1.6 1.7 3.5 2.4 5.5 2.4s3.9-.7 5.5-2.4" stroke="#ffffff" stroke-width="1.7" stroke-linecap="round"/>',
      '                  </svg>',
      '                </button>',
      '                <span class="hs-app-dot" aria-hidden="true"></span>',
      '              </div>',

      '              <div class="hs-dock-item hs-dock-item--hide-mobile" data-dock-mag="1" data-tip="Safari 浏览器">',
      '                <button type="button" class="hs-squircle hs-app-safari" aria-label="Safari 浏览器">',
      '                  <svg width="28" height="28" viewBox="0 0 28 28" fill="none" aria-hidden="true">',
      '                    <circle cx="14" cy="14" r="11" fill="url(#hsSafariGrad)"/>',
      '                    <defs><linearGradient id="hsSafariGrad" x1="14" y1="3" x2="14" y2="25" gradientUnits="userSpaceOnUse"><stop stop-color="#58bcff"/><stop offset="1" stop-color="#1c68f2"/></linearGradient></defs>',
      '                    <polygon points="14,14 19.6,8.4 16,16" fill="#ff5449"/>',
      '                    <polygon points="14,14 8.4,19.6 12,12" fill="#ffffff"/>',
      '                    <circle cx="14" cy="14" r="1.3" fill="#e6edf8"/>',
      '                  </svg>',
      '                </button>',
      '                <span class="hs-app-dot" aria-hidden="true"></span>',
      '              </div>',

      '              <div class="hs-dock-item hs-dock-item--hide-sm-mobile" data-dock-mag="1" data-tip="Figma · Design_System_v3">',
      '                <button type="button" class="hs-squircle hs-app-figma" aria-label="Figma">',
      '                  <svg width="22" height="26" viewBox="0 0 24 32" fill="none" aria-hidden="true">',
      '                    <path d="M8 2h4v9H8a4.5 4.5 0 0 1 0-9z" fill="#f24e1e"/>',
      '                    <path d="M12 2h4a4.5 4.5 0 0 1 0 9h-4V2z" fill="#ff7262"/>',
      '                    <path d="M8 11h4v9H8a4.5 4.5 0 0 1 0-9z" fill="#a259ff"/>',
      '                    <circle cx="16.5" cy="15.5" r="4.5" fill="#1abcfe"/>',
      '                    <path d="M8 20h4v4.5a4.5 4.5 0 1 1-4-4.5z" fill="#0acf83"/>',
      '                  </svg>',
      '                </button>',
      '                <span class="hs-app-dot" aria-hidden="true"></span>',
      '              </div>',

      '              <div class="hs-dock-item hs-dock-item--hide-tablet hs-dock-item--hide-mobile" data-dock-mag="1" data-tip="终端 · Agent 会话">',
      '                <button type="button" class="hs-squircle hs-app-term" aria-label="终端">',
      '                  <svg width="24" height="24" viewBox="0 0 24 24" fill="none" aria-hidden="true">',
      '                    <path d="M6.5 8.5L10.5 12l-4 3.5" stroke="#ffffff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>',
      '                    <path d="M12.5 15.5h5" stroke="#68b0ff" stroke-width="2" stroke-linecap="round"/>',
      '                  </svg>',
      '                </button>',
      '                <span class="hs-app-dot" aria-hidden="true"></span>',
      '              </div>',

      '              <span class="hs-dock-sep" aria-hidden="true"></span>',

      /* Segment 3: Action Mail (badge 2) + Dot-Matrix Monitor + Remote Host */
      '              <div class="hs-dock-item" data-dock-mag="1" data-tip="行动邮件 · 2 项待决策">',
      '                <button type="button" class="hs-squircle hs-tile-mail" aria-label="行动邮件 2 条待处理">',
      '                  <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">',
      '                    <rect x="3" y="5" width="18" height="14" rx="3"/>',
      '                    <path d="M4.5 7l7.5 6 7.5-6"/>',
      '                  </svg>',
      '                  <span class="hs-badge-count">2</span>',
      '                </button>',
      '              </div>',

      '              <div class="hs-dock-item hs-dock-item--hide-mobile" data-dock-mag="1" data-tip="点阵硬件监控 · 46°C · CPU 27%">',
      '                <button type="button" class="hs-squircle hs-tile-sys" aria-label="硬件监控 46 度 CPU 27%">',
      '                  <strong>46°</strong>',
      '                  <span>27%</span>',
      '                </button>',
      '              </div>',

      '              <div class="hs-dock-item" data-dock-mag="1" data-tip="远控宿主 · 点按切往离席视角">',
      '                <button type="button" class="hs-squircle hs-tile-remote" data-dock-jump="meonow" aria-label="远控宿主在线，点击切换至 Meonow 离席视角">',
      '                  <svg width="24" height="24" viewBox="0 0 24 24" fill="none" aria-hidden="true">',
      '                    <rect x="3" y="5" width="13" height="9.5" rx="2.4" fill="#2575fc"/>',
      '                    <rect x="13" y="10.5" width="8" height="8.5" rx="2" fill="#f57e20" stroke="#ffffff" stroke-width="1.4"/>',
      '                  </svg>',
      '                  <span class="hs-live-pin" aria-hidden="true"></span>',
      '                </button>',
      '              </div>',

      '            </div>',
      '          </div>',

      '        </div>',
      '      </div>',

      /* --- Foreground Layer B: Interactive Meonow Floating Mobile Stage --- */
      '      <div class="hs-phone-layer" data-phone-layer>',
      '        <div class="hs-phone-shell" data-phone-shell>',
      '          <div class="hs-phone" role="region" aria-label="Meonow 随身免开流工作台演示">',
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
      '                  <span>免开流快控</span>',
      '                  <span class="hs-phone-tag">零视频流</span>',
      '                </div>',
      '                <div class="hs-phone-quick-grid">',
      '                  <button type="button" class="hs-phone-qbtn is-active" data-phone-action="landscape">横屏</button>',
      '                  <button type="button" class="hs-phone-qbtn" data-phone-action="portrait">竖屏</button>',
      '                  <button type="button" class="hs-phone-qbtn" data-phone-action="lock">锁屏</button>',
      '                </div>',
      '                <div class="hs-phone-receipt" data-phone-receipt aria-live="polite">当前免开流待命 · 点按即发 Mac 动作指令</div>',
      '              </div>',

      '              <div class="hs-phone-ai" data-phone-ai>',
      '                <span class="hs-phone-ai-l">',
      '                  <span class="hs-phone-ai-dot" aria-hidden="true"></span>',
      '                  <span data-phone-ai-text>Codex · 1 条待确认</span>',
      '                </span>',
      '                <span class="hs-phone-ai-r" data-phone-ai-pct>AGY 81%</span>',
      '              </div>',

      '            </div>',
      '          </div>',
      '          <div class="hs-bridge-pill" aria-hidden="true">',
      '            <span>端到端加密直连身后 Mac 宿主</span>',
      '          </div>',
      '        </div>',
      '      </div>',

      /* --- Foreground Layer C: Sculptural Minimal Meonum Circular OLED Watch --- */
      '      <div class="hs-watch-layer" data-watch-layer>',
      '        <div class="hs-watch-shell" data-watch-shell>',
      '          <div class="hs-watch" role="region" aria-label="Meonum 腕上余量实时读数演示">',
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
      '            <span class="hs-watch-pull-status" data-watch-status aria-live="polite">待机静默 · 0 后台耗电</span>',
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

    var blurToggle = mount.querySelector("[data-blur-toggle]");
    var blurValEl = mount.querySelector("[data-blur-val]");
    var slider = mount.querySelector(".hs-dot-slider");
    var sliderFill = mount.querySelector("[data-slider-fill]");
    var sliderKnob = mount.querySelector("[data-slider-knob]");

    var toast = mount.querySelector("[data-toast]");
    var toastStateEl = mount.querySelector("[data-toast-state]");
    var toastSubEl = mount.querySelector("[data-toast-sub]");
    var toastActionsEl = mount.querySelector("[data-toast-actions]");
    var toastCloseBtn = mount.querySelector("[data-toast-close]");

    var aiPill = mount.querySelector("[data-ai-pill]");
    var aiPillSub = mount.querySelector("[data-ai-pill-sub]");
    var dockQuotaPct = mount.querySelector("[data-dock-quota-pct]");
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
      blur: DEFAULT_BLUR,
      lastNonZeroBlur: DEFAULT_BLUR,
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
       A. Optical Blur Calculation & Monocle Minimal Dot Slider
       ---------------------------------------------------------------------- */
    function applyBlurCSS() {
      var userBlur = state.blur;
      var effectiveBgBlur = userBlur;
      if (state.mode === "meonow") {
        effectiveBgBlur = Math.max(10, userBlur + 5);
      } else if (state.mode === "meonum") {
        effectiveBgBlur = Math.max(12, userBlur + 6);
      }

      mount.style.setProperty("--hs-user-blur", userBlur.toFixed(1) + "px");
      mount.style.setProperty("--hs-bg-blur", effectiveBgBlur.toFixed(1) + "px");

      var pct = ((userBlur - MIN_BLUR) / (MAX_BLUR - MIN_BLUR)) * 100;
      sliderFill.style.width = pct + "%";
      sliderKnob.style.left = pct + "%";

      var rounded = Math.round(userBlur);
      blurValEl.textContent = rounded + "px";
      slider.setAttribute("aria-valuenow", String(rounded));
      slider.setAttribute("aria-valuetext", rounded + " 像素");
    }

    function setBlur(nextBlur) {
      var clamped = clamp(nextBlur, MIN_BLUR, MAX_BLUR);
      state.blur = clamped;
      if (clamped >= 2) state.lastNonZeroBlur = clamped;
      applyBlurCSS();
    }

    function blurFromClientX(clientX) {
      var rail = slider.querySelector(".hs-dot-rail") || slider;
      var rect = rail.getBoundingClientRect();
      if (!rect.width) return state.blur;
      var ratio = clamp((clientX - rect.left) / rect.width, 0, 1);
      return MIN_BLUR + ratio * (MAX_BLUR - MIN_BLUR);
    }

    var draggingSlider = false;

    slider.addEventListener("pointerdown", function (e) {
      if (e.button !== undefined && e.button !== 0) return;
      draggingSlider = true;
      root.setAttribute("data-dragging", "true");
      notifyStageInteract();
      if (slider.setPointerCapture) {
        try { slider.setPointerCapture(e.pointerId); } catch (err) {}
      }
      setBlur(blurFromClientX(e.clientX));
    });

    slider.addEventListener("pointermove", function (e) {
      if (!draggingSlider) return;
      setBlur(blurFromClientX(e.clientX));
    });

    function endSliderDrag(e) {
      if (!draggingSlider) return;
      draggingSlider = false;
      root.setAttribute("data-dragging", "false");
      if (e && slider.releasePointerCapture) {
        try { slider.releasePointerCapture(e.pointerId); } catch (err) {}
      }
    }

    slider.addEventListener("pointerup", endSliderDrag);
    slider.addEventListener("pointercancel", endSliderDrag);

    slider.addEventListener("keydown", function (e) {
      var step = e.shiftKey ? 3 : 1;
      if (e.key === "ArrowLeft" || e.key === "ArrowDown") {
        e.preventDefault();
        setBlur(state.blur - step);
      } else if (e.key === "ArrowRight" || e.key === "ArrowUp") {
        e.preventDefault();
        setBlur(state.blur + step);
      } else if (e.key === "Home") {
        e.preventDefault();
        setBlur(MIN_BLUR);
      } else if (e.key === "End") {
        e.preventDefault();
        setBlur(MAX_BLUR);
      }
    });

    blurToggle.addEventListener("click", function () {
      if (state.blur > 0.5) {
        setBlur(0);
      } else {
        setBlur(state.lastNonZeroBlur || DEFAULT_BLUR);
      }
    });

    /* ----------------------------------------------------------------------
       B. 3-Mode Focus Switcher & Sliding Capsule Pill
       ---------------------------------------------------------------------- */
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
      applyBlurCSS();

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

    /* Sync with Hero 3 official sticker icons & auto-rotator via window `meon:hero-focus` */
    window.addEventListener("meon:hero-focus", function (e) {
      var detail = e && e.detail;
      if (detail && detail.source === "hero-stage") return;
      var isAuto = Boolean(detail && (detail.auto === true || detail.source === "auto" || detail.source === "hero-auto" || detail.source === "hero-autorotate"));
      if (isAuto && (state.userLockedMode || state.stageHovered || draggingSlider)) {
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
        setMode("meonow", true);
      }
    });

    watchShell.addEventListener("click", function (e) {
      if (state.mode !== "meonum") {
        e.preventDefault();
        e.stopPropagation();
        setMode("meonum", true);
      }
    });

    dockWrap.addEventListener("click", function (e) {
      if (state.mode !== "meonest") {
        e.preventDefault();
        e.stopPropagation();
        setMode("meonest", true);
      }
    });

    /* Clicking dock Remote Host or Quota tile can optionally jump focus */
    mount.querySelectorAll("[data-dock-jump]").forEach(function (btn) {
      btn.addEventListener("click", function (e) {
        if (state.mode !== "meonest") return;
        e.stopPropagation();
        var target = btn.getAttribute("data-dock-jump");
        if (target) setMode(target, true);
      });
    });

    /* ----------------------------------------------------------------------
       C. Cross-Device Approval Banner <-> Dock <-> Terminal <-> Phone <-> Watch
       ---------------------------------------------------------------------- */
    function renderCrossDeviceApproval() {
      var snap = WATCH_SNAPSHOTS[state.snapshotIndex];
      toast.setAttribute("data-approval", state.approval);
      aiPill.setAttribute("data-approval", state.approval);

      if (state.approval === "pending") {
        toastStateEl.textContent = "等待你的确认";
        toastSubEl.textContent = "Bash 请求执行构建校验";
        toastActionsEl.innerHTML = [
          '<div class="hs-toast-btn-group">',
          '  <button type="button" class="hs-toast-btn hs-toast-btn--allow" data-approve-action="allow">允许</button>',
          '  <button type="button" class="hs-toast-btn hs-toast-btn--soft" data-approve-action="session">本会话</button>',
          '  <button type="button" class="hs-toast-btn hs-toast-btn--soft" data-approve-action="deny">拒绝</button>',
          '</div>',
          '<span class="hs-toast-footnote">本地 Hook 挂起</span>'
        ].join("");

        aiPillSub.textContent = state.toastOpen ? "等待确认 · 点按收起审批" : "等待确认 · 点按展开审批";
        termCodexBlock.classList.remove("is-approved", "is-denied");
        termCodexState.textContent = "● Codex · 等待底栏审批";

        phoneAi.classList.remove("is-calm");
        phoneAiText.textContent = "Codex · 1 条待确认";
        watchChordEl.textContent = "1 待确认 · " + snap.today + " 今日";
      } else if (state.approval === "approved") {
        toastStateEl.textContent = "已放行 · 执行中";
        toastSubEl.textContent = "已回写本地终端并继续校验";
        toastActionsEl.innerHTML = [
          '<div class="hs-toast-btn-group">',
          '  <button type="button" class="hs-toast-btn hs-toast-btn--replay" data-approve-action="replay">重演</button>',
          '</div>',
          '<span class="hs-toast-footnote">无需切回终端</span>'
        ].join("");

        aiPillSub.textContent = "执行中 · build_and_run.sh";
        termCodexBlock.classList.add("is-approved");
        termCodexBlock.classList.remove("is-denied");
        termCodexState.textContent = "✓ Codex · 已放行并运行校验";

        phoneAi.classList.add("is-calm");
        phoneAiText.textContent = "Codex · 构建校验中";
        watchChordEl.textContent = "运行中 · " + snap.today + " 今日";
      } else {
        toastStateEl.textContent = "已拦截 · 原地中止";
        toastSubEl.textContent = "命令未执行，终端已收到拒绝回执";
        toastActionsEl.innerHTML = [
          '<div class="hs-toast-btn-group">',
          '  <button type="button" class="hs-toast-btn hs-toast-btn--replay" data-approve-action="replay">重演</button>',
          '</div>',
          '<span class="hs-toast-footnote">已安全拦截</span>'
        ].join("");

        aiPillSub.textContent = "已拦截 · 点击重演审批";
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
      if (state.approval === "pending") {
        aiPillSub.textContent = state.toastOpen ? "等待确认 · 点按收起审批" : "等待确认 · 点按展开审批";
      }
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
      setToastOpen(false);
    });

    aiPill.addEventListener("click", function (e) {
      if (state.mode !== "meonest") return;
      e.stopPropagation();
      setToastOpen(!state.toastOpen);
    });

    /* ----------------------------------------------------------------------
       D. Cosine-Wave macOS Dock Magnification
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
      if (lastPointerX === null || prefersReducedMotion() || state.mode !== "meonest") {
        return;
      }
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
          var pad = (mag - 1) * 14;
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
      if (!dockRaf) {
        dockRaf = requestAnimationFrame(updateDockMag);
      }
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
            phoneReceipt.textContent = "已切入原生 1080p 桌面流 · 弱网优先保字清晰";
          } else {
            streamLabel.textContent = "进入全屏";
            phoneConnText.textContent = "局域网 · 2ms";
            phoneReceipt.textContent = "已退回零开流工作台 · 视频编解码已关闭";
          }
          return;
        }

        if (action === "wake") {
          if (state.wakeTimer) clearTimeout(state.wakeTimer);
          phoneConnText.textContent = "WOL 唤醒中";
          phoneReceipt.textContent = "已并发局域网魔术包与自建中转唤醒信号";
          state.wakeTimer = setTimeout(function () {
            root.setAttribute("data-mac-locked", "false");
            phoneConnText.textContent = state.streaming ? "1080p · 60fps" : "局域网 · 2ms";
            phoneReceipt.textContent = "Mac 已响应上线 · 脱敏 AI 态势已同步";
            setQuickActive("landscape");
          }, prefersReducedMotion() ? 180 : 950);
          return;
        }

        if (action === "landscape") {
          root.setAttribute("data-mac-locked", "false");
          setQuickActive("landscape");
          phoneReceipt.textContent = "已切 Mac 虚拟屏为横屏 · 0 视频流开销";
        } else if (action === "portrait") {
          root.setAttribute("data-mac-locked", "false");
          setQuickActive("portrait");
          phoneReceipt.textContent = "已切 Mac 虚拟屏为竖屏 · 0 视频流开销";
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
          phoneReceipt.textContent = "已立即锁屏 Mac · 点按「唤醒」或「横屏」恢复";
        }
      });
    });

    /* ----------------------------------------------------------------------
       F. Interactive Meonum Watch On-Demand Direct Pull + Orange Signal Pulse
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

      dockQuotaPct.textContent = snap.pct + "%";
      phoneAiPct.textContent = "AGY " + snap.pct + "%";
      renderCrossDeviceApproval();
    }

    function animateWatchPhoton(durationMs) {
      if (!watchPhoton || !watchBeamPath || prefersReducedMotion()) return;
      if (state.pullRaf) cancelAnimationFrame(state.pullRaf);

      var totalLen = 0;
      try {
        totalLen = watchBeamPath.getTotalLength();
      } catch (err) {
        return;
      }
      var startTs = performance.now();

      function tick(now) {
        var t = clamp((now - startTs) / durationMs, 0, 1);
        // ease-out cubic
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
      watchSrcEl.textContent = "建立临时加密通道";
      watchStatusEl.textContent = "直拉脱敏快照中…";

      var reduced = prefersReducedMotion();
      animateWatchPhoton(reduced ? 100 : 720);

      state.pullTimers.push(
        setTimeout(function () {
          state.snapshotIndex = (state.snapshotIndex + 1) % WATCH_SNAPSHOTS.length;
          renderWatchSnapshot();
          watchStatusEl.textContent = "已刷新 · 立即断开释放";
        }, reduced ? 120 : 740)
      );

      state.pullTimers.push(
        setTimeout(function () {
          state.pulling = false;
          root.setAttribute("data-watch-pulling", "false");
          watchPullBtn.disabled = false;
          watchStatusEl.textContent = "已断开 · 0 后台耗电";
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
    applyBlurCSS();
    renderWatchSnapshot();

    // Measure mode pill after initial layout & font paint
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
