/* ==========================================================================
   Meonow · Meonum · Bridge Topology — Interactive Handcrafted Widgets (v2)
   Mounts: #meonow-tiles-mount, #meonum-watch-mount, #bridge-arch-mount
   Zero External Dependencies · Zero CLS · Prefers-Reduced-Motion Aware
   ========================================================================== */
(function () {
  'use strict';

  var REDUCED_MOTION =
    typeof window !== 'undefined' &&
    window.matchMedia &&
    window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  function isReducedMotion() {
    if (typeof window === 'undefined' || !window.matchMedia) return REDUCED_MOTION;
    return window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  }

  function escapeHtml(str) {
    return String(str)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  /* ========================================================================
     MOUNT 1 · #meonow-tiles-mount (4 Monocle .cp-tile Interactive Widgets)
     ======================================================================== */
  var MEONOW_TILES_META = [
    {
      index: 0,
      title: '零开流轻工作台',
      summary: '80% 的离席动作不拉视频流，原位完成 WOL 唤醒、虚拟屏热切、锁屏与 AI 态势感知。'
    },
    {
      index: 1,
      title: '折叠屏五五分屏与磷光点阵触控板',
      summary: '物理半折避让折痕，按需切换功能排或全触控板；弱网锁定 1080p 清晰底线并原位平稳降帧。'
    },
    {
      index: 2,
      title: '免开流电脑文件直览与真实锁屏直出',
      summary: '纯数据面检索拉取 Mac 文件；锁屏直推真实系统界面，顶部玻璃胶囊不挡视线不抢焦点。'
    },
    {
      index: 3,
      title: '持久化 Agent 容器与双端诚实边界',
      summary: '内嵌保活登录态的纯净全屏 Agent 入口，并诚实对照 Android 正式版与 iOS 侧载测试版进度。'
    }
  ];

  function mountMeonowTiles() {
    var root = document.getElementById('meonow-tiles-mount');
    if (!root) return;

    root.innerHTML = '';

    var tile1 = buildTile1Workbench();
    var tile2 = buildTile2Foldable();
    var tile3 = buildTile3FilesAndLock();
    var tile4 = buildTile4AgentAndParity();

    var tiles = [tile1, tile2, tile3, tile4];
    tiles.forEach(function (el, idx) {
      el.setAttribute('data-tile-index', String(idx));
      root.appendChild(el);
    });

    setupMeonowObserver(root, tiles);
  }

  function setupMeonowObserver(mountEl, tiles) {
    var currentIndex = -1;

    function notify(idx) {
      if (idx === currentIndex || !MEONOW_TILES_META[idx]) return;
      currentIndex = idx;
      var detail = MEONOW_TILES_META[idx];
      window.dispatchEvent(
        new CustomEvent('meon:meonow-active-tile', {
          detail: {
            index: detail.index,
            title: detail.title,
            summary: detail.summary
          }
        })
      );
    }

    notify(0);

    if (typeof IntersectionObserver === 'undefined') return;

    var ratios = new Array(tiles.length).fill(0);
    var io = new IntersectionObserver(
      function (entries) {
        entries.forEach(function (entry) {
          var idx = Number(entry.target.getAttribute('data-tile-index'));
          if (!Number.isNaN(idx)) {
            ratios[idx] = entry.isIntersecting ? entry.intersectionRatio : 0;
          }
        });
        var bestIdx = -1;
        var bestRatio = 0;
        for (var i = 0; i < ratios.length; i++) {
          if (ratios[i] > bestRatio) {
            bestRatio = ratios[i];
            bestIdx = i;
          }
        }
        if (bestIdx !== -1 && bestRatio >= 0.22) {
          notify(bestIdx);
        }
      },
      {
        rootMargin: '-18% 0px -28% 0px',
        threshold: [0, 0.25, 0.5, 0.75]
      }
    );

    tiles.forEach(function (t) {
      io.observe(t);
    });
  }

  /* ------------------------------------------------------------------------
     Tile 1 · Zero-Stream Workbench (L1 WOL -> L2 Quick Controls -> L3 AI)
     ------------------------------------------------------------------------ */
  function buildTile1Workbench() {
    var article = document.createElement('article');
    article.className = 'cp-tile mw-tile';

    var state = {
      mode: 'offline', // 'offline' | 'online' | 'approval'
      waking: false,
      wakeStep: 0,
      wakeProgress: 0,
      displayDir: 'landscape', // 'landscape' | 'portrait' | 'reset'
      approvalResolved: false,
      receipt: '已学习 2 组物理网卡 MAC · 局域网与私有中转就绪',
      receiptTone: 'muted',
      receiptFlash: false
    };

    var wakeTimers = [];

    function clearWakeTimers() {
      while (wakeTimers.length) {
        clearTimeout(wakeTimers.pop());
      }
    }

    article.innerHTML =
      '<div class="mw-tile-head">' +
      '  <div class="mw-seg" role="tablist" aria-label="轻工作台状态切换">' +
      '    <button type="button" class="mw-seg-btn" role="tab" data-wb-tab="offline" aria-selected="true">离线待唤醒</button>' +
      '    <button type="button" class="mw-seg-btn" role="tab" data-wb-tab="online" aria-selected="false">在线工作台</button>' +
      '    <button type="button" class="mw-seg-btn" role="tab" data-wb-tab="approval" aria-selected="false">AI 待审批</button>' +
      '  </div>' +
      '  <span class="mw-tile-kicker">L1 → L2 → L3 纯数据面</span>' +
      '</div>' +
      '<div class="mw-phone-wrap">' +
      '  <div class="mw-phone">' +
      '    <div class="mw-phone-screen">' +
      '      <div class="mw-phone-statusbar">' +
      '        <span>09:41</span>' +
      '        <span class="mw-phone-notch" aria-hidden="true"></span>' +
      '        <span>5G</span>' +
      '      </div>' +
      '      <div class="mw-phone-hostbar">' +
      '        <div class="mw-phone-host-left">' +
      '          <span class="mw-dot" data-wb-host-dot></span>' +
      '          <span class="mw-phone-host-name">Meon MacBook Pro</span>' +
      '        </div>' +
      '        <span class="mw-pill" data-wb-host-pill>WOL 就绪</span>' +
      '      </div>' +
      '      <div class="mw-phone-body" data-wb-body></div>' +
      '      <div class="mw-phone-receipt" data-wb-receipt aria-live="polite">' +
      '        <span class="mw-dot mw-dot--muted" data-wb-receipt-dot></span>' +
      '        <span class="mw-phone-receipt-text" data-wb-receipt-text></span>' +
      '      </div>' +
      '    </div>' +
      '  </div>' +
      '</div>' +
      '<div class="tile-meta">' +
      '  <h3>零开流轻工作台</h3>' +
      '  <p>80% 的离席动作不拉起视频流，在纯数据面原位完成 WOL 唤醒、虚拟屏热切、立即锁屏与 Mac AI 态势感知。</p>' +
      '</div>';

    var tabButtons = article.querySelectorAll('[data-wb-tab]');
    var hostDot = article.querySelector('[data-wb-host-dot]');
    var hostPill = article.querySelector('[data-wb-host-pill]');
    var bodyEl = article.querySelector('[data-wb-body]');
    var receiptEl = article.querySelector('[data-wb-receipt]');
    var receiptDot = article.querySelector('[data-wb-receipt-dot]');
    var receiptText = article.querySelector('[data-wb-receipt-text]');

    function setReceipt(text, tone, flash) {
      state.receipt = text;
      state.receiptTone = tone || 'blue';
      state.receiptFlash = Boolean(flash);
      renderReceipt();
    }

    function renderReceipt() {
      receiptDot.className = 'mw-dot mw-dot--' + state.receiptTone;
      receiptText.textContent = state.receipt;
      receiptEl.classList.toggle('is-flash', state.receiptFlash);
      if (state.receiptFlash) {
        setTimeout(function () {
          state.receiptFlash = false;
          receiptEl.classList.remove('is-flash');
        }, 720);
      }
    }

    function renderQuotaCard(isCached) {
      return (
        '<div class="mw-card mw-card--soft">' +
        '  <div class="mw-card-row">' +
        '    <span class="mw-card-label">L3 · Mac AI 余量</span>' +
        '    <span class="mw-pill ' +
        (isCached ? '' : 'mw-pill--blue') +
        '">' +
        (isCached ? '离线缓存 · 12分前' : '实读脱敏快照') +
        '</span>' +
        '  </div>' +
        '  <div class="mw-quota-mini-grid">' +
        '    <div class="mw-quota-mini">' +
        '      <div class="mw-quota-mini-top"><span>Antigravity</span><span>81%</span></div>' +
        '      <div class="mw-quota-mini-bar"><div class="mw-quota-mini-fill" style="width:81%"></div></div>' +
        '      <div class="mw-quota-mini-sub">5h 81% · 周限 51%</div>' +
        '    </div>' +
        '    <div class="mw-quota-mini">' +
        '      <div class="mw-quota-mini-top"><span>Codex</span><span>88%</span></div>' +
        '      <div class="mw-quota-mini-bar"><div class="mw-quota-mini-fill mw-quota-mini-fill--orange" style="width:88%"></div></div>' +
        '      <div class="mw-quota-mini-sub">5h 100% · 周限 88%</div>' +
        '    </div>' +
        '  </div>' +
        '</div>'
      );
    }

    function renderQuickControlCard(compact) {
      return (
        '<div class="mw-card">' +
        '  <div class="mw-card-row">' +
        '    <span class="mw-card-label">L2 · 免开流快控与快传</span>' +
        '    <span class="mw-pill">零视频流</span>' +
        '  </div>' +
        '  <div class="mw-ctrl-grid">' +
        '    <div class="mw-ctrl-line">' +
        '      <span class="mw-ctrl-caption">Mac 虚拟屏</span>' +
        '      <div class="mw-chip-group">' +
        '        <button type="button" class="mw-chip' +
        (state.displayDir === 'landscape' ? ' is-active' : '') +
        '" data-wb-cmd="landscape">横屏</button>' +
        '        <button type="button" class="mw-chip' +
        (state.displayDir === 'portrait' ? ' is-active' : '') +
        '" data-wb-cmd="portrait">竖屏</button>' +
        '        <button type="button" class="mw-chip' +
        (state.displayDir === 'reset' ? ' is-active' : '') +
        '" data-wb-cmd="reset">还原</button>' +
        '      </div>' +
        '    </div>' +
        '    <div class="mw-ctrl-line">' +
        '      <span class="mw-ctrl-caption">设备安全</span>' +
        '      <button type="button" class="mw-chip mw-chip--lock" data-wb-cmd="lock">立即锁屏</button>' +
        '    </div>' +
        (compact
          ? ''
          : '    <div class="mw-quick-actions">' +
            '      <button type="button" class="mw-mini-action" data-wb-cmd="sendfile">发文件至 Mac</button>' +
            '      <button type="button" class="mw-mini-action" data-wb-cmd="clipboard">推剪贴板</button>' +
            '    </div>') +
        '  </div>' +
        '</div>'
      );
    }

    function renderBody() {
      tabButtons.forEach(function (btn) {
        var active = btn.getAttribute('data-wb-tab') === state.mode;
        btn.setAttribute('aria-selected', String(active));
      });

      if (state.mode === 'offline') {
        hostDot.className = 'mw-dot mw-dot--orange';
        hostPill.className = 'mw-pill mw-pill--orange';
        hostPill.textContent = state.waking ? '正在唤醒' : 'WOL 就绪';

        var s1Class = state.wakeStep > 1 ? ' is-done' : state.wakeStep === 1 ? ' is-active' : '';
        var s2Class = state.wakeStep > 2 ? ' is-done' : state.wakeStep === 2 ? ' is-active' : '';
        var s3Class = state.wakeStep >= 3 ? ' is-done' : '';
        var wakeBtnLabel = state.waking
          ? state.wakeStep === 1
            ? '发送局域网魔术包…'
            : state.wakeStep === 2
              ? '重拨主机确认握手…'
              : 'Mac 已上线 · 同步中…'
          : '唤醒电脑';

        bodyEl.innerHTML =
          '<div class="mw-card">' +
          '  <div class="mw-wol-title"><span class="mw-dot mw-dot--orange"></span><span>电脑已离线 · WOL 就绪</span></div>' +
          '  <p class="mw-card-sub">原位并发局域网魔术包与自建中转签名跨网唤醒，上线后自动静默刷新态势。</p>' +
          '  <button type="button" class="mw-btn-orange" data-wb-wake ' +
          (state.waking ? 'disabled' : '') +
          '>' +
          '    <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><path d="M12 3v8"/><path d="M18.36 6.64a9 9 0 1 1-12.73 0"/></svg>' +
          '    <span>' +
          wakeBtnLabel +
          '</span>' +
          '  </button>' +
          '  <div class="mw-wol-progress">' +
          '    <div class="mw-wol-track"><div class="mw-wol-fill" style="width:' +
          state.wakeProgress +
          '%"></div></div>' +
          '    <div class="mw-wol-steps">' +
          '      <span class="mw-wol-step' + s1Class + '">1 发魔术包</span>' +
          '      <span class="mw-wol-step' + s2Class + '">2 重拨确认</span>' +
          '      <span class="mw-wol-step' + s3Class + '">3 上线同步</span>' +
          '    </div>' +
          '  </div>' +
          '</div>' +
          '<div class="mw-card mw-card--soft">' +
          '  <div class="mw-card-row"><span class="mw-card-label">L2 · 免开流快传与快控</span><span class="mw-pill">唤醒后可用</span></div>' +
          '  <div class="mw-disabled-strip">' +
          '    <div class="mw-disabled-pill">虚拟屏方向热切</div>' +
          '    <div class="mw-disabled-pill">文件直传与锁屏</div>' +
          '  </div>' +
          '</div>' +
          renderQuotaCard(true);
      } else if (state.mode === 'online') {
        hostDot.className = 'mw-dot mw-dot--green';
        hostPill.className = 'mw-pill mw-pill--green';
        hostPill.textContent = '局域网直连 · 2ms';

        bodyEl.innerHTML =
          '<div class="mw-card">' +
          '  <div class="mw-card-row">' +
          '    <span class="mw-card-label">L1 · 局域网直连 · 2ms</span>' +
          '    <span class="mw-pill mw-pill--blue">零视频流</span>' +
          '  </div>' +
          '  <button type="button" class="mw-btn-blue-soft" data-wb-cmd="fullscreen">按需进入 1080p 全屏桌面</button>' +
          '</div>' +
          renderQuickControlCard(false) +
          renderQuotaCard(false);
      } else {
        hostDot.className = 'mw-dot mw-dot--green';
        hostPill.className = 'mw-pill mw-pill--orange';
        hostPill.textContent = state.approvalResolved ? '待确认归零' : '1 条待确认';

        var alertHtml = state.approvalResolved
          ? '<button type="button" class="mw-alert-bar is-resolved" data-wb-approve>' +
            '  <span class="mw-alert-main"><span class="mw-dot mw-dot--green"></span><span class="mw-alert-text">已跳转处理 Codex 构建校验 · 恢复静默</span></span>' +
            '  <span class="mw-alert-cta">重演</span>' +
            '</button>'
          : '<button type="button" class="mw-alert-bar" data-wb-approve>' +
            '  <span class="mw-alert-main"><span class="mw-dot mw-dot--orange"></span><span class="mw-alert-text">1 个 AI 任务待确认 · Codex 请求执行校验</span></span>' +
            '  <span class="mw-alert-cta">前往处理</span>' +
            '</button>';

        bodyEl.innerHTML =
          '<div class="mw-card">' +
          '  <div class="mw-card-row">' +
          '    <span class="mw-card-label">L1 · 局域网直连 · 2ms</span>' +
          '    <span class="mw-pill mw-pill--blue">零视频流</span>' +
          '  </div>' +
          '  <button type="button" class="mw-btn-blue-soft" data-wb-cmd="fullscreen">按需进入 1080p 全屏桌面</button>' +
          '</div>' +
          alertHtml +
          renderQuickControlCard(true) +
          renderQuotaCard(false);
      }

      renderReceipt();
    }

    function runWakeSequence() {
      if (state.waking) return;
      clearWakeTimers();
      state.waking = true;
      state.wakeStep = 1;
      state.wakeProgress = 34;
      setReceipt('1/3 正在并发局域网魔术包与自建中转唤醒包…', 'orange', true);
      renderBody();

      var t1 = isReducedMotion() ? 220 : 600;
      var t2 = isReducedMotion() ? 460 : 1220;
      var t3 = isReducedMotion() ? 700 : 1800;

      wakeTimers.push(
        setTimeout(function () {
          state.wakeStep = 2;
          state.wakeProgress = 72;
          setReceipt('2/3 正在重拨 Mac 加密通道确认握手…', 'blue', true);
          renderBody();
        }, t1)
      );

      wakeTimers.push(
        setTimeout(function () {
          state.wakeStep = 3;
          state.wakeProgress = 100;
          setReceipt('3/3 Mac 已上线 · 正在同步脱敏态势…', 'green', true);
          renderBody();
        }, t2)
      );

      wakeTimers.push(
        setTimeout(function () {
          state.waking = false;
          state.wakeStep = 0;
          state.wakeProgress = 0;
          state.mode = 'online';
          setReceipt('唤醒完成 · 已切换至零开流在线工作台（2ms）', 'green', true);
          renderBody();
        }, t3)
      );
    }

    article.addEventListener('click', function (ev) {
      var tabBtn = ev.target.closest('[data-wb-tab]');
      if (tabBtn) {
        clearWakeTimers();
        state.waking = false;
        state.wakeStep = 0;
        state.wakeProgress = 0;
        state.mode = tabBtn.getAttribute('data-wb-tab');
        if (state.mode === 'offline') {
          setReceipt('已学习 2 组物理网卡 MAC · 点击亮橙按钮体验原位唤醒', 'muted', false);
        } else if (state.mode === 'online') {
          setReceipt('局域网直连已就绪 · 点击任意快控立即下发免开流指令', 'green', false);
        } else {
          state.approvalResolved = false;
          setReceipt('检测到 1 条高优审批告警 · 点击暖橙告警条可直达待批项', 'orange', false);
        }
        renderBody();
        return;
      }

      if (ev.target.closest('[data-wb-wake]')) {
        runWakeSequence();
        return;
      }

      var approveBtn = ev.target.closest('[data-wb-approve]');
      if (approveBtn) {
        state.approvalResolved = !state.approvalResolved;
        if (state.approvalResolved) {
          setReceipt('已跳转至待批终端会话 · Codex 构建校验已放行', 'green', true);
        } else {
          setReceipt('已重新触发待审批状态 · 告警条固定于顶卡下方', 'orange', true);
        }
        renderBody();
        return;
      }

      var cmdBtn = ev.target.closest('[data-wb-cmd]');
      if (cmdBtn) {
        var cmd = cmdBtn.getAttribute('data-wb-cmd');
        if (cmd === 'landscape' || cmd === 'portrait' || cmd === 'reset') {
          state.displayDir = cmd;
          var labelMap = {
            landscape: 'Mac 虚拟屏已原位热切为横屏（免开流 · 14ms）',
            portrait: 'Mac 虚拟屏已原位热切为竖屏（免开流 · 12ms）',
            reset: 'Mac 虚拟屏已还原默认显示器配置（免开流 · 15ms）'
          };
          setReceipt(labelMap[cmd], 'blue', true);
          renderBody();
        } else if (cmd === 'lock') {
          setReceipt('已下发锁屏指令 · Mac 已立即进入锁屏（免开流）', 'orange', true);
        } else if (cmd === 'sendfile') {
          setReceipt('已通过免开流通道发送附件至 Mac 下载目录', 'green', true);
        } else if (cmd === 'clipboard') {
          setReceipt('已将手机剪贴板内容同步写入 Mac 剪贴板', 'blue', true);
        } else if (cmd === 'fullscreen') {
          setReceipt('日常微操留在本页即可，重度编辑时再一键进入 1080p 全屏', 'blue', true);
        }
      }
    });

    renderBody();
    return article;
  }

  /* ------------------------------------------------------------------------
     Tile 2 · Foldable Half-Deck + Real <canvas> Phosphor Meteor Trackpad
     ------------------------------------------------------------------------ */
  function buildTile2Foldable() {
    var article = document.createElement('article');
    article.className = 'cp-tile mw-tile';

    var FPS_TIERS = [
      {
        fps: '60',
        btn: '1080p · 60fps',
        dot: 'blue',
        text: '局域网满帧 · 锁定 1080p 清晰底线 · 60 fps 零排队控制流',
        badge: '1080p · 60fps'
      },
      {
        fps: '30',
        btn: '1080p · 30fps',
        dot: 'orange',
        text: '弱网原位降帧 · 拒绝降档 720p · 保持 1080p 锐利文字平稳降至 30 fps',
        badge: '1080p · 30fps'
      },
      {
        fps: '20',
        btn: '1080p · 20fps',
        dot: 'orange',
        text: '极弱网清晰保底 · 锁定 1080p 短边与 1.5 Mbps 底线 · 原位降帧至 20 fps',
        badge: '1080p · 20fps'
      }
    ];

    var fpsIndex = 0;
    var deckMode = 'combo'; // 'combo' | 'fn' | 'trackpad'

    article.innerHTML =
      '<div class="mw-tile-head">' +
      '  <div class="mw-seg" role="tablist" aria-label="折叠屏下屏形态切换">' +
      '    <button type="button" class="mw-seg-btn" role="tab" data-fold-mode="combo" aria-selected="true">键鼠同屏</button>' +
      '    <button type="button" class="mw-seg-btn" role="tab" data-fold-mode="fn" aria-selected="false">F1–F12 功能排</button>' +
      '    <button type="button" class="mw-seg-btn" role="tab" data-fold-mode="trackpad" aria-selected="false">全触控板</button>' +
      '  </div>' +
      '  <button type="button" class="mw-fps-btn" data-fps-cycle data-tier="60" title="点击体验弱网原位降帧（保持 1080p 清晰底线）">' +
      '    <span class="mw-dot mw-dot--blue" data-fps-dot></span>' +
      '    <span data-fps-label>1080p · 60fps</span>' +
      '  </button>' +
      '</div>' +
      '<div class="mw-fold-status" aria-live="polite">' +
      '  <div class="mw-fold-status-left">' +
      '    <span class="mw-dot mw-dot--blue" data-fold-dot></span>' +
      '    <span class="mw-fold-status-text" data-fold-text></span>' +
      '  </div>' +
      '  <span class="mw-fold-sharp-tag" data-fold-badge>1080p · 60fps</span>' +
      '</div>' +
      '<div class="mw-fold-deck" data-mode="combo">' +
      '  <div class="mw-fold-hinge" aria-hidden="true"></div>' +
      '  <div class="mw-fold-topbar" data-fold-topbar></div>' +
      '  <div class="mw-kb-zone" data-fold-kb></div>' +
      '  <div class="mw-pad-row">' +
      '    <div class="mw-pad-aux">' +
      '      <button type="button" class="mw-aux-orb" data-pad-aux="左键单击" aria-label="模拟鼠标左键">L</button>' +
      '      <button type="button" class="mw-aux-orb" data-pad-aux="右键菜单" aria-label="模拟鼠标右键">R</button>' +
      '    </div>' +
      '    <div class="mw-pad-shell" data-pad-shell>' +
      '      <canvas class="mw-pad-canvas" data-pad-canvas aria-label="笛卡尔点阵磷光触控板，划过体验差速流星拖尾"></canvas>' +
      '      <span class="mw-pad-hint" data-pad-hint>划过点阵触控板，体验磷光流星拖尾</span>' +
      '      <div class="mw-pad-wheel" data-pad-wheel aria-label="竖向快捷滚轮条">' +
      '        <span class="mw-pad-wheel-thumb" data-pad-wheel-thumb></span>' +
      '      </div>' +
      '    </div>' +
      '    <div class="mw-pad-aux">' +
      '      <button type="button" class="mw-aux-orb" data-pad-aux="直推 Mac 语音输入" aria-label="语音麦">' +
      '        <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><rect x="9" y="2" width="6" height="12" rx="3"/><path d="M5 10a7 7 0 0 0 14 0"/><path d="M12 17v4"/></svg>' +
      '      </button>' +
      '      <button type="button" class="mw-aux-orb" data-pad-aux="独立回车发送" aria-label="回车">↵</button>' +
      '    </div>' +
      '  </div>' +
      '</div>' +
      '<div class="tile-meta">' +
      '  <h3>折叠屏五五分屏 × 磷光点阵触控板</h3>' +
      '  <p>物理半折避让折痕谷底，手指划过点阵呈钴蓝至暖橙差速流星余晖，同时右侧滚轮自动贴边隐匿；弱网锁 1080p 仅平稳降帧。</p>' +
      '</div>';

    var modeBtns = article.querySelectorAll('[data-fold-mode]');
    var fpsBtn = article.querySelector('[data-fps-cycle]');
    var fpsDot = article.querySelector('[data-fps-dot]');
    var fpsLabel = article.querySelector('[data-fps-label]');
    var foldDot = article.querySelector('[data-fold-dot]');
    var foldText = article.querySelector('[data-fold-text]');
    var foldBadge = article.querySelector('[data-fold-badge]');
    var deckEl = article.querySelector('.mw-fold-deck');
    var topbarEl = article.querySelector('[data-fold-topbar]');
    var kbEl = article.querySelector('[data-fold-kb]');
    var padShell = article.querySelector('[data-pad-shell]');
    var padCanvas = article.querySelector('[data-pad-canvas]');
    var padWheel = article.querySelector('[data-pad-wheel]');
    var padWheelThumb = article.querySelector('[data-pad-wheel-thumb]');

    function renderFpsStatus(customMsg) {
      var tier = FPS_TIERS[fpsIndex];
      fpsBtn.setAttribute('data-tier', tier.fps);
      fpsDot.className = 'mw-dot mw-dot--' + tier.dot;
      fpsLabel.textContent = tier.btn;
      foldDot.className = 'mw-dot mw-dot--' + tier.dot;
      foldText.textContent = customMsg || tier.text;
      foldBadge.textContent = tier.badge;
    }

    function renderTopbar() {
      if (deckMode === 'fn') {
        var fnHtml = '<button type="button" class="mw-key-mini" data-key-send="Esc">esc</button><div class="mw-fn-grid">';
        for (var i = 1; i <= 12; i++) {
          fnHtml += '<button type="button" class="mw-fn-key" data-key-send="F' + i + '">F' + i + '</button>';
        }
        fnHtml += '</div>';
        topbarEl.innerHTML = fnHtml;
      } else {
        topbarEl.innerHTML =
          '<button type="button" class="mw-key-mini" data-key-send="Esc">esc</button>' +
          '<div class="mw-fold-tools-rail">' +
          '  <button type="button" class="mw-key-mini" data-key-send="全屏切换">全屏</button>' +
          '  <button type="button" class="mw-key-mini" data-key-send="剪贴板同步">剪贴板</button>' +
          '  <button type="button" class="mw-key-mini" data-key-send="屏幕方向">横竖屏</button>' +
          '  <button type="button" class="mw-key-mini" data-key-send="系统输入法">输入法</button>' +
          '</div>' +
          '<button type="button" class="mw-key-mini" data-fold-quick-fn>F1–F12</button>';
      }
    }

    function renderKeyboard() {
      var r1 = ['Q', 'W', 'E', 'R', 'T', 'Y', 'U', 'I', 'O', 'P'];
      var r2 = ['A', 'S', 'D', 'F', 'G', 'H', 'J', 'K', 'L'];
      var r3 = ['Z', 'X', 'C', 'V', 'B', 'N', 'M'];

      var html =
        '<div class="mw-kb-row mw-kb-row--1">' +
        r1.map(function (k) { return '<button type="button" class="mw-keycap" data-key-send="' + k + '">' + k + '</button>'; }).join('') +
        '</div>' +
        '<div class="mw-kb-row mw-kb-row--2"><span></span>' +
        r2.map(function (k) { return '<button type="button" class="mw-keycap" data-key-send="' + k + '">' + k + '</button>'; }).join('') +
        '<span></span></div>' +
        '<div class="mw-kb-row mw-kb-row--3">' +
        '<button type="button" class="mw-keycap mw-keycap--mod" data-key-send="Shift">⇧</button>' +
        r3.map(function (k) { return '<button type="button" class="mw-keycap" data-key-send="' + k + '">' + k + '</button>'; }).join('') +
        '<button type="button" class="mw-keycap mw-keycap--mod" data-key-send="退格">⌫</button>' +
        '</div>' +
        '<div class="mw-kb-row mw-kb-row--4">' +
        '<button type="button" class="mw-keycap mw-keycap--mod" data-key-send="Ctrl">⌃</button>' +
        '<button type="button" class="mw-keycap mw-keycap--mod" data-key-send="Option">⌥</button>' +
        '<button type="button" class="mw-keycap" data-key-send="Space">Space</button>' +
        '<button type="button" class="mw-keycap mw-keycap--mod" data-key-send="Command">⌘</button>' +
        '<button type="button" class="mw-keycap mw-keycap--mod" data-key-send="Return">↵</button>' +
        '</div>';

      kbEl.innerHTML = html;
    }

    function setDeckMode(mode) {
      deckMode = mode;
      deckEl.setAttribute('data-mode', mode);
      modeBtns.forEach(function (btn) {
        btn.setAttribute('aria-selected', String(btn.getAttribute('data-fold-mode') === mode));
      });
      renderTopbar();
      if (mode === 'trackpad') {
        renderFpsStatus('全触控板模式 · 键盘平滑收起，释放完整点阵触控面积');
      } else if (mode === 'fn') {
        renderFpsStatus('功能排模式 · 工具栏向左收起，原位露出 F1–F12 键帽');
      } else {
        renderFpsStatus();
      }
      // Resize canvas smoothly during and after CSS transition
      setTimeout(resizeTrackpad, 100);
      setTimeout(resizeTrackpad, 280);
    }

    /* ----- Real <canvas> Cartesian Dot-Matrix Phosphor Meteor Trackpad ----- */
    var ctx = padCanvas.getContext('2d');
    var padW = 300;
    var padH = 120;
    var dpr = Math.min(window.devicePixelRatio || 1, 2);
    var gridSpacing = 12;
    var dots = [];
    var rafId = 0;
    var lastFrameTime = 0;
    var wheelHideTimer = 0;
    var isPointerDown = false;
    var prevPt = null;
    var userInteracted = false;

    // Differential phosphor decay constants (ms)
    var TAU_CORE = 680; // Slow glowing spine
    var TAU_HALO = 50;  // Fast outer shimmer

    function buildDotGrid() {
      dots = [];
      var cols = Math.max(8, Math.floor((padW - 28) / gridSpacing));
      var rows = Math.max(4, Math.floor((padH - 18) / gridSpacing));
      var offsetX = (padW - 14 - (cols - 1) * gridSpacing) / 2;
      var offsetY = (padH - (rows - 1) * gridSpacing) / 2;

      for (var r = 0; r < rows; r++) {
        for (var c = 0; c < cols; c++) {
          dots.push({
            x: offsetX + c * gridSpacing,
            y: offsetY + r * gridSpacing,
            core: 0,
            halo: 0,
            age: 0
          });
        }
      }
    }

    function resizeTrackpad() {
      var rect = padShell.getBoundingClientRect();
      if (rect.width < 20 || rect.height < 20) return;
      padW = Math.round(rect.width);
      padH = Math.round(rect.height);
      dpr = Math.min(window.devicePixelRatio || 1, 2);
      padCanvas.width = Math.round(padW * dpr);
      padCanvas.height = Math.round(padH * dpr);
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      buildDotGrid();
      if (isReducedMotion()) {
        seedReducedStaticGlow();
      }
      drawTrackpadFrame(0);
    }

    function seedReducedStaticGlow() {
      var cx = padW * 0.46;
      var cy = padH * 0.48;
      for (var i = 0; i < dots.length; i++) {
        var dx = dots[i].x - cx;
        var dy = dots[i].y - cy;
        var dist = Math.hypot(dx, dy);
        dots[i].core = dist < 34 ? (1 - dist / 34) * 0.72 : 0;
        dots[i].halo = 0;
        dots[i].age = 160;
      }
    }

    function distToSegment(px, py, x1, y1, x2, y2) {
      var vx = x2 - x1;
      var vy = y2 - y1;
      var lenSq = vx * vx + vy * vy;
      if (lenSq < 0.0001) return Math.hypot(px - x1, py - y1);
      var t = Math.max(0, Math.min(1, ((px - x1) * vx + (py - y1) * vy) / lenSq));
      return Math.hypot(px - (x1 + t * vx), py - (y1 + t * vy));
    }

    function exciteAlongSegment(x1, y1, x2, y2) {
      if (isReducedMotion()) {
        for (var r = 0; r < dots.length; r++) {
          var dr = Math.hypot(dots[r].x - x2, dots[r].y - y2);
          dots[r].core = dr < 26 ? Math.max(0, 1 - dr / 26) * 0.85 : 0;
          dots[r].halo = 0;
          dots[r].age = 120;
        }
        drawTrackpadFrame(0);
        return;
      }

      for (var i = 0; i < dots.length; i++) {
        var dot = dots[i];
        var d = distToSegment(dot.x, dot.y, x1, y1, x2, y2);
        if (d < 15) {
          var coreEnergy = 1 - d / 15;
          if (coreEnergy > dot.core) {
            dot.core = Math.min(1, coreEnergy * 1.12);
            dot.age = 0;
          }
        }
        if (d < 40) {
          var haloEnergy = Math.pow(1 - d / 40, 1.7);
          if (haloEnergy > dot.halo) {
            dot.halo = Math.min(1, haloEnergy);
          }
        }
      }
      startAnimationLoop();
    }

    function drawTrackpadFrame(dt) {
      var dark = document.documentElement.getAttribute('data-theme') === 'dark';
      ctx.clearRect(0, 0, padW, padH);

      var decayCore = dt > 0 ? Math.exp(-dt / TAU_CORE) : 1;
      var decayHalo = dt > 0 ? Math.exp(-dt / TAU_HALO) : 1;
      var stillActive = false;

      var restFill = dark ? 'rgba(255, 255, 255, 0.14)' : 'rgba(21, 28, 44, 0.14)';

      for (var i = 0; i < dots.length; i++) {
        var dot = dots[i];
        if (!isReducedMotion() && dt > 0) {
          if (dot.core > 0.008) {
            dot.core *= decayCore;
            dot.age += dt;
          } else {
            dot.core = 0;
            dot.age = 0;
          }
          if (dot.halo > 0.008) {
            dot.halo *= decayHalo;
          } else {
            dot.halo = 0;
          }
        }

        var energy = Math.max(dot.core, dot.halo * 0.65);
        if (energy > 0.01) {
          stillActive = true;
          // Shift phosphor hue from vivid Meon Cobalt Blue (#2575FC) to warm Tangerine Tail (#F57E20) as core ages
          var warmMix = Math.min(1, Math.max(0, (dot.age - 110) / 560)) * (dot.core > dot.halo * 0.5 ? 1 : 0.18);
          var rr = Math.round(37 + (245 - 37) * warmMix);
          var gg = Math.round(117 + (126 - 117) * warmMix);
          var bb = Math.round(252 + (32 - 252) * warmMix);
          var alpha = Math.min(1, 0.24 + energy * 0.85);
          var radius = 1.15 + dot.core * 1.35 + dot.halo * 0.45;

          if (dot.core > 0.25) {
            ctx.beginPath();
            ctx.arc(dot.x, dot.y, radius + 2.4, 0, Math.PI * 2);
            ctx.fillStyle = 'rgba(' + rr + ',' + gg + ',' + bb + ',' + (dot.core * 0.2).toFixed(3) + ')';
            ctx.fill();
          }

          ctx.beginPath();
          ctx.arc(dot.x, dot.y, radius, 0, Math.PI * 2);
          ctx.fillStyle = 'rgba(' + rr + ',' + gg + ',' + bb + ',' + alpha.toFixed(3) + ')';
          ctx.fill();
        } else {
          ctx.beginPath();
          ctx.arc(dot.x, dot.y, 1.1, 0, Math.PI * 2);
          ctx.fillStyle = restFill;
          ctx.fill();
        }
      }

      return stillActive;
    }

    function stepLoop(ts) {
      if (!lastFrameTime) lastFrameTime = ts;
      var dt = Math.min(48, Math.max(0, ts - lastFrameTime));
      lastFrameTime = ts;
      var keepGoing = drawTrackpadFrame(dt);
      if (keepGoing && !isReducedMotion()) {
        rafId = requestAnimationFrame(stepLoop);
      } else {
        rafId = 0;
        lastFrameTime = 0;
      }
    }

    function startAnimationLoop() {
      if (rafId) return;
      lastFrameTime = 0;
      rafId = requestAnimationFrame(stepLoop);
    }

    function hideWheelWhileSwiping() {
      if (isReducedMotion()) return;
      padWheel.classList.add('is-hidden');
      clearTimeout(wheelHideTimer);
      wheelHideTimer = setTimeout(function () {
        if (!isPointerDown) {
          padWheel.classList.remove('is-hidden');
        }
      }, 540);
    }

    function revealWheelSoon() {
      clearTimeout(wheelHideTimer);
      wheelHideTimer = setTimeout(function () {
        padWheel.classList.remove('is-hidden');
      }, 280);
    }

    function getLocalPoint(ev) {
      var rect = padCanvas.getBoundingClientRect();
      return {
        x: ev.clientX - rect.left,
        y: ev.clientY - rect.top
      };
    }

    padCanvas.addEventListener('pointerdown', function (ev) {
      userInteracted = true;
      isPointerDown = true;
      padShell.classList.add('is-active');
      var pt = getLocalPoint(ev);
      prevPt = pt;
      exciteAlongSegment(pt.x, pt.y, pt.x, pt.y);
      hideWheelWhileSwiping();
      try {
        padCanvas.setPointerCapture(ev.pointerId);
      } catch (_err) {
        /* ignore synthetic pointer capture errors */
      }
    });

    padCanvas.addEventListener('pointermove', function (ev) {
      if (ev.pointerType === 'touch' && !isPointerDown) return;
      userInteracted = true;
      padShell.classList.add('is-active');
      var pt = getLocalPoint(ev);
      var from = prevPt || pt;
      exciteAlongSegment(from.x, from.y, pt.x, pt.y);
      prevPt = pt;
      hideWheelWhileSwiping();
    });

    padCanvas.addEventListener('pointerup', function () {
      isPointerDown = false;
      prevPt = null;
      padShell.classList.remove('is-active');
      revealWheelSoon();
    });

    padCanvas.addEventListener('pointerleave', function () {
      isPointerDown = false;
      prevPt = null;
      padShell.classList.remove('is-active');
      revealWheelSoon();
    });

    padCanvas.addEventListener('pointercancel', function () {
      isPointerDown = false;
      prevPt = null;
      padShell.classList.remove('is-active');
      revealWheelSoon();
    });

    // Right-Edge Wheel Direct Drag Interaction
    var wheelDragging = false;
    padWheel.addEventListener('pointerdown', function (ev) {
      ev.stopPropagation();
      wheelDragging = true;
      updateWheelPosition(ev);
      try {
        padWheel.setPointerCapture(ev.pointerId);
      } catch (_err) {
        /* ignore */
      }
    });

    padWheel.addEventListener('pointermove', function (ev) {
      if (!wheelDragging) return;
      ev.stopPropagation();
      updateWheelPosition(ev);
    });

    padWheel.addEventListener('pointerup', function (ev) {
      ev.stopPropagation();
      wheelDragging = false;
      padWheelThumb.style.transform = 'translateY(0px)';
    });

    function updateWheelPosition(ev) {
      var rect = padWheel.getBoundingClientRect();
      var norm = Math.max(-1, Math.min(1, ((ev.clientY - rect.top) / rect.height) * 2 - 1));
      var travel = Math.round(norm * (rect.height * 0.24));
      padWheelThumb.style.transform = 'translateY(' + travel + 'px)';
      renderFpsStatus(norm < 0 ? '右缘快捷滚轮 · 正在平滑向上翻页' : '右缘快捷滚轮 · 正在平滑向下翻页');
    }

    // Play a quiet, inviting initial meteor swipe once when visible
    function playWelcomeMeteor() {
      if (isReducedMotion() || userInteracted) return;
      var t = 0;
      var lastX = padW * 0.2;
      var lastY = padH * 0.62;
      var timer = setInterval(function () {
        if (userInteracted) {
          clearInterval(timer);
          return;
        }
        t += 0.085;
        if (t > 1) {
          clearInterval(timer);
          return;
        }
        var nx = padW * (0.2 + 0.56 * t);
        var ny = padH * (0.62 - 0.28 * Math.sin(t * Math.PI * 1.15));
        exciteAlongSegment(lastX, lastY, nx, ny);
        lastX = nx;
        lastY = ny;
      }, 28);
    }

    article.addEventListener('click', function (ev) {
      var mBtn = ev.target.closest('[data-fold-mode]');
      if (mBtn) {
        setDeckMode(mBtn.getAttribute('data-fold-mode'));
        return;
      }

      if (ev.target.closest('[data-fold-quick-fn]')) {
        setDeckMode('fn');
        return;
      }

      if (ev.target.closest('[data-fps-cycle]')) {
        fpsIndex = (fpsIndex + 1) % FPS_TIERS.length;
        renderFpsStatus();
        return;
      }

      var keyBtn = ev.target.closest('[data-key-send]');
      if (keyBtn) {
        var keyName = keyBtn.getAttribute('data-key-send');
        keyBtn.classList.add('is-hit');
        setTimeout(function () {
          keyBtn.classList.remove('is-hit');
        }, 160);
        renderFpsStatus('高优控制流已发送按键 · ' + keyName);
        return;
      }

      var auxBtn = ev.target.closest('[data-pad-aux]');
      if (auxBtn) {
        var auxLabel = auxBtn.getAttribute('data-pad-aux');
        auxBtn.classList.add('is-hit');
        setTimeout(function () {
          auxBtn.classList.remove('is-hit');
        }, 160);
        renderFpsStatus('触控板辅钮已触发 · ' + auxLabel);
      }
    });

    renderTopbar();
    renderKeyboard();
    renderFpsStatus();

    // Initialize canvas after mount & observe resize / theme changes
    requestAnimationFrame(function () {
      resizeTrackpad();
      if (typeof IntersectionObserver !== 'undefined') {
        var played = false;
        var visIo = new IntersectionObserver(
          function (entries) {
            if (!played && entries[0] && entries[0].isIntersecting) {
              played = true;
              setTimeout(playWelcomeMeteor, 260);
              visIo.disconnect();
            }
          },
          { threshold: 0.4 }
        );
        visIo.observe(padShell);
      }
    });

    if (typeof ResizeObserver !== 'undefined') {
      var ro = new ResizeObserver(function () {
        resizeTrackpad();
      });
      ro.observe(padShell);
    }

    if (typeof MutationObserver !== 'undefined') {
      var themeMo = new MutationObserver(function () {
        drawTrackpadFrame(0);
      });
      themeMo.observe(document.documentElement, {
        attributes: true,
        attributeFilter: ['data-theme']
      });
    }

    return article;
  }

  /* ------------------------------------------------------------------------
     Tile 3 · Zero-Stream Remote Files <-> True macOS Lockscreen (Dual Tab)
     ------------------------------------------------------------------------ */
  function buildTile3FilesAndLock() {
    var article = document.createElement('article');
    article.className = 'cp-tile mw-tile';

    var DIRS = {
      downloads: [
        { id: 'd1', ext: 'PDF', tone: 'orange', name: 'Meon-Product-Brief-v2.pdf', meta: '4.2 MB · 5 分钟前' },
        { id: 'd2', ext: 'APK', tone: 'blue', name: 'Meonow-Android-v1.3.32.apk', meta: '26.8 MB · 今天 09:12' },
        { id: 'd3', ext: 'PNG', tone: 'green', name: 'Hero-Icons-Export-3x.png', meta: '1.9 MB · 昨天' },
        { id: 'd4', ext: 'ZIP', tone: 'blue', name: 'Bridge-Spec-Assets.zip', meta: '12.4 MB · 昨天' }
      ],
      desktop: [
        { id: 'k1', ext: 'FIG', tone: 'orange', name: 'Meon-Family-UI-System.fig', meta: '18.6 MB · 刚刚' },
        { id: 'k2', ext: 'MD', tone: 'blue', name: 'Release-Checklist-v1.0.md', meta: '18 KB · 今天 08:40' },
        { id: 'k3', ext: 'PNG', tone: 'green', name: 'Watch-Safe-Chord-Guide.png', meta: '860 KB · 昨天' },
        { id: 'k4', ext: 'LOG', tone: 'blue', name: 'build-verify-arm64.log', meta: '142 KB · 2 天前' }
      ],
      documents: [
        { id: 'm1', ext: 'PDF', tone: 'orange', name: 'Relay-Deployment-Notes.pdf', meta: '1.4 MB · 本周' },
        { id: 'm2', ext: 'TXT', tone: 'blue', name: 'Weekly-Quota-Audit.txt', meta: '36 KB · 本周' },
        { id: 'm3', ext: 'SVG', tone: 'green', name: 'Topology-Diagram-Draft.svg', meta: '94 KB · 上周' },
        { id: 'm4', ext: 'MD', tone: 'blue', name: 'License-Attribution-List.md', meta: '22 KB · 上周' }
      ]
    };

    var activeTab = 'files'; // 'files' | 'lock'
    var currentDir = 'downloads';
    var searchQuery = '';
    var pulledMap = {}; // id -> 'idle' | 'loading' | 'done'
    var pullProgressMap = {}; // id -> 0..100
    var filesNotice = '复用机主文件通道，无需开启远程视频流';

    // Lockscreen state
    var pinCount = 0;
    var isUnlocked = false;
    var demoTimer = 0;

    article.innerHTML =
      '<div class="mw-tile-head">' +
      '  <div class="mw-seg" role="tablist" aria-label="免开流文件与真实锁屏切换">' +
      '    <button type="button" class="mw-seg-btn" role="tab" data-t3-tab="files" aria-selected="true">免开流文件直览</button>' +
      '    <button type="button" class="mw-seg-btn" role="tab" data-t3-tab="lock" aria-selected="false">真实锁屏直出</button>' +
      '  </div>' +
      '  <span class="mw-tile-kicker" data-t3-kicker>零帧率文件浏览</span>' +
      '</div>' +
      '<div class="mw-dual-stage">' +
      '  <div class="mw-dual-panel mw-files-panel" data-t3-panel="files">' +
      '    <div class="mw-files-top">' +
      '      <div class="mw-dir-tabs" role="tablist" aria-label="Mac 常用目录">' +
      '        <button type="button" class="mw-dir-btn" role="tab" data-dir="downloads" aria-selected="true">下载</button>' +
      '        <button type="button" class="mw-dir-btn" role="tab" data-dir="desktop" aria-selected="false">桌面</button>' +
      '        <button type="button" class="mw-dir-btn" role="tab" data-dir="documents" aria-selected="false">文稿</button>' +
      '      </div>' +
      '      <span class="mw-pill mw-pill--blue">rc/files/1</span>' +
      '    </div>' +
      '    <div class="mw-search-wrap">' +
      '      <svg class="mw-search-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/></svg>' +
      '      <input type="search" class="mw-search-input" data-file-search placeholder="实时筛选文件名，如 pdf、apk、fig…" aria-label="筛选 Mac 文件名" />' +
      '      <button type="button" class="mw-search-clear" data-search-clear hidden aria-label="清空筛选">×</button>' +
      '    </div>' +
      '    <div class="mw-file-list" data-file-list></div>' +
      '    <div class="mw-files-foot" aria-live="polite">' +
      '      <span data-files-notice>复用机主文件通道，无需开启远程视频流</span>' +
      '      <span data-files-count>4 项</span>' +
      '    </div>' +
      '  </div>' +
      '  <div class="mw-dual-panel mw-lock-panel" data-t3-panel="lock" tabindex="0" aria-label="真实 macOS 锁屏直出演示，可直接按键盘或点击下方数字键输入密码" hidden>' +
      '    <div class="mw-lock-capsule" aria-live="polite">' +
      '      <span class="mw-lock-capsule-icon" aria-hidden="true">' +
      '        <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><circle cx="8" cy="15" r="4"/><path d="m10.85 12.15 7.65-7.65"/><path d="m16 7 2 2"/></svg>' +
      '      </span>' +
      '      <span class="mw-lock-capsule-text">更新后需重绑自动解锁 · 直接输密即可</span>' +
      '    </div>' +
      '    <div class="mw-lock-core mw-locked-view" data-lock-locked>' +
      '      <div class="mw-lock-date">12月21日 星期一</div>' +
      '      <div class="mw-lock-clock">09:41</div>' +
      '      <div class="mw-lock-user">' +
      '        <div class="mw-lock-avatar" aria-hidden="true">' +
      '          <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><circle cx="12" cy="8.5" r="3.5"/><path d="M5.5 19a6.5 6.5 0 0 1 13 0"/></svg>' +
      '        </div>' +
      '        <span class="mw-lock-name">Meon</span>' +
      '        <div class="mw-lock-dots" data-pin-dots aria-label="密码输入进度">' +
      '          <span class="mw-lock-dot"></span>' +
      '          <span class="mw-lock-dot"></span>' +
      '          <span class="mw-lock-dot"></span>' +
      '          <span class="mw-lock-dot"></span>' +
      '        </div>' +
      '        <span class="mw-lock-kb-tip">可点数字键、直接敲键盘或点右侧演示</span>' +
      '      </div>' +
      '    </div>' +
      '    <div class="mw-unlocked-view" data-lock-unlocked hidden>' +
      '      <div class="mw-unlocked-window">' +
      '        <div class="mw-unlocked-dots"><span></span><span></span><span></span></div>' +
      '        <div class="mw-unlocked-title"><span class="mw-dot mw-dot--green"></span><span>Mac 已解锁 · 玻璃胶囊自然淡出</span></div>' +
      '        <p class="mw-unlocked-desc">整个输密过程提示胶囊零焦点抢占、完全不遮挡密码栏，解锁后自动切入 1080p 真实桌面。</p>' +
      '      </div>' +
      '      <button type="button" class="mw-relock-btn" data-lock-reset>重新锁屏</button>' +
      '    </div>' +
      '    <div class="mw-lock-controls" data-lock-controls>' +
      '      <button type="button" class="mw-pin-key" data-pin-digit="1">1</button>' +
      '      <button type="button" class="mw-pin-key" data-pin-digit="2">2</button>' +
      '      <button type="button" class="mw-pin-key" data-pin-digit="3">3</button>' +
      '      <button type="button" class="mw-pin-key" data-pin-digit="4">4</button>' +
      '      <button type="button" class="mw-pin-key" data-pin-back aria-label="退格">⌫</button>' +
      '      <button type="button" class="mw-pin-demo" data-pin-demo>输入密码演示</button>' +
      '    </div>' +
      '  </div>' +
      '</div>' +
      '<div class="tile-meta">' +
      '  <h3>免开流电脑文件直览与真实锁屏直出</h3>' +
      '  <p>找文件不必打开远程桌面缩放窗口；遇到 Mac 锁屏直接推流真实系统登录界面，液态玻璃提醒轻悬顶部，零弹窗干扰。</p>' +
      '</div>';

    var t3Tabs = article.querySelectorAll('[data-t3-tab]');
    var t3Kicker = article.querySelector('[data-t3-kicker]');
    var panelFiles = article.querySelector('[data-t3-panel="files"]');
    var panelLock = article.querySelector('[data-t3-panel="lock"]');
    var dirBtns = article.querySelectorAll('[data-dir]');
    var searchInput = article.querySelector('[data-file-search]');
    var searchClear = article.querySelector('[data-search-clear]');
    var fileListEl = article.querySelector('[data-file-list]');
    var filesNoticeEl = article.querySelector('[data-files-notice]');
    var filesCountEl = article.querySelector('[data-files-count]');

    var lockedView = article.querySelector('[data-lock-locked]');
    var unlockedView = article.querySelector('[data-lock-unlocked]');
    var lockControls = article.querySelector('[data-lock-controls]');
    var pinDotEls = article.querySelectorAll('[data-pin-dots] .mw-lock-dot');

    function renderFiles() {
      dirBtns.forEach(function (btn) {
        btn.setAttribute('aria-selected', String(btn.getAttribute('data-dir') === currentDir));
      });
      searchClear.hidden = !searchQuery;

      var items = DIRS[currentDir] || [];
      var q = searchQuery.trim().toLowerCase();
      var filtered = q
        ? items.filter(function (item) {
            return item.name.toLowerCase().indexOf(q) !== -1 || item.ext.toLowerCase().indexOf(q) !== -1;
          })
        : items;

      filesCountEl.textContent = filtered.length + ' 项';
      filesNoticeEl.textContent = filesNotice;

      if (!filtered.length) {
        fileListEl.innerHTML =
          '<div class="mw-file-empty">当前目录没有匹配「' + escapeHtml(searchQuery) + '」的文件</div>';
        return;
      }

      fileListEl.innerHTML = filtered
        .map(function (item) {
          var st = pulledMap[item.id] || 'idle';
          var pct = pullProgressMap[item.id] || 0;
          var btnText = st === 'done' ? '已拉取' : st === 'loading' ? pct + '%' : '拉取';
          return (
            '<div class="mw-file-row">' +
            '  <div class="mw-file-info">' +
            '    <span class="mw-file-badge mw-file-badge--' + item.tone + '">' + item.ext + '</span>' +
            '    <div class="mw-file-text">' +
            '      <span class="mw-file-name">' + escapeHtml(item.name) + '</span>' +
            '      <span class="mw-file-meta">' + escapeHtml(item.meta) + '</span>' +
            '    </div>' +
            '  </div>' +
            '  <button type="button" class="mw-pull-btn' +
            (st === 'done' ? ' is-done' : '') +
            '" data-pull-id="' + item.id + '" ' +
            (st === 'loading' ? 'disabled' : '') +
            '>' +
            '    <span class="mw-pull-bar" style="width:' + (st === 'loading' ? pct : 0) + '%"></span>' +
            '    <span class="mw-pull-label">' + btnText + '</span>' +
            '  </button>' +
            '</div>'
          );
        })
        .join('');
    }

    function triggerPullFile(id) {
      if (pulledMap[id] === 'loading') return;
      if (pulledMap[id] === 'done') {
        filesNotice = '该文件已缓存在本地，可直接调用系统应用打开';
        filesNoticeEl.textContent = filesNotice;
        return;
      }

      var target = null;
      Object.keys(DIRS).forEach(function (k) {
        DIRS[k].forEach(function (item) {
          if (item.id === id) target = item;
        });
      });

      pulledMap[id] = 'loading';
      pullProgressMap[id] = 18;
      filesNotice = '正在直拉 ' + (target ? target.name : '文件') + '（零视频流）…';
      renderFiles();

      if (isReducedMotion()) {
        pulledMap[id] = 'done';
        pullProgressMap[id] = 100;
        filesNotice = '已拉取 ' + (target ? target.name : '文件') + ' · 本地就绪';
        renderFiles();
        return;
      }

      var steps = [42, 74, 96, 100];
      steps.forEach(function (val, idx) {
        setTimeout(function () {
          pullProgressMap[id] = val;
          if (val >= 100) {
            pulledMap[id] = 'done';
            filesNotice = '已拉取 ' + (target ? target.name : '文件') + ' · 全程未开启视频流';
          }
          renderFiles();
        }, (idx + 1) * 165);
      });
    }

    function renderLockscreen() {
      panelLock.classList.toggle('is-unlocked', isUnlocked);
      lockedView.hidden = isUnlocked;
      lockControls.hidden = isUnlocked;
      unlockedView.hidden = !isUnlocked;

      pinDotEls.forEach(function (dot, idx) {
        dot.classList.toggle('is-filled', idx < pinCount);
      });
    }

    function appendPinDigit() {
      if (isUnlocked || pinCount >= 4) return;
      pinCount += 1;
      renderLockscreen();
      if (pinCount >= 4) {
        setTimeout(function () {
          isUnlocked = true;
          renderLockscreen();
        }, isReducedMotion() ? 60 : 260);
      }
    }

    function runPinDemo() {
      clearInterval(demoTimer);
      if (isUnlocked) {
        isUnlocked = false;
        pinCount = 0;
        renderLockscreen();
      }
      if (isReducedMotion()) {
        pinCount = 4;
        isUnlocked = true;
        renderLockscreen();
        return;
      }
      demoTimer = setInterval(function () {
        if (pinCount >= 4 || isUnlocked) {
          clearInterval(demoTimer);
          return;
        }
        appendPinDigit();
      }, 220);
    }

    function setTab(tab) {
      activeTab = tab;
      t3Tabs.forEach(function (btn) {
        btn.setAttribute('aria-selected', String(btn.getAttribute('data-t3-tab') === tab));
      });
      panelFiles.hidden = tab !== 'files';
      panelLock.hidden = tab !== 'lock';
      t3Kicker.textContent = tab === 'files' ? '零帧率文件浏览' : '非阻塞玻璃提示';
    }

    searchInput.addEventListener('input', function () {
      searchQuery = searchInput.value;
      renderFiles();
    });

    panelLock.addEventListener('keydown', function (ev) {
      if (activeTab !== 'lock' || isUnlocked) return;
      if (ev.metaKey || ev.ctrlKey || ev.altKey) return;
      if (ev.key === 'Backspace') {
        ev.preventDefault();
        clearInterval(demoTimer);
        if (pinCount > 0) {
          pinCount -= 1;
          renderLockscreen();
        }
        return;
      }
      if (ev.key.length === 1 && /^[a-zA-Z0-9]$/.test(ev.key)) {
        ev.preventDefault();
        clearInterval(demoTimer);
        appendPinDigit();
      }
    });

    article.addEventListener('click', function (ev) {
      var tabBtn = ev.target.closest('[data-t3-tab]');
      if (tabBtn) {
        setTab(tabBtn.getAttribute('data-t3-tab'));
        return;
      }

      var dirBtn = ev.target.closest('[data-dir]');
      if (dirBtn) {
        currentDir = dirBtn.getAttribute('data-dir');
        filesNotice = '已直连读取 Mac「' + dirBtn.textContent + '」目录（免开流）';
        renderFiles();
        return;
      }

      if (ev.target.closest('[data-search-clear]')) {
        searchQuery = '';
        searchInput.value = '';
        searchInput.focus();
        renderFiles();
        return;
      }

      var pullBtn = ev.target.closest('[data-pull-id]');
      if (pullBtn) {
        triggerPullFile(pullBtn.getAttribute('data-pull-id'));
        return;
      }

      if (ev.target.closest('[data-pin-digit]')) {
        clearInterval(demoTimer);
        appendPinDigit();
        return;
      }

      if (ev.target.closest('[data-pin-back]')) {
        clearInterval(demoTimer);
        if (!isUnlocked && pinCount > 0) {
          pinCount -= 1;
          renderLockscreen();
        }
        return;
      }

      if (ev.target.closest('[data-pin-demo]')) {
        runPinDemo();
        return;
      }

      if (ev.target.closest('[data-lock-reset]')) {
        clearInterval(demoTimer);
        isUnlocked = false;
        pinCount = 0;
        renderLockscreen();
      }
    });

    renderFiles();
    renderLockscreen();
    return article;
  }

  /* ------------------------------------------------------------------------
     Tile 4 · Persistent Agent Container + Android v1.3.32 vs iOS 0.6.0 Parity
     ------------------------------------------------------------------------ */
  function buildTile4AgentAndParity() {
    var article = document.createElement('article');
    article.className = 'cp-tile mw-tile';

    var PARITY_ITEMS = [
      {
        title: '零开流轻工作台（原位 WOL / Mac 快控 / AI 态势）',
        android: '完整支持',
        ios: '尚未同步（当前仍为视频预览式设备页）',
        iosPending: true
      },
      {
        title: '免开流电脑文件直览与应用内 Agent 容器',
        android: '完整支持',
        ios: '尚未同步',
        iosPending: true
      },
      {
        title: '折叠屏半折笔记本态、合并键盘球与双模语音',
        android: '完整支持',
        ios: '不适用或尚未同步',
        iosPending: true
      },
      {
        title: '端到端加密直连、自建中转、硬解与真实锁屏',
        android: '完整支持（热点与 USB 发现、跨网唤醒）',
        ios: '完整支持（硬解、画中画、iPad 键鼠与 Pencil）',
        iosPending: false
      },
      {
        title: '分发安装方式与退后台保活行为',
        android: '独立 APK 直接安装与端内推送收包更新',
        ios: '自签侧载安装（退后台约 30 秒挂起，3 分钟内可恢复）',
        iosPending: true
      }
    ];

    var isPureFullscreen = false;

    article.innerHTML =
      '<div class="mw-tile-head">' +
      '  <span class="mw-tile-kicker">应用内 Agent 容器 · 双端进度透明</span>' +
      '  <button type="button" class="mw-seg-btn is-active" data-pure-toggle aria-pressed="false">体验纯净全屏</button>' +
      '</div>' +
      '<div class="mw-agent-box">' +
      '  <div class="mw-agent-tracks">' +
      '    <div class="mw-agent-track">' +
      '      <div class="mw-agent-track-head"><span class="mw-dot mw-dot--blue"></span><span>双阶段登录态持久化</span></div>' +
      '      <p>首次登录后长期保活，避免系统浏览器反复掉线重登；支持 WebRTC、语音权限、文件上传与会话钉回首页。</p>' +
      '    </div>' +
      '    <div class="mw-agent-track">' +
      '      <div class="mw-agent-track-head"><span class="mw-dot mw-dot--orange"></span><span>一键纯净全屏</span></div>' +
      '      <p>隐藏顶栏、地址栏与底部手势条释放全部视野，无悬浮遮挡退出钮，一次边缘侧滑返回即退出。</p>' +
      '    </div>' +
      '  </div>' +
      '  <div class="mw-pure-preview" data-pure-preview>' +
      '    <div class="mw-pure-chrome">' +
      '      <span>agent.session · 登录态已保活</span>' +
      '      <span>顶部导航栏</span>' +
      '    </div>' +
      '    <div class="mw-pure-content">' +
      '      <span data-pure-label>常规容器态 · 顶栏常驻</span>' +
      '      <span class="mw-pure-gesture">边缘侧滑返回退出</span>' +
      '    </div>' +
      '  </div>' +
      '</div>' +
      '<div class="mw-parity-list" role="list" aria-label="Meonow Android 与 iOS 诚实功能对照">' +
      PARITY_ITEMS.map(function (item) {
        return (
          '<div class="mw-parity-card" role="listitem">' +
          '  <div class="mw-parity-title">' + escapeHtml(item.title) + '</div>' +
          '  <div class="mw-parity-rows">' +
          '    <div class="mw-parity-cell">' +
          '      <span class="mw-parity-os mw-parity-os--android">Android v1.3.32</span>' +
          '      <span>' + escapeHtml(item.android) + '</span>' +
          '    </div>' +
          '    <div class="mw-parity-cell">' +
          '      <span class="mw-parity-os ' +
          (item.iosPending ? 'mw-parity-os--ios-pending' : 'mw-parity-os--ios') +
          '">iOS 0.6.0</span>' +
          '      <span>' + escapeHtml(item.ios) + '</span>' +
          '    </div>' +
          '  </div>' +
          '</div>'
        );
      }).join('') +
      '</div>' +
      '<div class="tile-meta">' +
      '  <h3>持久化 Agent 容器与双端诚实边界</h3>' +
      '  <p>Android 正式版与 iOS 侧载测试版共用同一套 Rust 加密传输内核，上层轻工作台进度在此如实列明。</p>' +
      '</div>';

    var pureBtn = article.querySelector('[data-pure-toggle]');
    var purePreview = article.querySelector('[data-pure-preview]');
    var pureLabel = article.querySelector('[data-pure-label]');

    pureBtn.addEventListener('click', function () {
      isPureFullscreen = !isPureFullscreen;
      pureBtn.setAttribute('aria-pressed', String(isPureFullscreen));
      pureBtn.textContent = isPureFullscreen ? '退出纯净全屏' : '体验纯净全屏';
      purePreview.classList.toggle('is-pure', isPureFullscreen);
      pureLabel.textContent = isPureFullscreen
        ? '纯净全屏态 · 地址栏与顶栏已收隐'
        : '常规容器态 · 顶栏常驻';
    });

    return article;
  }

  /* ========================================================================
     MOUNT 2 · #meonum-watch-mount (Sculptural Circular OLED Watch on White)
     Zero forbidden brand/OS/ABI terms · Strictly Safe Inscribed Geometry
     ======================================================================== */
  function mountMeonumWatch() {
    var root = document.getElementById('meonum-watch-mount');
    if (!root) return;

    var SNAPSHOTS = [
      {
        freshness: 'MacBook Pro · 刚刚',
        pct5h: 81,
        pctWeek: 51,
        surplus: '结余 +24%',
        pending: 1,
        running: 2,
        todayTok: '652K',
        time: '09:41'
      },
      {
        freshness: 'MacBook Pro · 1秒前',
        pct5h: 79,
        pctWeek: 50,
        surplus: '结余 +22%',
        pending: 1,
        running: 2,
        todayTok: '668K',
        time: '09:42'
      }
    ];

    var viewMode = 'slot'; // 'slot' | 'card'
    var snapIdx = 0;
    var pulling = false;
    var pullTimers = [];

    // Gauge circle geometry (240deg open bottom arc)
    var OUTER_R = 36;
    var INNER_R = 29;
    var OUTER_ARC = 2 * Math.PI * OUTER_R * (240 / 360); // ~150.8
    var INNER_ARC = 2 * Math.PI * INNER_R * (240 / 360); // ~121.5

    root.innerHTML =
      '<div class="mw-watch-pedestal">' +
      '  <div class="mw-watch-chassis" data-watch-chassis data-pull-phase="0">' +
      '    <span class="mw-watch-crown" aria-hidden="true"></span>' +
      '    <span class="mw-watch-pulse" aria-hidden="true"></span>' +
      '    <div class="mw-watch-oled">' +
      '      <div class="mw-watch-face mw-face-slot" data-watch-face="slot">' +
      '        <div class="mw-slot-date">12月21日 星期一</div>' +
      '        <div class="mw-slot-time" data-w-time>09:41</div>' +
      '        <div class="mw-slot-complications">' +
      '          <div class="mw-comp-side">' +
      '            <span class="mw-comp-side-val mw-comp-side-val--orange" data-w-pending>1</span>' +
      '            <span class="mw-comp-side-lbl">待确认</span>' +
      '          </div>' +
      '          <div class="mw-comp-gauge">' +
      '            <svg viewBox="0 0 88 88" aria-hidden="true">' +
      '              <g transform="rotate(150 44 44)">' +
      '                <circle class="mw-gauge-arc-bg" cx="44" cy="44" r="' + OUTER_R + '" stroke-width="5" stroke-dasharray="' + OUTER_ARC.toFixed(1) + ' 300"></circle>' +
      '                <circle class="mw-gauge-arc-blue" data-w-arc-blue cx="44" cy="44" r="' + OUTER_R + '" stroke-width="5" stroke-dasharray="' + OUTER_ARC.toFixed(1) + ' 300" stroke-dashoffset="0"></circle>' +
      '                <circle class="mw-gauge-arc-bg" cx="44" cy="44" r="' + INNER_R + '" stroke-width="3.6" stroke-dasharray="' + INNER_ARC.toFixed(1) + ' 300"></circle>' +
      '                <circle class="mw-gauge-arc-orange" data-w-arc-orange cx="44" cy="44" r="' + INNER_R + '" stroke-width="3.6" stroke-dasharray="' + INNER_ARC.toFixed(1) + ' 300" stroke-dashoffset="0"></circle>' +
      '              </g>' +
      '            </svg>' +
      '            <div class="mw-comp-gauge-text">' +
      '              <span class="mw-comp-tag">AGY</span>' +
      '              <span class="mw-comp-pct" data-w-pct-slot>81%</span>' +
      '              <span class="mw-comp-week" data-w-week-slot>周 51%</span>' +
      '            </div>' +
      '          </div>' +
      '          <div class="mw-comp-side">' +
      '            <span class="mw-comp-side-val" data-w-today>652K</span>' +
      '            <span class="mw-comp-side-lbl">今日</span>' +
      '          </div>' +
      '        </div>' +
      '      </div>' +
      '      <div class="mw-watch-face mw-face-card" data-watch-face="card" hidden>' +
      '        <div class="mw-watch-top-pill">' +
      '          <span class="mw-dot mw-dot--green" data-w-card-dot></span>' +
      '          <span data-w-freshness>MacBook Pro · 刚刚</span>' +
      '        </div>' +
      '        <div class="mw-watch-main-card">' +
      '          <div class="mw-wcard-head">' +
      '            <span class="mw-wcard-brand"><span class="mw-wcard-chip">AGY</span><span>Antigravity</span></span>' +
      '            <span class="mw-wcard-surplus" data-w-surplus>结余 +24%</span>' +
      '          </div>' +
      '          <div class="mw-wcard-body">' +
      '            <span class="mw-wcard-big" data-w-pct-card>81%</span>' +
      '            <div class="mw-wcard-bars">' +
      '              <div class="mw-wbar-row">' +
      '                <div class="mw-wbar-label"><span>5h</span><span data-w-5h-val>81%</span></div>' +
      '                <div class="mw-wbar-track"><div class="mw-wbar-fill-blue" data-w-5h-bar style="width:81%"></div></div>' +
      '              </div>' +
      '              <div class="mw-wbar-row">' +
      '                <div class="mw-wbar-label"><span>周限</span><span data-w-wk-val>51%</span></div>' +
      '                <div class="mw-wbar-track"><div class="mw-wbar-fill-orange" data-w-wk-bar style="width:51%"></div></div>' +
      '              </div>' +
      '            </div>' +
      '          </div>' +
      '        </div>' +
      '        <div class="mw-watch-task-pill">' +
      '          <span class="mw-dot mw-dot--orange"></span>' +
      '          <span data-w-task>1 待确认 · 2 运行中</span>' +
      '        </div>' +
      '      </div>' +
      '    </div>' +
      '  </div>' +
      '</div>' +
      '<div class="mw-watch-controls">' +
      '  <div class="mw-watch-seg" role="tablist" aria-label="腕表展示模式">' +
      '    <button type="button" class="mw-watch-seg-btn" role="tab" data-w-mode="slot" aria-selected="true">表盘余量槽位</button>' +
      '    <button type="button" class="mw-watch-seg-btn" role="tab" data-w-mode="card" aria-selected="false">腕上实时余量卡</button>' +
      '  </div>' +
      '  <button type="button" class="mw-watch-pull-btn" data-w-pull>' +
      '    <svg class="mw-watch-spin" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><path d="M21 12a9 9 0 1 1-2.64-6.36"/><path d="M21 3v6h-6"/></svg>' +
      '    <span data-w-pull-label>按需直拉</span>' +
      '  </button>' +
      '</div>' +
      '<div class="mw-watch-loop-status" data-w-loop-status data-phase="0" aria-live="polite">' +
      '  抬腕 0ms 读缓存 · 点按「按需直拉」演练断连闭环' +
      '</div>' +
      '<div class="mw-watch-principles">' +
      '  <span><i class="mw-dot mw-dot--blue"></i>零凭据落腕</span>' +
      '  <span><i class="mw-dot mw-dot--orange"></i>按需直拉脱敏快照</span>' +
      '  <span><i class="mw-dot mw-dot--green"></i>拉完即断 · 0 后台耗电</span>' +
      '</div>';

    var chassis = root.querySelector('[data-watch-chassis]');
    var slotFace = root.querySelector('[data-watch-face="slot"]');
    var cardFace = root.querySelector('[data-watch-face="card"]');
    var modeBtns = root.querySelectorAll('[data-w-mode]');
    var pullBtn = root.querySelector('[data-w-pull]');
    var pullLabel = root.querySelector('[data-w-pull-label]');
    var loopStatus = root.querySelector('[data-w-loop-status]');

    var timeEl = root.querySelector('[data-w-time]');
    var pendingEl = root.querySelector('[data-w-pending]');
    var todayEl = root.querySelector('[data-w-today]');
    var pctSlotEl = root.querySelector('[data-w-pct-slot]');
    var weekSlotEl = root.querySelector('[data-w-week-slot]');
    var arcBlue = root.querySelector('[data-w-arc-blue]');
    var arcOrange = root.querySelector('[data-w-arc-orange]');

    var cardDot = root.querySelector('[data-w-card-dot]');
    var freshnessEl = root.querySelector('[data-w-freshness]');
    var surplusEl = root.querySelector('[data-w-surplus]');
    var pctCardEl = root.querySelector('[data-w-pct-card]');
    var val5hEl = root.querySelector('[data-w-5h-val]');
    var bar5hEl = root.querySelector('[data-w-5h-bar]');
    var valWkEl = root.querySelector('[data-w-wk-val]');
    var barWkEl = root.querySelector('[data-w-wk-bar]');
    var taskEl = root.querySelector('[data-w-task]');

    function applySnapshot(snap) {
      timeEl.textContent = snap.time;
      pendingEl.textContent = String(snap.pending);
      todayEl.textContent = snap.todayTok;
      pctSlotEl.textContent = snap.pct5h + '%';
      weekSlotEl.textContent = '周 ' + snap.pctWeek + '%';

      arcBlue.style.strokeDashoffset = (OUTER_ARC * (1 - snap.pct5h / 100)).toFixed(1);
      arcOrange.style.strokeDashoffset = (INNER_ARC * (1 - snap.pctWeek / 100)).toFixed(1);

      freshnessEl.textContent = snap.freshness;
      surplusEl.textContent = snap.surplus;
      pctCardEl.textContent = snap.pct5h + '%';
      val5hEl.textContent = snap.pct5h + '%';
      bar5hEl.style.width = snap.pct5h + '%';
      valWkEl.textContent = snap.pctWeek + '%';
      barWkEl.style.width = snap.pctWeek + '%';
      taskEl.textContent = snap.pending + ' 待确认 · ' + snap.running + ' 运行中';
    }

    function setViewMode(mode) {
      viewMode = mode;
      slotFace.hidden = mode !== 'slot';
      cardFace.hidden = mode !== 'card';
      modeBtns.forEach(function (btn) {
        btn.setAttribute('aria-selected', String(btn.getAttribute('data-w-mode') === mode));
      });
    }

    function runOnDemandPull() {
      if (pulling) return;
      while (pullTimers.length) clearTimeout(pullTimers.pop());

      pulling = true;
      pullBtn.disabled = true;
      pullBtn.classList.add('is-pulling');
      pullLabel.textContent = '直拉中…';

      // Phase 1: Temporary E2EE handshake
      chassis.setAttribute('data-pull-phase', '1');
      loopStatus.setAttribute('data-phase', '1');
      loopStatus.textContent = '① 临时建链（E2EE）· 向本机只读通道握手';
      cardDot.className = 'mw-dot mw-dot--blue';
      freshnessEl.textContent = '正在建链（E2EE）…';

      var t1 = isReducedMotion() ? 240 : 680;
      var t2 = isReducedMotion() ? 520 : 1420;
      var t3 = isReducedMotion() ? 900 : 2500;

      // Phase 2: Pull sanitized snapshot
      pullTimers.push(
        setTimeout(function () {
          chassis.setAttribute('data-pull-phase', '2');
          loopStatus.setAttribute('data-phase', '2');
          loopStatus.textContent = '② 拉取脱敏快照 · 仅读取单文件余量与任务摘要';
          cardDot.className = 'mw-dot mw-dot--orange';
          snapIdx = (snapIdx + 1) % SNAPSHOTS.length;
          applySnapshot(SNAPSHOTS[snapIdx]);
          freshnessEl.textContent = '已拉取脱敏快照';
        }, t1)
      );

      // Phase 3: Disconnect immediately
      pullTimers.push(
        setTimeout(function () {
          chassis.setAttribute('data-pull-phase', '3');
          loopStatus.setAttribute('data-phase', '3');
          loopStatus.textContent = '③ 立即断连释放 · 0 后台耗电';
          cardDot.className = 'mw-dot mw-dot--green';
          freshnessEl.textContent = SNAPSHOTS[snapIdx].freshness;
          pullBtn.classList.remove('is-pulling');
          pullLabel.textContent = '已断连归静';
        }, t2)
      );

      // Return to calm resting state
      pullTimers.push(
        setTimeout(function () {
          pulling = false;
          pullBtn.disabled = false;
          pullLabel.textContent = '按需直拉';
          chassis.setAttribute('data-pull-phase', '0');
          loopStatus.setAttribute('data-phase', '0');
          loopStatus.textContent = '通道已释放归静 · 再次点击可重演按需直拉三阶段闭环';
        }, t3)
      );
    }

    root.addEventListener('click', function (ev) {
      var mBtn = ev.target.closest('[data-w-mode]');
      if (mBtn) {
        setViewMode(mBtn.getAttribute('data-w-mode'));
        return;
      }
      if (ev.target.closest('[data-w-pull]')) {
        runOnDemandPull();
      }
    });

    applySnapshot(SNAPSHOTS[0]);
    setViewMode(viewMode);
  }

  /* ========================================================================
     MOUNT 3 · #bridge-arch-mount (Pure White Interactive SVG + rc-relay Copy)
     ======================================================================== */
  var RELAY_DOCKER_CMD = [
    'cd remote-control',
    'docker build -f apps/rc-relay/Dockerfile -t rc-relay .',
    'docker run -d --name rc-relay --restart unless-stopped \\',
    '  --network host \\',
    '  -v rc-relay:/var/lib/rc-relay \\',
    '  rc-relay',
    '# 查看初始 rcr1… 中转码，或进入交互式终端管理面板',
    'docker logs rc-relay',
    'docker exec -it rc-relay ui'
  ].join('\n');

  function mountBridgeArch() {
    var root = document.getElementById('bridge-arch-mount');
    if (!root) return;

    var activeFilter = 'all'; // 'all' | 'stream' | 'files' | 'watch'

    root.innerHTML =
      '<div class="mw-bridge-filters" role="group" aria-label="三端桥梁通道筛选">' +
      '  <button type="button" class="mw-filter-btn" data-bridge-filter="all" aria-pressed="true">全链路</button>' +
      '  <button type="button" class="mw-filter-btn" data-bridge-filter="stream" aria-pressed="false"><span class="mw-dot mw-dot--blue"></span><span>桌面全流 &amp; 语音</span></button>' +
      '  <button type="button" class="mw-filter-btn" data-bridge-filter="files" aria-pressed="false"><span class="mw-dot" style="background:#5c9bff"></span><span>免开流文件 &amp; 轻控</span></button>' +
      '  <button type="button" class="mw-filter-btn" data-bridge-filter="watch" aria-pressed="false"><span class="mw-dot mw-dot--orange"></span><span>腕上脱敏快照</span></button>' +
      '</div>' +
      '<div class="mw-bridge-svg-wrap">' +
      '  <svg class="mw-bridge-svg mw-bridge-svg--wide" data-bridge-svg data-focus="all" viewBox="0 0 960 366" role="img" aria-label="Meonest、Meonow 与 Meonum 三端加密连接桥梁拓扑图">' +
      '    <defs>' +
      '      <clipPath id="mw-clip-meonow"><rect x="96" y="122" width="64" height="64" rx="16"/></clipPath>' +
      '      <clipPath id="mw-clip-meonest"><rect x="442" y="116" width="76" height="76" rx="19"/></clipPath>' +
      '      <clipPath id="mw-clip-meonum"><rect x="800" y="122" width="64" height="64" rx="16"/></clipPath>' +
      '      <marker id="mw-arrow-blue" viewBox="0 0 10 10" refX="7" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">' +
      '        <path d="M 1 2 L 8 5 L 1 8 z" fill="#2575fc"/>' +
      '      </marker>' +
      '      <marker id="mw-arrow-sky" viewBox="0 0 10 10" refX="7" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">' +
      '        <path d="M 1 2 L 8 5 L 1 8 z" fill="#5c9bff"/>' +
      '      </marker>' +
      '      <marker id="mw-arrow-orange" viewBox="0 0 10 10" refX="7" refY="5" markerWidth="6" markerHeight="6" orient="auto">' +
      '        <path d="M 1 2 L 8 5 L 1 8 z" fill="#e26912"/>' +
      '      </marker>' +
      '    </defs>' +
      '    <!-- Channel 1: Full Desktop Stream & Voice (Meonow <-> Meonest, Top Solid Cobalt) -->' +
      '    <g class="mw-svg-channel" data-channel="stream" tabindex="0" role="button" aria-label="聚焦桌面全流与语音通道">' +
      '      <path class="mw-svg-path-base mw-svg-path-stream" d="M 182 134 C 252 84, 352 84, 412 132" marker-start="url(#mw-arrow-blue)" marker-end="url(#mw-arrow-blue)"/>' +
      '      <rect class="mw-svg-pill-bg" x="210" y="38" width="180" height="42" rx="21"/>' +
      '      <text class="mw-svg-pill-text" x="300" y="57" text-anchor="middle">桌面全流 &amp; 语音</text>' +
      '      <text class="mw-svg-pill-sub" x="300" y="72" text-anchor="middle">1080p 清晰底线 · 低延迟硬编</text>' +
      '    </g>' +
      '    <!-- Channel 2: Zero-Stream Files & Quick Controls (Meonow <-> Meonest, Bottom Soft-Blue Dashed) -->' +
      '    <g class="mw-svg-channel" data-channel="files" tabindex="0" role="button" aria-label="聚焦免开流文件与轻控通道">' +
      '      <path class="mw-svg-path-base mw-svg-path-files mw-svg-flow-files" d="M 182 174 C 252 224, 352 224, 412 176" marker-start="url(#mw-arrow-sky)" marker-end="url(#mw-arrow-sky)"/>' +
      '      <rect class="mw-svg-pill-bg" x="206" y="232" width="188" height="42" rx="21"/>' +
      '      <text class="mw-svg-pill-text" x="300" y="251" text-anchor="middle">rc/files/1 免开流与快控</text>' +
      '      <text class="mw-svg-pill-sub" x="300" y="266" text-anchor="middle">直览文件 · 虚拟屏热切 · 锁屏</text>' +
      '    </g>' +
      '    <!-- Channel 3: Watch Sanitized Snapshot (Meonest -> Meonum, Light Warm Orange Dashed) -->' +
      '    <g class="mw-svg-channel" data-channel="watch" tabindex="0" role="button" aria-label="聚焦腕上脱敏快照通道">' +
      '      <path class="mw-svg-path-base mw-svg-path-watch mw-svg-flow-watch" d="M 548 154 C 620 116, 702 116, 776 154" marker-end="url(#mw-arrow-orange)"/>' +
      '      <rect class="mw-svg-pill-bg" x="560" y="72" width="204" height="42" rx="21"/>' +
      '      <text class="mw-svg-pill-text" x="662" y="91" text-anchor="middle">watch-quota: 只读脱敏</text>' +
      '      <text class="mw-svg-pill-sub" x="662" y="106" text-anchor="middle">单文件放行 · 拉完即断</text>' +
      '    </g>' +
      '    <!-- Left Node: Meonow -->' +
      '    <g class="mw-svg-node" data-node="meonow">' +
      '      <circle class="mw-svg-node-card" cx="128" cy="154" r="52"/>' +
      '      <image href="assets/icon-meonow.webp" x="96" y="122" width="64" height="64" clip-path="url(#mw-clip-meonow)"/>' +
      '      <text class="mw-svg-node-title" x="128" y="230" text-anchor="middle">Meonow</text>' +
      '      <text class="mw-svg-node-sub" x="128" y="248" text-anchor="middle">Android v1.3.32 · iOS 0.6.0</text>' +
      '    </g>' +
      '    <!-- Center Heavy Anchor Node: Meonest -->' +
      '    <g class="mw-svg-node" data-node="meonest">' +
      '      <circle class="mw-svg-anchor-halo" cx="480" cy="154" r="68"/>' +
      '      <circle class="mw-svg-node-card" cx="480" cy="154" r="58"/>' +
      '      <circle class="mw-svg-anchor-ring" cx="480" cy="154" r="58"/>' +
      '      <image href="assets/icon-meonest.webp" x="442" y="116" width="76" height="76" clip-path="url(#mw-clip-meonest)"/>' +
      '      <text class="mw-svg-node-title" x="480" y="246" text-anchor="middle">Meonest · macOS v1.0.0</text>' +
      '      <rect class="mw-svg-anchor-badge-bg" x="394" y="258" width="172" height="26" rx="13"/>' +
      '      <text class="mw-svg-anchor-badge-text" x="480" y="275" text-anchor="middle">凭据与账本 100% 留本机</text>' +
      '    </g>' +
      '    <!-- Right Node: Meonum -->' +
      '    <g class="mw-svg-node" data-node="meonum">' +
      '      <circle class="mw-svg-node-card" cx="832" cy="154" r="52"/>' +
      '      <image href="assets/icon-meonum.webp" x="800" y="122" width="64" height="64" clip-path="url(#mw-clip-meonum)"/>' +
      '      <text class="mw-svg-node-title" x="832" y="230" text-anchor="middle">Meonum</text>' +
      '      <text class="mw-svg-node-sub" x="832" y="248" text-anchor="middle">Watch v1.1.3 · 腕上读数</text>' +
      '    </g>' +
      '    <text class="mw-svg-footer-note" x="480" y="342" text-anchor="middle">全程端到端加密 · 局域网直连 → IPv6 直连 → 自建私有中转</text>' +
      '  </svg>' +
      '  <!-- Mobile Vertical Bridge SVG (<=640px, crisp large readable labels) -->' +
      '  <svg class="mw-bridge-svg mw-bridge-svg--tall" data-bridge-svg data-focus="all" viewBox="0 0 360 606" role="img" aria-label="Meonow、Meonest 与 Meonum 竖向三端桥梁拓扑图">' +
      '    <defs>' +
      '      <clipPath id="mw-mclip-meonow"><rect x="154" y="24" width="52" height="52" rx="13"/></clipPath>' +
      '      <clipPath id="mw-mclip-meonest"><rect x="148" y="220" width="64" height="64" rx="16"/></clipPath>' +
      '      <clipPath id="mw-mclip-meonum"><rect x="154" y="466" width="52" height="52" rx="13"/></clipPath>' +
      '      <marker id="mw-marrow-blue" viewBox="0 0 10 10" refX="7" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">' +
      '        <path d="M 1 2 L 8 5 L 1 8 z" fill="#2575fc"/>' +
      '      </marker>' +
      '      <marker id="mw-marrow-sky" viewBox="0 0 10 10" refX="7" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">' +
      '        <path d="M 1 2 L 8 5 L 1 8 z" fill="#5c9bff"/>' +
      '      </marker>' +
      '      <marker id="mw-marrow-orange" viewBox="0 0 10 10" refX="7" refY="5" markerWidth="6" markerHeight="6" orient="auto">' +
      '        <path d="M 1 2 L 8 5 L 1 8 z" fill="#e26912"/>' +
      '      </marker>' +
      '    </defs>' +
      '    <!-- Vertical Channel 1: Stream & Voice (Left Arc) -->' +
      '    <g class="mw-svg-channel" data-channel="stream" tabindex="0" role="button" aria-label="聚焦桌面全流与语音通道">' +
      '      <path class="mw-svg-path-base mw-svg-path-stream" d="M 136 66 C 58 98, 58 186, 130 226" marker-start="url(#mw-marrow-blue)" marker-end="url(#mw-marrow-blue)"/>' +
      '      <rect class="mw-svg-pill-bg" x="10" y="138" width="152" height="40" rx="20"/>' +
      '      <text class="mw-svg-pill-text" x="86" y="156" text-anchor="middle">桌面全流 &amp; 语音</text>' +
      '      <text class="mw-svg-pill-sub" x="86" y="170" text-anchor="middle">1080p 清晰底线</text>' +
      '    </g>' +
      '    <!-- Vertical Channel 2: Zero-Stream Files (Right Arc) -->' +
      '    <g class="mw-svg-channel" data-channel="files" tabindex="0" role="button" aria-label="聚焦免开流文件与轻控通道">' +
      '      <path class="mw-svg-path-base mw-svg-path-files mw-svg-flow-files" d="M 224 66 C 302 98, 302 186, 230 226" marker-start="url(#mw-marrow-sky)" marker-end="url(#mw-marrow-sky)"/>' +
      '      <rect class="mw-svg-pill-bg" x="198" y="138" width="152" height="40" rx="20"/>' +
      '      <text class="mw-svg-pill-text" x="274" y="156" text-anchor="middle">rc/files/1 免开流</text>' +
      '      <text class="mw-svg-pill-sub" x="274" y="170" text-anchor="middle">文件直览 · 快控锁屏</text>' +
      '    </g>' +
      '    <!-- Vertical Channel 3: Watch Snapshot (Center Down) -->' +
      '    <g class="mw-svg-channel" data-channel="watch" tabindex="0" role="button" aria-label="聚焦腕上脱敏快照通道">' +
      '      <path class="mw-svg-path-base mw-svg-path-watch mw-svg-flow-watch" d="M 180 362 L 180 444" marker-end="url(#mw-marrow-orange)"/>' +
      '      <rect class="mw-svg-pill-bg" x="78" y="382" width="204" height="40" rx="20"/>' +
      '      <text class="mw-svg-pill-text" x="180" y="400" text-anchor="middle">watch-quota: 只读脱敏</text>' +
      '      <text class="mw-svg-pill-sub" x="180" y="414" text-anchor="middle">单文件放行 · 拉完即断</text>' +
      '    </g>' +
      '    <!-- Top Node: Meonow -->' +
      '    <g class="mw-svg-node" data-node="meonow">' +
      '      <circle class="mw-svg-node-card" cx="180" cy="50" r="42"/>' +
      '      <image href="assets/icon-meonow.webp" x="154" y="24" width="52" height="52" clip-path="url(#mw-mclip-meonow)"/>' +
      '      <text class="mw-svg-node-title" x="180" y="110" text-anchor="middle">Meonow</text>' +
      '      <text class="mw-svg-node-sub" x="180" y="126" text-anchor="middle">Android v1.3.32 · iOS 0.6.0</text>' +
      '    </g>' +
      '    <!-- Middle Heavy Anchor Node: Meonest -->' +
      '    <g class="mw-svg-node" data-node="meonest">' +
      '      <circle class="mw-svg-anchor-halo" cx="180" cy="252" r="56"/>' +
      '      <circle class="mw-svg-node-card" cx="180" cy="252" r="48"/>' +
      '      <circle class="mw-svg-anchor-ring" cx="180" cy="252" r="48"/>' +
      '      <image href="assets/icon-meonest.webp" x="148" y="220" width="64" height="64" clip-path="url(#mw-mclip-meonest)"/>' +
      '      <text class="mw-svg-node-title" x="180" y="324" text-anchor="middle">Meonest · macOS v1.0.0</text>' +
      '      <rect class="mw-svg-anchor-badge-bg" x="94" y="332" width="172" height="22" rx="11"/>' +
      '      <text class="mw-svg-anchor-badge-text" x="180" y="347" text-anchor="middle">凭据与账本 100% 留本机</text>' +
      '    </g>' +
      '    <!-- Bottom Node: Meonum -->' +
      '    <g class="mw-svg-node" data-node="meonum">' +
      '      <circle class="mw-svg-node-card" cx="180" cy="492" r="42"/>' +
      '      <image href="assets/icon-meonum.webp" x="154" y="466" width="52" height="52" clip-path="url(#mw-mclip-meonum)"/>' +
      '      <text class="mw-svg-node-title" x="180" y="552" text-anchor="middle">Meonum</text>' +
      '      <text class="mw-svg-node-sub" x="180" y="568" text-anchor="middle">Watch v1.1.3 · 腕上读数</text>' +
      '    </g>' +
      '    <text class="mw-svg-footer-note" x="180" y="594" text-anchor="middle">端到端加密 · 局域网 → IPv6 → 自建私有中转</text>' +
      '  </svg>' +
      '</div>' +
      '<div class="mw-bridge-contracts">' +
      '  <div class="mw-contract-col" data-contract="stream" data-channel="stream" tabindex="0" role="button">' +
      '    <div class="mw-contract-head"><span class="mw-dot mw-dot--blue"></span><h4>桌面全流与语音</h4></div>' +
      '    <p>全链路端到端加密与硬件编解码驱动，弱网锁定 1080p 清晰底线并原位平稳降帧；语音按住直注本机虚拟麦，松手即时还原。</p>' +
      '  </div>' +
      '  <div class="mw-contract-col" data-contract="files" data-channel="files" tabindex="0" role="button">' +
      '    <div class="mw-contract-head"><span class="mw-dot" style="background:#5c9bff"></span><h4>免开流文件与轻控</h4></div>' +
      '    <p>复用同一机主加密通道直览本机常用目录、双向传输文件与剪贴板，原位热切虚拟屏方向或立即锁屏；全程不启动视频编解码，也不新增网络端口。</p>' +
      '  </div>' +
      '  <div class="mw-contract-col" data-contract="watch" data-channel="watch" tabindex="0" role="button">' +
      '    <div class="mw-contract-head"><span class="mw-dot mw-dot--orange"></span><h4>腕上脱敏快照</h4></div>' +
      '    <p>本机预先剥离密钥、会话登录态与账号标识后生成只读摘要；手表仅在抬腕点刷时临时建链读取单文件，拒绝列举目录，拉完立即断开并零后台耗电。</p>' +
      '  </div>' +
      '</div>' +
      '<div class="mw-relay-section">' +
      '  <div class="mw-relay-copy">' +
      '    <h3 class="mw-relay-title">默认关闭公共中转 · 单容器自建 rc-relay</h3>' +
      '    <p class="mw-relay-desc">Meonest 与 Meonow 默认设置 <code class="mw-inline-code">public_relays = false</code>，个人桌面画面与文件绝不绕道公共中转节点。双端处于对称网络或需跨网唤醒睡眠 Mac 时，可单容器部署开源 <code class="mw-inline-code">rc-relay</code>（v1.3.3），中转服务无法解密任何端到端加密载荷。</p>' +
      '    <div class="mw-relay-meta">' +
      '      <span>放行端口：7843 TCP/UDP · 7842 UDP</span>' +
      '      <span>支持直连断路 2 秒内快切与跨网 WOL 代理</span>' +
      '    </div>' +
      '  </div>' +
      '  <div class="mw-code-shell">' +
      '    <div class="mw-code-bar">' +
      '      <span class="mw-code-tag">docker · rc-relay v1.3.3</span>' +
      '      <div class="mw-copy-group">' +
      '        <span class="mw-copied-toast" data-copied-toast aria-live="polite">已复制</span>' +
      '        <button type="button" class="mw-copy-btn" data-copy-relay data-copy-feedback="none">' +
      '          <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="9" y="9" width="13" height="13" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/></svg>' +
      '          <span>复制命令</span>' +
      '        </button>' +
      '      </div>' +
      '    </div>' +
      '    <pre class="mw-code-pre" data-copy-relay data-copy-feedback="none" title="点击复制 rc-relay Docker 启动命令">' +
      'cd remote-control\n' +
      'docker build -f apps/rc-relay/Dockerfile -t rc-relay .\n' +
      'docker run -d --name rc-relay --restart unless-stopped \\\n' +
      '  --network host \\\n' +
      '  -v rc-relay:/var/lib/rc-relay \\\n' +
      '  rc-relay\n' +
      '<span class="mw-code-comment"># 查看初始 rcr1… 中转码，或进入交互式终端管理面板</span>\n' +
      'docker logs rc-relay\n' +
      'docker exec -it rc-relay ui' +
      '</pre>' +
      '  </div>' +
      '</div>';

    var filterBtns = root.querySelectorAll('[data-bridge-filter]');
    var svgEls = root.querySelectorAll('[data-bridge-svg]');
    var contractCols = root.querySelectorAll('[data-contract]');
    var copiedToast = root.querySelector('[data-copied-toast]');
    var copyToastTimer = 0;

    function setFilter(next) {
      activeFilter = next;
      svgEls.forEach(function (svg) {
        svg.setAttribute('data-focus', next);
      });
      filterBtns.forEach(function (btn) {
        btn.setAttribute('aria-pressed', String(btn.getAttribute('data-bridge-filter') === next));
      });
      contractCols.forEach(function (col) {
        var ch = col.getAttribute('data-contract');
        var isFocus = next !== 'all' && ch === next;
        var isDim = next !== 'all' && ch !== next;
        col.classList.toggle('is-focus', isFocus);
        col.classList.toggle('is-dim', isDim);
      });
    }

    function showCopiedFeedback() {
      copiedToast.classList.add('is-visible');
      clearTimeout(copyToastTimer);
      copyToastTimer = setTimeout(function () {
        copiedToast.classList.remove('is-visible');
      }, 2000);
    }

    function copyRelayCommand(triggerEl) {
      if (typeof window.meonCopyText === 'function') {
        try {
          window.meonCopyText(RELAY_DOCKER_CMD, triggerEl);
          showCopiedFeedback();
          return;
        } catch (_err) {
          /* fall back to built-in clipboard copy */
        }
      }

      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard
          .writeText(RELAY_DOCKER_CMD)
          .then(showCopiedFeedback)
          .catch(function () {
            fallbackCopy(RELAY_DOCKER_CMD);
            showCopiedFeedback();
          });
      } else {
        fallbackCopy(RELAY_DOCKER_CMD);
        showCopiedFeedback();
      }
    }

    function fallbackCopy(text) {
      var ta = document.createElement('textarea');
      ta.value = text;
      ta.setAttribute('readonly', '');
      ta.style.position = 'fixed';
      ta.style.opacity = '0';
      document.body.appendChild(ta);
      ta.select();
      try {
        document.execCommand('copy');
      } catch (_err) {
        /* ignore copy error in restricted environments */
      }
      document.body.removeChild(ta);
    }

    root.addEventListener('click', function (ev) {
      var fBtn = ev.target.closest('[data-bridge-filter]');
      if (fBtn) {
        setFilter(fBtn.getAttribute('data-bridge-filter'));
        return;
      }

      var chEl = ev.target.closest('[data-channel]');
      if (chEl) {
        var ch = chEl.getAttribute('data-channel');
        setFilter(activeFilter === ch ? 'all' : ch);
        return;
      }

      var copyTrigger = ev.target.closest('[data-copy-relay]');
      if (copyTrigger) {
        copyRelayCommand(copyTrigger);
      }
    });

    root.addEventListener('keydown', function (ev) {
      if (ev.key !== 'Enter' && ev.key !== ' ') return;
      var chEl = ev.target.closest('[data-channel]');
      if (chEl) {
        ev.preventDefault();
        var ch = chEl.getAttribute('data-channel');
        setFilter(activeFilter === ch ? 'all' : ch);
      }
    });

    setFilter('all');
  }

  /* ========================================================================
     Bootstrap on DOMContentLoaded (or immediately if already ready)
     ======================================================================== */
  function boot() {
    mountMeonowTiles();
    mountMeonumWatch();
    mountBridgeArch();
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', boot);
  } else {
    boot();
  }
})();
