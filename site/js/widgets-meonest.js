(() => {
  'use strict';

  const MOUNT_ID = 'meonest-tiles-mount';
  const REDUCED_MOTION = () =>
    typeof window !== 'undefined' &&
    window.matchMedia &&
    window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  const TILE_META_CATALOG = [
    {
      index: 0,
      title: 'AI 任务与内联审批',
      summary: '后台跑着几个任务、卡在哪步，桌前原地就能放行。',
    },
    {
      index: 1,
      title: '18 个 AI 工具用量统计',
      summary: '6 家直读账本、12 家识别进程，脱敏同步手机手表。',
    },
    {
      index: 2,
      title: '四层行动邮件分拣',
      summary: '验证码、评论和发票在 Mac 桌前清空，不打扰手机。',
    },
    {
      index: 3,
      title: '4pt 点阵硬件与 AI 后台',
      summary: '环状、磁贴、柱阵随时切，孤立后台进程一眼收掉。',
    },
    {
      index: 4,
      title: '无头远控与虚拟屏切换',
      summary: '远控宿主、虚拟屏和防窥都在 Mac 上，手机才轻快。',
    },
  ];

  const FALLBACK_SHADERS = [
    { id: 0, key: 'smoke', label: '状态烟雾' },
    { id: 1, key: 'diamond', label: '晶钻前沿' },
    { id: 2, key: 'quantum', label: '量子噪点' },
    { id: 3, key: 'slosh', label: '液态涌浪' },
    { id: 4, key: 'honeycomb', label: '蜂巢晶格' },
    { id: 5, key: 'threads', label: '流光丝缕' },
    { id: 6, key: 'aurora', label: '极光帷幕' },
    { id: 7, key: 'matrix', label: '脉冲矩阵' },
  ];

  /* --------------------------------------------------------------------------
     Clipboard helper (integrates cleanly with window.meonCopyText)
     -------------------------------------------------------------------------- */
  async function copyText(text, triggerEl) {
    if (typeof window.meonCopyText === 'function') {
      try {
        await window.meonCopyText(text, triggerEl);
        return true;
      } catch (_) {
        // fallback below
      }
    }
    try {
      if (navigator.clipboard && navigator.clipboard.writeText) {
        await navigator.clipboard.writeText(text);
        return true;
      }
    } catch (_) {
      // fallback below
    }
    try {
      const ta = document.createElement('textarea');
      ta.value = text;
      ta.setAttribute('readonly', '');
      ta.style.position = 'fixed';
      ta.style.opacity = '0';
      document.body.appendChild(ta);
      ta.select();
      document.execCommand('copy');
      document.body.removeChild(ta);
      return true;
    } catch (_) {
      return false;
    }
  }

  /* --------------------------------------------------------------------------
     Segmented control helper
     -------------------------------------------------------------------------- */
  function initSegmented(segEl, onSelect) {
    const buttons = Array.from(segEl.querySelectorAll('.mn-seg-btn'));
    const thumb = segEl.querySelector('.mn-seg-thumb');
    if (!buttons.length || !thumb) return { activate: () => {}, sync: () => {} };

    let activeIndex = Math.max(
      0,
      buttons.findIndex((b) => b.getAttribute('aria-selected') === 'true')
    );

    function positionThumb(idx) {
      const target = buttons[idx];
      if (!target) return;
      thumb.style.width = `${target.offsetWidth}px`;
      thumb.style.transform = `translateX(${target.offsetLeft - 3}px)`;
    }

    function activate(idx, emit) {
      activeIndex = idx;
      buttons.forEach((btn, i) => {
        const current = i === idx;
        btn.setAttribute('aria-selected', String(current));
        btn.classList.toggle('is-active', current);
      });
      positionThumb(idx);
      if (emit && typeof onSelect === 'function') {
        onSelect(buttons[idx].dataset.value, idx, buttons[idx]);
      }
    }

    buttons.forEach((btn, idx) => {
      btn.addEventListener('click', () => activate(idx, true));
    });

    const sync = () => positionThumb(activeIndex);
    requestAnimationFrame(sync);

    if (typeof ResizeObserver !== 'undefined') {
      new ResizeObserver(sync).observe(segEl);
    } else {
      window.addEventListener('resize', sync);
    }

    return { activate, sync };
  }

  /* --------------------------------------------------------------------------
     Tile 1: AI Tasks (1:1 popover-ai-activity-light.png + WebGL2 Metal Shaders)
     -------------------------------------------------------------------------- */
  function buildTile1() {
    const section = document.createElement('section');
    section.className = 'cp-tile mn-tile';
    section.dataset.tileIndex = '0';
    section.setAttribute('aria-label', TILE_META_CATALOG[0].title);

    const styles =
      (window.MeonShaders && Array.isArray(window.MeonShaders.STYLES) && window.MeonShaders.STYLES) ||
      FALLBACK_SHADERS;

    let activeStyle = 0;
    let approvalState = 'pending'; // pending | allowed | session | rejected
    let activeFilter = 'all'; // all | pending

    section.innerHTML = `
      <header class="mn-head">
        <div class="mn-head-left">
          <h3 class="mn-title">AI 任务</h3>
          <span class="mn-head-sub" data-t1-summary aria-live="polite">2 思考中 · 1 待确认</span>
        </div>
        <div class="mn-seg" role="tablist" aria-label="筛选 AI 任务" data-t1-filter>
          <span class="mn-seg-thumb" aria-hidden="true"></span>
          <button type="button" class="mn-seg-btn is-active" role="tab" aria-selected="true" data-value="all">全部</button>
          <button type="button" class="mn-seg-btn" role="tab" aria-selected="false" data-value="pending">待确认</button>
        </div>
      </header>

      <div class="mn-t1-cards">
        <!-- Card 1: Waiting Approval (Codex) -->
        <article class="mn-task-card mn-task-card--waiting" data-t1-card="approval">
          <canvas class="mn-shader-bg" data-t1-shader="approval" aria-hidden="true"></canvas>
          <div class="mn-task-card-inner">
            <div class="mn-task-card-row">
              <div class="mn-orb-wrap mn-orb-wrap--waiting" data-t1-orb-wrap="approval">
                <canvas class="mn-orb-canvas" data-t1-orb="approval" aria-hidden="true"></canvas>
              </div>
              <div class="mn-task-body">
                <div class="mn-task-top">
                  <span class="mn-task-title">Codex · 请求执行本地构建</span>
                  <span class="mn-task-right">
                    <span>codex</span>
                    <span>1m</span>
                    <img class="mn-provider-icon" src="assets/providers/codex.png" alt="Codex" width="18" height="18" />
                  </span>
                </div>
                <div class="mn-task-meta">
                  <span class="mn-task-status-wrap">
                    <span class="mn-state-txt mn-state-txt--waiting" data-t1-approval-badge>待确认</span>
                    <span class="mn-task-excerpt" data-t1-approval-sub>命令已挂起，等待原地确认</span>
                  </span>
                </div>
              </div>
            </div>

            <div class="mn-t1-pending-area" data-t1-pending-area>
              <div class="mn-dark-cmd">./Scripts/build_and_run.sh --verify</div>
              <div class="mn-dark-actions" style="margin-top:8px">
                <button type="button" class="mn-dark-btn mn-dark-btn--allow" data-t1-act="allowed">允许</button>
                <button type="button" class="mn-dark-btn" data-t1-act="session">本会话</button>
                <button type="button" class="mn-dark-btn mn-dark-btn--ghost" data-t1-act="rejected">拒绝</button>
              </div>
            </div>

            <div class="mn-t1-resolved" data-t1-resolved hidden aria-live="polite">
              <span data-t1-resolved-text>✓ 已放行本次命令，终端已恢复执行</span>
              <button type="button" class="mn-dark-btn mn-dark-btn--ghost" data-t1-replay>重演</button>
            </div>
          </div>
        </article>

        <!-- Card 2: Thinking + Sub-Agent (Antigravity) -->
        <article class="mn-task-card" data-t1-card="antigravity">
          <canvas class="mn-shader-bg" data-t1-shader="antigravity" aria-hidden="true"></canvas>
          <div class="mn-task-card-inner">
            <div class="mn-task-card-row">
              <div class="mn-orb-wrap">
                <canvas class="mn-orb-canvas" data-t1-orb="antigravity" aria-hidden="true"></canvas>
              </div>
              <div class="mn-task-body">
                <div class="mn-task-top">
                  <span class="mn-task-title">梳理跨端通信协议与单测</span>
                  <span class="mn-task-right">
                    <span>gemini-2.5-pro</span>
                    <span>4m</span>
                    <img class="mn-provider-icon" src="assets/providers/antigravity.png" alt="Antigravity" width="18" height="18" />
                  </span>
                </div>
                <div class="mn-task-meta">
                  <span class="mn-task-status-wrap">
                    <span class="mn-state-txt mn-state-txt--thinking">思考中</span>
                    <span class="mn-task-excerpt">核对脱敏导出字段与断线重连测试…</span>
                  </span>
                  <span class="mn-task-speed"><span data-t1-rate="0">119</span> tok/s · 33.5M</span>
                </div>
              </div>
            </div>
            <div class="mn-subagent-bar">
              <img class="mn-provider-icon mn-provider-icon--xs" src="assets/providers/antigravity.png" alt="" width="15" height="15" />
              <span>Antigravity 子 Agent (1)</span>
              <strong>verifier</strong>
              <span class="mn-subagent-dim">(gemini-2.5-flash) 工作中 · 校验边界用例</span>
            </div>
          </div>
        </article>

        <!-- Card 3: Working (Claude Code) -->
        <article class="mn-task-card mn-task-card--working" data-t1-card="claude">
          <canvas class="mn-shader-bg" data-t1-shader="claude" aria-hidden="true"></canvas>
          <div class="mn-task-card-inner">
            <div class="mn-task-card-row">
              <div class="mn-orb-wrap mn-orb-wrap--working">
                <canvas class="mn-orb-canvas" data-t1-orb="claude" aria-hidden="true"></canvas>
              </div>
              <div class="mn-task-body">
                <div class="mn-task-top">
                  <span class="mn-task-title">重构折叠屏手势与单测</span>
                  <span class="mn-task-right">
                    <span>claude-sonnet-4</span>
                    <span>11m</span>
                    <img class="mn-provider-icon" src="assets/providers/claude.png" alt="Claude Code" width="18" height="18" />
                  </span>
                </div>
                <div class="mn-task-meta">
                  <span class="mn-task-status-wrap">
                    <span class="mn-state-txt mn-state-txt--working">工作中</span>
                    <span class="mn-task-excerpt">补齐半折触控板与底角防误触测试…</span>
                  </span>
                  <span class="mn-task-speed"><span data-t1-rate="1">48</span> tok/s · 6.3M</span>
                </div>
              </div>
            </div>
          </div>
        </article>

        <div class="mn-t1-empty" data-t1-empty hidden>
          <span>当前没有待确认的任务</span>
          <button type="button" class="mn-link-btn" data-t1-empty-replay>重演待确认任务</button>
        </div>
      </div>

      <!-- 8 Real Metal Shader Style Switcher -->
      <div class="mn-shader-bar">
        <div class="mn-shader-bar-head">
          <span>实时 Metal 进度动效（点选切换卡片背景）</span>
          <span class="mn-shader-active-name" data-t1-shader-label>${styles[0].label}</span>
        </div>
        <div class="mn-shader-grid" role="group" aria-label="切换 8 种任务进度着色器" data-t1-shader-grid>
          ${styles
            .map(
              (s, i) =>
                `<button type="button" class="mn-shader-pill${i === 0 ? ' is-active' : ''}" data-shader-id="${s.id}" aria-pressed="${i === 0 ? 'true' : 'false'}">${s.label}</button>`
            )
            .join('')}
        </div>
      </div>

      <div class="tile-meta">
        <p>本地读取会话记录并监听实时通知，AI 卡在确认命令时，原地一点就能接着跑。</p>
        <p>正在干什么、哪里卡住了，都会顺手同步给手机和手表，桌前只需余光扫一眼。</p>
      </div>
    `;

    const summaryEl = section.querySelector('[data-t1-summary]');
    const approvalCard = section.querySelector('[data-t1-card="approval"]');
    const agyCard = section.querySelector('[data-t1-card="antigravity"]');
    const claudeCard = section.querySelector('[data-t1-card="claude"]');
    const emptyEl = section.querySelector('[data-t1-empty]');
    const pendingArea = section.querySelector('[data-t1-pending-area]');
    const resolvedArea = section.querySelector('[data-t1-resolved]');
    const resolvedText = section.querySelector('[data-t1-resolved-text]');
    const approvalBadge = section.querySelector('[data-t1-approval-badge]');
    const approvalSub = section.querySelector('[data-t1-approval-sub]');
    const approvalOrbWrap = section.querySelector('[data-t1-orb-wrap="approval"]');
    const shaderLabelEl = section.querySelector('[data-t1-shader-label]');

    const shaderCtrls = {};
    const orbCtrls = {};

    function bindWebGLShaders() {
      const api = window.MeonShaders;
      if (!api) return;
      const configs = [
        { key: 'approval', state: approvalState === 'pending' ? 'waiting' : approvalState === 'rejected' ? 'completed' : 'working', front: 0.78 },
        { key: 'antigravity', state: 'thinking', front: 0.72 },
        { key: 'claude', state: 'working', front: 0.58 },
      ];
      configs.forEach(({ key, state, front }) => {
        const bgCanvas = section.querySelector(`[data-t1-shader="${key}"]`);
        const orbCanvas = section.querySelector(`[data-t1-orb="${key}"]`);
        if (bgCanvas && !shaderCtrls[key] && typeof api.mountTaskShader === 'function') {
          shaderCtrls[key] = api.mountTaskShader(bgCanvas, {
            style: activeStyle,
            state,
            front,
            fullSurface: false,
          });
        }
        if (orbCanvas && !orbCtrls[key] && typeof api.mountOrbShader === 'function') {
          orbCtrls[key] = api.mountOrbShader(orbCanvas, { state });
        }
      });
    }

    function applyFilter() {
      if (activeFilter === 'pending') {
        agyCard.hidden = true;
        claudeCard.hidden = true;
        const hasPending = approvalState === 'pending';
        approvalCard.hidden = !hasPending;
        emptyEl.hidden = hasPending;
      } else {
        approvalCard.hidden = false;
        agyCard.hidden = false;
        claudeCard.hidden = false;
        emptyEl.hidden = true;
      }
    }

    function applyApprovalState(next) {
      approvalState = next;
      if (next === 'pending') {
        summaryEl.textContent = '2 思考中 · 1 待确认';
        approvalCard.className = 'mn-task-card mn-task-card--waiting';
        approvalOrbWrap.className = 'mn-orb-wrap mn-orb-wrap--waiting';
        approvalBadge.className = 'mn-state-txt mn-state-txt--waiting';
        approvalBadge.textContent = '待确认';
        approvalSub.textContent = '命令已挂起，等待原地确认';
        pendingArea.hidden = false;
        resolvedArea.hidden = true;
        shaderCtrls.approval?.setState('waiting');
        orbCtrls.approval?.setState('waiting');
      } else if (next === 'allowed' || next === 'session') {
        summaryEl.textContent = '3 工作中 · 0 待确认';
        approvalCard.className = 'mn-task-card mn-task-card--working';
        approvalOrbWrap.className = 'mn-orb-wrap mn-orb-wrap--working';
        approvalBadge.className = 'mn-state-txt mn-state-txt--working';
        approvalBadge.textContent = '工作中';
        approvalSub.textContent =
          next === 'session' ? '本会话同类构建已自动授权' : '正在运行本地构建与校验…';
        pendingArea.hidden = true;
        resolvedArea.hidden = false;
        resolvedArea.classList.remove('mn-t1-resolved--rejected');
        resolvedText.textContent =
          next === 'session'
            ? '✓ 已放行（本会话同类构建），终端已恢复'
            : '✓ 已放行本次命令，终端进程已唤醒';
        shaderCtrls.approval?.setState('working');
        orbCtrls.approval?.setState('working');
      } else {
        summaryEl.textContent = '2 思考中 · 0 待确认';
        approvalCard.className = 'mn-task-card';
        approvalOrbWrap.className = 'mn-orb-wrap';
        approvalBadge.className = 'mn-state-txt mn-state-txt--done';
        approvalBadge.textContent = '已拒绝';
        approvalSub.textContent = '拒绝结果已回传给终端';
        pendingArea.hidden = true;
        resolvedArea.hidden = false;
        resolvedArea.classList.add('mn-t1-resolved--rejected');
        resolvedText.textContent = '× 已拒绝执行，工作区保持原样';
        shaderCtrls.approval?.setState('completed');
        orbCtrls.approval?.setState('completed');
      }
      applyFilter();
    }

    initSegmented(section.querySelector('[data-t1-filter]'), (val) => {
      activeFilter = val;
      applyFilter();
    });

    section.querySelectorAll('[data-t1-act]').forEach((btn) => {
      btn.addEventListener('click', () => applyApprovalState(btn.getAttribute('data-t1-act')));
    });

    const resetApproval = () => applyApprovalState('pending');
    section.querySelector('[data-t1-replay]').addEventListener('click', resetApproval);
    section.querySelector('[data-t1-empty-replay]').addEventListener('click', resetApproval);

    const shaderBtns = Array.from(section.querySelectorAll('[data-shader-id]'));
    shaderBtns.forEach((btn) => {
      btn.addEventListener('click', () => {
        const idx = Number(btn.getAttribute('data-shader-id'));
        activeStyle = idx;
        shaderBtns.forEach((b) => {
          const active = Number(b.getAttribute('data-shader-id')) === idx;
          b.classList.toggle('is-active', active);
          b.setAttribute('aria-pressed', String(active));
        });
        const meta = styles.find((s) => s.id === idx) || styles[0];
        shaderLabelEl.textContent = meta.label;
        Object.values(shaderCtrls).forEach((ctrl) => ctrl && ctrl.setStyle && ctrl.setStyle(idx));
      });
    });

    // Mount WebGL shaders once DOM settles (and also if meon-shaders loads right after)
    requestAnimationFrame(bindWebGLShaders);
    window.addEventListener('load', bindWebGLShaders, { once: true });

    // Gentle live tok/s tick
    const rateEls = Array.from(section.querySelectorAll('[data-t1-rate]'));
    const rateWaves = [
      [119, 124, 114, 128, 121],
      [48, 53, 45, 51, 47],
    ];
    let step = 0;
    if (!REDUCED_MOTION()) {
      window.setInterval(() => {
        if (document.hidden) return;
        step = (step + 1) % 5;
        rateEls.forEach((el, i) => {
          el.textContent = String(rateWaves[i][step]);
        });
      }, 2400);
    }

    return section;
  }

  /* --------------------------------------------------------------------------
     Tile 2: AI Quota (1:1 popover-ai-quota-light.png)
     -------------------------------------------------------------------------- */
  function generateHeatmapData() {
    const tools = [
      'Antigravity',
      'Codex',
      'Claude Code',
      'OpenCode',
      'DeepSeek Harness',
      'Gemini CLI',
    ];
    const today = new Date();
    const days = [];
    for (let i = 0; i < 98; i++) {
      const daysAgo = 97 - i;
      const d = new Date(today.getFullYear(), today.getMonth(), today.getDate() - daysAgo);
      const isRecentBurst = i >= 66;
      const hash = ((i * 29 + 7) % 19) / 19;

      let level = 0;
      if (daysAgo === 0) {
        level = 3;
      } else if (isRecentBurst) {
        if (hash < 0.24) level = 0;
        else if (hash < 0.44) level = 1;
        else if (hash < 0.64) level = 2;
        else if (hash < 0.84) level = 3;
        else level = 4;
      } else {
        if (hash < 0.72) level = 0;
        else if (hash < 0.85) level = 1;
        else if (hash < 0.94) level = 2;
        else level = 3;
      }

      const tokenKMap = [0, 185, 440, 810, 1460];
      const jitter = ((i * 31 + 11) % 17) * 14.5;
      let tokK = level === 0 ? 0 : Math.round((tokenKMap[level] + jitter) * 10) / 10;
      let primaryTool = tools[(i * 5 + level * 3) % tools.length];
      if (daysAgo < 35 && level > 0) primaryTool = tools[(i + level) % 3];
      if (daysAgo === 0) {
        tokK = 652.3;
        primaryTool = 'Antigravity';
      }

      const month = String(d.getMonth() + 1).padStart(2, '0');
      const day = String(d.getDate()).padStart(2, '0');
      const dateLabel = daysAgo === 0 ? `今天 (${month}/${day})` : `${month}月${day}日`;
      const tokText =
        tokK === 0
          ? '0 tok'
          : tokK >= 1000
            ? `${(tokK / 1000).toFixed(2)}M tok`
            : `${tokK.toFixed(1)}K tok`;

      days.push({
        index: i,
        dateLabel,
        level,
        tokText,
        tool: level === 0 ? '无活跃会话' : primaryTool,
      });
    }
    return days;
  }

  function buildTile2() {
    const section = document.createElement('section');
    section.className = 'cp-tile mn-tile';
    section.dataset.tileIndex = '1';
    section.setAttribute('aria-label', TILE_META_CATALOG[1].title);

    const heatmapDays = generateHeatmapData();
    const activeDayCount = heatmapDays.filter((d) => d.level > 0).length;

    const deepTools = [
      { name: 'Antigravity', icon: 'assets/providers/antigravity.png' },
      { name: 'Codex', icon: 'assets/providers/codex.png' },
      { name: 'Claude Code', icon: 'assets/providers/claude.png' },
      { name: 'OpenCode', icon: 'assets/providers/opencode.png' },
      { name: 'DeepSeek Harness', icon: 'assets/providers/dsh.png' },
      { name: 'Gemini CLI', icon: 'assets/providers/geminicli.png' },
    ];
    const passiveTools = [
      'Cursor',
      'Kimi Code',
      'Copilot CLI',
      'Devin Desktop',
      'Devin CLI',
      'Grok Build',
      'Qoder',
      'Orca',
      'Pi',
      'T3 Code',
      'WorkBuddy',
      'ZCode',
    ];

    section.innerHTML = `
      <header class="mn-head">
        <div class="mn-head-left">
          <h3 class="mn-title">AI 用量</h3>
          <span class="mn-head-sub">18 个工具 · 6 家深度读取</span>
        </div>
      </header>

      <div class="mn-q-kpis">
        <div class="mn-q-kpi">
          <span class="mn-q-kpi-label">今日 Tokens</span>
          <span class="mn-q-kpi-val">652.3K</span>
        </div>
        <div class="mn-q-kpi">
          <span class="mn-q-kpi-label">30 天 Tokens</span>
          <span class="mn-q-kpi-val">36.6M</span>
        </div>
        <div class="mn-q-kpi">
          <span class="mn-q-kpi-label">估算成本</span>
          <span class="mn-q-kpi-val">$12.60</span>
        </div>
      </div>

      <!-- Antigravity Provider (1:1 popover-ai-quota-light.png) -->
      <div class="mn-q-provider">
        <div class="mn-q-prov-head">
          <div class="mn-q-prov-lead">
            <img class="mn-q-prov-logo" src="assets/providers/antigravity.png" alt="Antigravity" width="20" height="20" />
            <span class="mn-q-prov-name">Antigravity</span>
            <span class="mn-q-badge">主显</span>
            <span class="mn-q-acct">本地账本已同步</span>
          </div>
        </div>

        <div class="mn-q-pool">
          <span class="mn-q-pool-label"><span class="mn-dot"></span>Gemini</span>

          <div class="mn-q-bar-block">
            <div class="mn-q-bar-meta">
              <span>5h</span>
              <span class="mn-q-bar-right"><span>1h 40m</span><strong>81%</strong></span>
            </div>
            <div class="mn-q-track">
              <div class="mn-q-fill" style="width: 81%"></div>
            </div>
          </div>

          <div class="mn-q-bar-block">
            <div class="mn-q-bar-meta">
              <span>周限</span>
              <span class="mn-q-bar-right"><span>1d 21h</span><strong>51%</strong></span>
            </div>
            <div class="mn-q-track">
              <div class="mn-q-fill" style="width: 51%"></div>
              <span class="mn-q-pace-tick" style="left: 27%" title="第 6/7 天进度游标"></span>
            </div>
          </div>

          <div class="mn-q-pace-row">
            <div class="mn-q-pace-col">
              <span>第 6/7 天</span>
              <span>后续日均 27%/天</span>
            </div>
            <div class="mn-q-pace-col mn-q-pace-col--right">
              <span class="mn-q-pace-ok">结余 +24%</span>
              <span>预计可撑至重置</span>
            </div>
          </div>
        </div>

        <div class="mn-q-pool">
          <span class="mn-q-pool-label"><span class="mn-dot mn-dot--muted"></span>Claude/GPT</span>

          <div class="mn-q-bar-block">
            <div class="mn-q-bar-meta">
              <span>5h</span>
              <span class="mn-q-bar-right"><strong>100%</strong></span>
            </div>
            <div class="mn-q-track mn-q-track--slate">
              <div class="mn-q-fill mn-q-fill--slate" style="width: 100%"></div>
            </div>
          </div>

          <div class="mn-q-bar-block">
            <div class="mn-q-bar-meta">
              <span>周限</span>
              <span class="mn-q-bar-right"><strong>100%</strong></span>
            </div>
            <div class="mn-q-track mn-q-track--slate">
              <div class="mn-q-fill mn-q-fill--slate" style="width: 100%"></div>
            </div>
          </div>

          <div class="mn-q-subfoot">
            <span>今日用量 320.0K tok</span>
            <span>近 30 天 18.4M tok</span>
          </div>
        </div>
      </div>

      <!-- Codex Compact Row -->
      <div class="mn-q-codex-row">
        <div class="mn-q-prov-lead">
          <img class="mn-q-prov-logo" src="assets/providers/codex.png" alt="Codex" width="20" height="20" />
          <span class="mn-q-prov-name">Codex</span>
          <span class="mn-q-badge mn-q-badge--plus">Plus</span>
        </div>
        <span class="mn-q-codex-stat">周限 <strong>88%</strong> · 5h <strong>100%</strong></span>
      </div>

      <!-- 14x7 Emerald Token Heatmap -->
      <div class="mn-hm-section">
        <div class="mn-hm-head">
          <span>Token 活动</span>
          <span class="mn-hm-active-days">活跃 ${activeDayCount} 天</span>
        </div>
        <div class="mn-hm-grid" role="grid" aria-label="98 天 Token 活动热力图" data-t2-grid></div>
        <div class="mn-hm-readout" aria-live="polite">
          <span data-t2-date>今天 · 652.3K tok</span>
          <span class="mn-hm-tool" data-t2-tool>主力 Antigravity</span>
        </div>
      </div>

      <div class="mn-q-footer">
        <button type="button" class="mn-btn mn-btn--sm" aria-expanded="false" data-t2-toggle>
          <span data-t2-toggle-label>展开 18 个工具清单</span>
          <svg class="mn-pill-chevron" viewBox="0 0 12 12" fill="none" aria-hidden="true">
            <path d="M2.5 4.25L6 7.75L9.5 4.25" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>
          </svg>
        </button>
        <button type="button" class="mn-btn mn-btn--sm" data-copy-feedback="none" data-t2-copy-reset>复制 /limit-reset</button>
      </div>

      <div class="mn-tier-drawer" data-t2-drawer>
        <div class="mn-tier-drawer-inner">
          <div class="mn-tier-content">
            <div class="mn-tier-group">
              <div class="mn-tier-title">
                <span>深度读取本地账本或官方额度</span>
                <span class="mn-mono">6 家</span>
              </div>
              <div class="mn-tool-chips">
                ${deepTools
                  .map(
                    (t) =>
                      `<span class="mn-tool-chip"><img src="${t.icon}" alt="" width="13" height="13" />${t.name}</span>`
                  )
                  .join('')}
              </div>
              <div class="mn-tier-note">统计今日与 30 天用量、5 小时和周限窗口及 98 天分布。</div>
            </div>
            <div class="mn-tier-group">
              <div class="mn-tier-title">
                <span>本机进程与实时状态识别</span>
                <span class="mn-mono">12 家</span>
              </div>
              <div class="mn-tool-chips">
                ${passiveTools.map((t) => `<span class="mn-tool-chip mn-tool-chip--passive">${t}</span>`).join('')}
              </div>
              <div class="mn-tier-note">只识别安装与运行状态，不抓取也不猜测云端百分比。</div>
            </div>
          </div>
        </div>
      </div>

      <div class="tile-meta">
        <p>6 家直读本地账本或官方额度接口，另外 12 家只识别进程状态，绝不瞎编云端百分比。</p>
        <p>数据更新后自动去掉密码和邮箱，仅限本机（0600）导出，单向喂给手机和手表。</p>
      </div>
    `;

    const gridEl = section.querySelector('[data-t2-grid]');
    const dateEl = section.querySelector('[data-t2-date]');
    const toolEl = section.querySelector('[data-t2-tool]');

    let pinnedIdx = 97;
    const cellNodes = [];

    function renderReadout(day) {
      dateEl.textContent = `${day.dateLabel} · ${day.tokText}`;
      toolEl.textContent = day.level === 0 ? '无活跃会话' : `主力 ${day.tool}`;
    }

    const frag = document.createDocumentFragment();
    heatmapDays.forEach((day, idx) => {
      const cell = document.createElement('button');
      cell.type = 'button';
      cell.className = 'mn-hm-cell';
      cell.dataset.level = String(day.level);
      cell.setAttribute('role', 'gridcell');
      cell.setAttribute(
        'aria-label',
        `${day.dateLabel}，消耗 ${day.tokText}，${day.level === 0 ? '无活跃会话' : `主力 ${day.tool}`}`
      );
      if (idx === pinnedIdx) cell.classList.add('is-selected');

      cell.addEventListener('mouseenter', () => renderReadout(day));
      cell.addEventListener('focus', () => renderReadout(day));
      cell.addEventListener('click', () => {
        pinnedIdx = idx;
        cellNodes.forEach((c, i) => c.classList.toggle('is-selected', i === idx));
        renderReadout(day);
      });
      cellNodes.push(cell);
      frag.appendChild(cell);
    });
    gridEl.appendChild(frag);
    gridEl.addEventListener('mouseleave', () => renderReadout(heatmapDays[pinnedIdx]));
    renderReadout(heatmapDays[pinnedIdx]);

    // 18-tool drawer toggle
    const toggleBtn = section.querySelector('[data-t2-toggle]');
    const toggleLabel = section.querySelector('[data-t2-toggle-label]');
    const drawerEl = section.querySelector('[data-t2-drawer]');
    toggleBtn.addEventListener('click', () => {
      const open = !drawerEl.classList.contains('is-open');
      drawerEl.classList.toggle('is-open', open);
      toggleBtn.setAttribute('aria-expanded', String(open));
      toggleLabel.textContent = open ? '收起 18 个工具清单' : '展开 18 个工具清单';
    });

    // Copy /limit-reset
    const resetCopyBtn = section.querySelector('[data-t2-copy-reset]');
    let resetTimer = null;
    resetCopyBtn.addEventListener('click', async () => {
      await copyText('/limit-reset', resetCopyBtn);
      resetCopyBtn.textContent = '已复制 ✓';
      resetCopyBtn.classList.add('mn-btn--copied');
      window.clearTimeout(resetTimer);
      resetTimer = window.setTimeout(() => {
        resetCopyBtn.textContent = '复制 /limit-reset';
        resetCopyBtn.classList.remove('mn-btn--copied');
      }, 1900);
    });

    return section;
  }

  /* --------------------------------------------------------------------------
     Tile 3: Action Mail (1:1 popover-action-mail-light.png, 100% Sanitized)
     -------------------------------------------------------------------------- */
  function buildTile3() {
    const section = document.createElement('section');
    section.className = 'cp-tile mn-tile';
    section.dataset.tileIndex = '2';
    section.setAttribute('aria-label', TILE_META_CATALOG[2].title);

    const pendingState = { figmaApprove: true, figmaComment: true, invoices: true, subs: true };

    section.innerHTML = `
      <header class="mn-head">
        <div class="mn-head-left">
          <h3 class="mn-title">邮件</h3>
          <span class="mn-head-sub" data-t3-count aria-live="polite">5 项待处理</span>
        </div>
        <span class="mn-status-pill">只留在 Mac 上</span>
      </header>

      <!-- Layer 1: Mint-green Instant OTP Card -->
      <div class="mn-otp-card">
        <div class="mn-otp-info">
          <span class="mn-otp-vendor">Acme Cloud</span>
          <span class="mn-otp-digits">482916</span>
        </div>
        <button type="button" class="mn-btn mn-btn--emerald" data-copy-feedback="none" data-t3-copy>
          <svg width="13" height="13" viewBox="0 0 16 16" fill="none" aria-hidden="true">
            <rect x="5" y="5" width="8.5" height="9.5" rx="1.8" stroke="currentColor" stroke-width="1.5"/>
            <path d="M3.5 10.5H3a1.5 1.5 0 0 1-1.5-1.5V3A1.5 1.5 0 0 1 3 1.5h6A1.5 1.5 0 0 1 10.5 3v.5" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/>
          </svg>
          <span data-t3-copy-txt>复制</span>
        </button>
      </div>

      <!-- Layer 2: Decisions Group -->
      <div class="mn-mail-group">
        <div class="mn-mail-row" data-t3-row="figmaApprove">
          <div class="mn-mail-live">
            <div class="mn-mail-lead">
              <span class="mn-mail-ico" aria-hidden="true">
                <svg viewBox="0 0 16 16" fill="none"><path d="M11.6 2.4a1.4 1.4 0 0 1 2 2l-6.6 6.6-2.8.8.8-2.8 6.6-6.6Z" stroke="currentColor" stroke-width="1.4" stroke-linejoin="round"/></svg>
              </span>
              <div class="mn-mail-text">
                <span class="mn-mail-kicker">Figma · Design_System_v3</span>
                <span class="mn-mail-main">Meon_Glass_Kit_v3</span>
              </div>
            </div>
            <div class="mn-mail-acts">
              <button type="button" class="mn-btn mn-btn--sm" data-t3-done="figmaApprove">去审批</button>
              <button type="button" class="mn-check-btn" aria-label="归档 Meon_Glass_Kit_v3" data-t3-done="figmaApprove">✓</button>
            </div>
          </div>
          <div class="mn-mail-archived-msg" aria-live="polite">
            <span>✓ 已处理 Figma · Design_System_v3</span>
            <button type="button" class="mn-link-btn" data-t3-undo="figmaApprove">撤销</button>
          </div>
        </div>

        <div class="mn-mail-row" data-t3-row="figmaComment">
          <div class="mn-mail-live">
            <div class="mn-mail-lead">
              <span class="mn-mail-ico" aria-hidden="true">
                <svg viewBox="0 0 16 16" fill="none"><path d="M2.5 3.5h11a1 1 0 0 1 1 1v6.2a1 1 0 0 1-1 1H6.3L3.2 14v-2.3h-.7a1 1 0 0 1-1-1V4.5a1 1 0 0 1 1-1Z" stroke="currentColor" stroke-width="1.35" stroke-linejoin="round"/></svg>
              </span>
              <div class="mn-mail-text">
                <span class="mn-mail-main">Design_System_v3</span>
                <span class="mn-mail-kicker">Alex 等 3 条设计稿评论</span>
              </div>
            </div>
            <div class="mn-mail-acts">
              <button type="button" class="mn-btn mn-btn--sm" data-t3-done="figmaComment">打开设计稿</button>
              <button type="button" class="mn-check-btn" aria-label="归档评论通知" data-t3-done="figmaComment">✓</button>
            </div>
          </div>
          <div class="mn-mail-archived-msg" aria-live="polite">
            <span>✓ 已标为已读并归档</span>
            <button type="button" class="mn-link-btn" data-t3-undo="figmaComment">撤销</button>
          </div>
        </div>
      </div>

      <!-- Layer 3: Vault (Invoices, Trips, Subscriptions) -->
      <div class="mn-mail-group">
        <div class="mn-vault-row" data-t3-invoice-wrap>
          <div class="mn-vault-bar">
            <span class="mn-vault-lead">
              <svg viewBox="0 0 16 16" fill="none" aria-hidden="true"><path d="M4 2h5.5L13 5.5V14H4V2Z" stroke="currentColor" stroke-width="1.35" stroke-linejoin="round"/><path d="M9.5 2v3.5H13" stroke="currentColor" stroke-width="1.35"/></svg>
              <span data-t3-inv-label>待存电子发票 2 张 · <span class="mn-mono">¥268.00</span></span>
            </span>
            <button type="button" class="mn-btn mn-btn--sm" data-t3-save-pdf>全部存 PDF</button>
            <button type="button" class="mn-link-btn" data-t3-reset-pdf hidden>重演</button>
          </div>
        </div>

        <div class="mn-vault-row">
          <button type="button" class="mn-vault-trip-btn" aria-expanded="false" data-t3-trip-btn>
            <span class="mn-vault-lead">
              <svg viewBox="0 0 16 16" fill="none" aria-hidden="true"><path d="M13.5 2.5 9.2 6.8 3.2 4.8 2 6l4.6 3.1-1.9 1.9-2-.3L2 11.5l2.6 1.2 1.2 2.6.8-.7-.3-2 1.9-1.9L11.3 15l1.2-1.2-2-6 4.3-4.3a.9.9 0 0 0-1.3-1Z" stroke="currentColor" stroke-width="1.2" stroke-linejoin="round"/></svg>
              <span>行程与凭证 (1)</span>
            </span>
            <svg class="mn-pill-chevron" viewBox="0 0 12 12" fill="none" aria-hidden="true"><path d="M2.5 4.25L6 7.75L9.5 4.25" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/></svg>
          </button>
          <div class="mn-vault-trip-detail" data-t3-trip-detail hidden>12 月 30 日 · 高铁往返电子行程单 PDF 已整理就绪</div>
        </div>

        <div class="mn-vault-row">
          <div class="mn-vault-bar">
            <span class="mn-vault-lead">
              <svg viewBox="0 0 16 16" fill="none" aria-hidden="true"><rect x="2" y="3.5" width="12" height="9" rx="1.5" stroke="currentColor" stroke-width="1.35"/><path d="m2.5 4.5 5.5 4 5.5-4" stroke="currentColor" stroke-width="1.35"/></svg>
              <span data-t3-subs-label>订阅与营销 (3 家)</span>
            </span>
            <button type="button" class="mn-btn mn-btn--sm" data-t3-unsub>一键退订 3 家</button>
            <button type="button" class="mn-link-btn" data-t3-reset-unsub hidden>复原</button>
          </div>
        </div>
      </div>

      <!-- Layer 4: Silent Line -->
      <div class="mn-mail-silent">
        <svg viewBox="0 0 16 16" fill="none" aria-hidden="true"><path d="M2.5 2.5 13.5 13.5M6.5 4.2A3.5 3.5 0 0 1 11.5 7.4v1.8l1.2 1.6H5.2M6.8 13a1.5 1.5 0 0 0 2.4 0" stroke="currentColor" stroke-width="1.3" stroke-linecap="round" stroke-linejoin="round"/></svg>
        <span>已自动静默 2 封条款 / 退款 / 收据通知</span>
      </div>

      <div class="tile-meta">
        <p>验证码、评论和发票在桌前分四层顺手清空，邮箱应用密码只锁在本机加密保险箱。</p>
        <p>高噪的私人收件箱刻意留在 Mac 上消化，绝不往手机和手表上推送打扰。</p>
      </div>
    `;

    const countEl = section.querySelector('[data-t3-count]');
    function refreshPendingCount() {
      const remaining =
        1 +
        (pendingState.figmaApprove ? 1 : 0) +
        (pendingState.figmaComment ? 1 : 0) +
        (pendingState.invoices ? 1 : 0) +
        (pendingState.subs ? 1 : 0);
      countEl.textContent = `${remaining} 项待处理`;
    }

    // Copy OTP
    const copyBtn = section.querySelector('[data-t3-copy]');
    const copyTxt = section.querySelector('[data-t3-copy-txt]');
    let copyTimer = null;
    copyBtn.addEventListener('click', async () => {
      await copyText('482916', copyBtn);
      copyTxt.textContent = '已复制 ✓';
      window.clearTimeout(copyTimer);
      copyTimer = window.setTimeout(() => {
        copyTxt.textContent = '复制';
      }, 1900);
    });

    // Decision rows archive & undo
    section.querySelectorAll('[data-t3-done]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const key = btn.getAttribute('data-t3-done');
        pendingState[key] = false;
        section.querySelector(`[data-t3-row="${key}"]`).classList.add('is-archived');
        refreshPendingCount();
      });
    });

    section.querySelectorAll('[data-t3-undo]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const key = btn.getAttribute('data-t3-undo');
        pendingState[key] = true;
        section.querySelector(`[data-t3-row="${key}"]`).classList.remove('is-archived');
        refreshPendingCount();
      });
    });

    // Save PDF invoices
    const invLabel = section.querySelector('[data-t3-inv-label]');
    const savePdfBtn = section.querySelector('[data-t3-save-pdf]');
    const resetPdfBtn = section.querySelector('[data-t3-reset-pdf]');
    savePdfBtn.addEventListener('click', () => {
      savePdfBtn.disabled = true;
      savePdfBtn.textContent = '保存中…';
      window.setTimeout(() => {
        pendingState.invoices = false;
        invLabel.innerHTML = '<span style="color:var(--mn-green-ink);font-weight:600">✓ 已归档至 Downloads/Invoices</span>';
        savePdfBtn.hidden = true;
        savePdfBtn.disabled = false;
        savePdfBtn.textContent = '全部存 PDF';
        resetPdfBtn.hidden = false;
        refreshPendingCount();
      }, 320);
    });
    resetPdfBtn.addEventListener('click', () => {
      pendingState.invoices = true;
      invLabel.innerHTML = '待存电子发票 2 张 · <span class="mn-mono">¥268.00</span>';
      savePdfBtn.hidden = false;
      resetPdfBtn.hidden = true;
      refreshPendingCount();
    });

    // Trip toggle
    const tripBtn = section.querySelector('[data-t3-trip-btn]');
    const tripDetail = section.querySelector('[data-t3-trip-detail]');
    tripBtn.addEventListener('click', () => {
      const open = tripDetail.hidden;
      tripDetail.hidden = !open;
      tripBtn.setAttribute('aria-expanded', String(open));
    });

    // Unsubscribe
    const subsLabel = section.querySelector('[data-t3-subs-label]');
    const unsubBtn = section.querySelector('[data-t3-unsub]');
    const resetUnsubBtn = section.querySelector('[data-t3-reset-unsub]');
    unsubBtn.addEventListener('click', () => {
      pendingState.subs = false;
      subsLabel.innerHTML = '<span style="color:var(--mn-green-ink);font-weight:600">✓ 已退订 3 家营销邮件</span>';
      unsubBtn.hidden = true;
      resetUnsubBtn.hidden = false;
      refreshPendingCount();
    });
    resetUnsubBtn.addEventListener('click', () => {
      pendingState.subs = true;
      subsLabel.textContent = '订阅与营销 (3 家)';
      unsubBtn.hidden = false;
      resetUnsubBtn.hidden = true;
      refreshPendingCount();
    });

    return section;
  }

  /* --------------------------------------------------------------------------
     Tile 4: System Monitor (1:1 MetalForge 4pt Square LED Matrix — Ring/Tiles/Cols)
     -------------------------------------------------------------------------- */
  function buildTile4() {
    const section = document.createElement('section');
    section.className = 'cp-tile mn-tile';
    section.dataset.tileIndex = '3';
    section.setAttribute('aria-label', TILE_META_CATALOG[3].title);

    let mode = 'rings'; // rings | tiles | columns
    let lens = 'mem'; // mem | storage | cpu | gpu
    let procTab = 'cpu'; // cpu | mem | ai
    let orphanCleaned = false;
    let userPickedLens = false;

    function getLensDataset(lensKey) {
      if (lensKey === 'mem') {
        const usedGb = orphanCleaned ? 10.7 : 12.1;
        const pct = orphanCleaned ? 68 : 76;
        const appGb = orphanCleaned ? 7.1 : 8.5;
        const freeGb = orphanCleaned ? 2.08 : 0.68;
        const availGb = orphanCleaned ? 5.3 : 3.9;
        return {
          pct,
          centerSub: '压力正常',
          headline: `${usedGb.toFixed(1)} GB`,
          headlineTotal: '/ 16.0 GB 已用',
          subline: `随时可用 ${availGb.toFixed(1)} GB (含高速缓存)`,
          footer: orphanCleaned
            ? '压力正常 · 已回收 1.4 GB 孤立进程内存'
            : '压力正常 · 固态硬盘虚拟交换已用 2.7 GB',
          segments: [
            { label: '运行应用', val: `${appGb.toFixed(1)} GB`, share: appGb / 16, color: '#2f82ff', kind: 'app' },
            { label: '系统常驻', val: '2.7 GB', share: 2.7 / 16, color: '#9ca3af', kind: 'sys' },
            { label: '压缩内存', val: '949 MB', share: 0.95 / 16, color: '#9353f5', kind: 'comp' },
            { label: '高速缓存', val: '3.2 GB', share: 3.2 / 16, color: '#1fb6c4', kind: 'cache' },
            { label: '空闲内存', val: freeGb >= 1 ? `${freeGb.toFixed(1)} GB` : '681 MB', share: freeGb / 16, color: '#394150', kind: 'free', isFree: true },
          ],
        };
      }
      if (lensKey === 'storage') {
        return {
          pct: 50,
          centerSub: '空间充裕',
          headline: '231 GB',
          headlineTotal: '/ 460 GB 已用',
          subline: '剩余可用 230 GB',
          footer: '含 13.2 GB 可自动回收缓存，实际最高可用 230 GB',
          segments: [
            { label: '系统', val: '31.9 GB', share: 31.9 / 460, color: '#9aa3b2', kind: 'sys' },
            { label: '应用与文件', val: '196 GB', share: 196 / 460, color: '#2f82ff', kind: 'app' },
            { label: '可释放', val: '13.2 GB', share: 13.2 / 460, color: '#f57e20', kind: 'purge' },
            { label: '交换', val: '2.7 GB', share: 2.7 / 460, color: '#ec4899', kind: 'swap' },
            { label: '空闲空间', val: '217 GB', share: 217 / 460, color: '#394150', kind: 'free', isFree: true },
          ],
        };
      }
      if (lensKey === 'cpu') {
        return {
          pct: 11,
          centerSub: '运行轻松',
          headline: '11.0%',
          headlineTotal: '总算力占用',
          subline: '6 性能核 + 2 能效核 · 空闲余量 89%',
          footer: '6 性能核 + 2 能效核 · 1·5·15 分钟平均负载 2.96 / 2.36 / 2.49',
          segments: [
            { label: '前台应用', val: '7.4%', share: 0.074, color: '#22c55e', kind: 'app' },
            { label: '系统内核', val: '3.6%', share: 0.036, color: '#f57e20', kind: 'sys' },
            { label: '空闲算力', val: '89.0%', share: 0.89, color: '#394150', kind: 'free', isFree: true },
          ],
        };
      }
      return {
        pct: 14,
        centerSub: '负载平稳',
        headline: '14.0%',
        headlineTotal: 'GPU 占用',
        subline: 'Apple M1 Pro 16 核 GPU · 45°C',
        footer: '16 核统一内存图形核心 · Metal 硬件加速正常',
        segments: [
          { label: '界面合成', val: '8.8%', share: 0.088, color: '#38bdf8', kind: 'app' },
          { label: '渲染着色', val: '5.2%', share: 0.052, color: '#a855f7', kind: 'comp' },
          { label: '空闲图形', val: '86.0%', share: 0.86, color: '#394150', kind: 'free', isFree: true },
        ],
      };
    }

    section.innerHTML = `
      <header class="mn-head">
        <div class="mn-head-left">
          <h3 class="mn-title">系统监控</h3>
          <span class="mn-head-sub">Apple M1 Pro · 运行 22 小时 42 分</span>
        </div>
        <div class="mn-seg" role="tablist" aria-label="点阵监控图表模式" data-t4-mode-seg>
          <span class="mn-seg-thumb" aria-hidden="true"></span>
          <button type="button" class="mn-seg-btn is-active" role="tab" aria-selected="true" data-value="rings">环状</button>
          <button type="button" class="mn-seg-btn" role="tab" aria-selected="false" data-value="tiles">磁贴</button>
          <button type="button" class="mn-seg-btn" role="tab" aria-selected="false" data-value="columns">柱阵</button>
        </div>
      </header>

      <!-- Core Obsidian 4pt LED Instrument Chamber (Strict Fixed Height -> Zero CLS) -->
      <div class="mn-sys-chamber">
        <div class="mn-lens-bar" role="tablist" aria-label="硬件指标透镜" data-t4-lenses>
          <button type="button" class="mn-lens-btn is-active" role="tab" aria-selected="true" data-lens="mem">内存 <span class="mn-lens-pct" data-t4-mem-pct>76%</span></button>
          <button type="button" class="mn-lens-btn" role="tab" aria-selected="false" data-lens="storage">存储 <span class="mn-lens-pct">50%</span></button>
          <button type="button" class="mn-lens-btn" role="tab" aria-selected="false" data-lens="cpu">处理器 <span class="mn-lens-pct">11%</span></button>
          <button type="button" class="mn-lens-btn" role="tab" aria-selected="false" data-lens="gpu">图形 <span class="mn-lens-pct">14%</span></button>
        </div>

        <div class="mn-sys-stage">
          <canvas class="mn-sys-canvas" data-t4-canvas aria-label="4pt 点阵 LED 实时硬件视图"></canvas>
        </div>

        <div class="mn-sys-status-bar">
          <svg viewBox="0 0 16 16" fill="none" aria-hidden="true">
            <rect x="3" y="4" width="10" height="8" rx="1.6" stroke="currentColor" stroke-width="1.3"/>
            <path d="M5.5 2v2M10.5 2v2M5.5 12v2M10.5 12v2" stroke="currentColor" stroke-width="1.2" stroke-linecap="round"/>
          </svg>
          <span data-t4-footer>压力正常 · 固态硬盘虚拟交换已用 2.7 GB</span>
        </div>
      </div>

      <!-- 2x2 Chinese Hardware Vitals (Daylight Liquid Glass) -->
      <div class="mn-vitals-grid">
        <div class="mn-vital-cell">
          <div class="mn-vital-top">
            <span class="mn-vital-label">温度与风扇</span>
            <span class="mn-vital-tag mn-vital-tag--ok">凉爽</span>
          </div>
          <span class="mn-vital-val">CPU 48°C · GPU 45°C</span>
          <span class="mn-vital-sub">风扇静音停转</span>
        </div>
        <div class="mn-vital-cell">
          <div class="mn-vital-top">
            <span class="mn-vital-label">实时网速</span>
          </div>
          <span class="mn-vital-val">↓ 8 KB/s · ↑ 0 KB/s</span>
          <span class="mn-vital-sub">网络当前空闲</span>
        </div>
        <div class="mn-vital-cell">
          <div class="mn-vital-top">
            <span class="mn-vital-label">功耗与电池</span>
            <span class="mn-vital-tag">优化充电</span>
          </div>
          <span class="mn-vital-val">整机 10.1 W · 电量 80%</span>
          <span class="mn-vital-sub">电池健康 87% · 循环 558 次</span>
        </div>
        <div class="mn-vital-cell">
          <div class="mn-vital-top">
            <span class="mn-vital-label">负载与交换</span>
            <span class="mn-vital-tag mn-vital-tag--ok">流畅</span>
          </div>
          <span class="mn-vital-val">平均负载 2.96</span>
          <span class="mn-vital-sub">虚拟交换 2.7 GB</span>
        </div>
      </div>

      <!-- 3-Tab Process List (Daylight Liquid Glass) -->
      <div class="mn-proc-section">
        <div class="mn-seg mn-proc-tabs" role="tablist" aria-label="进程视图切换" data-t4-proc-seg>
          <span class="mn-seg-thumb" aria-hidden="true"></span>
          <button type="button" class="mn-seg-btn is-active" role="tab" aria-selected="true" data-value="cpu">占 CPU</button>
          <button type="button" class="mn-seg-btn" role="tab" aria-selected="false" data-value="mem">占内存</button>
          <button type="button" class="mn-seg-btn" role="tab" aria-selected="false" data-value="ai" data-t4-ai-tab>AI 后台 (3)</button>
        </div>

        <div class="mn-proc-card" data-t4-proc-list aria-live="polite"></div>
      </div>

      <div class="tile-meta">
        <p>直读芯片温耗、内存压力与 APFS 真实占用，环状、磁贴、柱阵三种点阵图随时切着看。</p>
        <p>AI 跑完任务留下的孤立后台服务会自动反查回原会话标题，看清再一键收掉。</p>
      </div>
    `;

    const canvas = section.querySelector('[data-t4-canvas]');
    const footerEl = section.querySelector('[data-t4-footer]');
    const memPctEl = section.querySelector('[data-t4-mem-pct]');
    const lensBtns = Array.from(section.querySelectorAll('[data-lens]'));
    const aiTabBtn = section.querySelector('[data-t4-ai-tab]');
    const procListEl = section.querySelector('[data-t4-proc-list]');

    /* ---- Crisp 4pt Square LED Canvas Renderer (Ring / Tiles / Columns) ---- */
    function drawRoundRect(ctx, x, y, w, h, r) {
      ctx.beginPath();
      ctx.roundRect ? ctx.roundRect(x, y, w, h, r) : ctx.rect(x, y, w, h);
      ctx.fill();
    }

    function hexToRgb(hex) {
      const n = parseInt(hex.slice(1), 16);
      return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
    }

    function dotColor(hex, seed, isFree) {
      if (isFree) {
        const a = seed % 11 === 0 ? 0.24 : 0.12;
        return `rgba(255,255,255,${a})`;
      }
      const [r, g, b] = hexToRgb(hex);
      const boost = (seed * 37) % 13 === 0 ? 1.24 : (seed * 19) % 5 === 0 ? 0.72 : 0.96;
      const rr = Math.min(255, Math.round(r * boost + (boost > 1 ? 26 : 0)));
      const gg = Math.min(255, Math.round(g * boost + (boost > 1 ? 26 : 0)));
      const bb = Math.min(255, Math.round(b * boost + (boost > 1 ? 26 : 0)));
      return `rgb(${rr},${gg},${bb})`;
    }

    function drawRingMode(ctx, W, H, data) {
      const compact = W < 340;
      const ringSize = Math.min(H - 6, compact ? 132 : 162);
      const cx = compact ? ringSize * 0.52 + 2 : ringSize * 0.54 + 6;
      const cy = H * 0.5;
      const maxR = ringSize * 0.47;

      // 5 concentric polar rings of 4px square LED dots!
      const ringRadii = [
        maxR * 0.62,
        maxR * 0.71,
        maxR * 0.80,
        maxR * 0.89,
        maxR * 0.98,
      ];
      const angularCols = compact ? 42 : 48;
      const dotSz = compact ? 2.9 : 3.35;

      // Map angular columns to segments clockwise from 12 o'clock
      const colOwners = [];
      let cursor = 0;
      const activeSegs = data.segments.filter((s) => !s.isFree);
      const freeSeg = data.segments.find((s) => s.isFree) || { color: '#394150', isFree: true };

      // Guarantee each non-free segment gets at least 2 visible angular columns
      const totalNonFreeCols = Math.min(
        angularCols - 3,
        Math.max(activeSegs.length * 2, Math.round((data.pct / 100) * angularCols))
      );
      const sumShare = activeSegs.reduce((acc, s) => acc + s.share, 0) || 1;
      activeSegs.forEach((seg, si) => {
        const count =
          si === activeSegs.length - 1
            ? Math.max(2, totalNonFreeCols - cursor)
            : Math.max(2, Math.round((seg.share / sumShare) * totalNonFreeCols));
        for (let k = 0; k < count && cursor < angularCols; k++) {
          colOwners.push(seg);
          cursor++;
        }
      });
      while (colOwners.length < angularCols) colOwners.push(freeSeg);

      for (let col = 0; col < angularCols; col++) {
        const seg = colOwners[col];
        const angle = (col / angularCols) * Math.PI * 2 - Math.PI / 2;
        for (let ri = 0; ri < ringRadii.length; ri++) {
          const rad = ringRadii[ri];
          const px = cx + Math.cos(angle) * rad;
          const py = cy + Math.sin(angle) * rad;
          ctx.save();
          ctx.translate(px, py);
          ctx.rotate(angle + Math.PI / 2);
          ctx.fillStyle = dotColor(seg.color, col * 7 + ri * 13, seg.isFree);
          drawRoundRect(ctx, -dotSz / 2, -dotSz / 2, dotSz, dotSz, 0.8);
          ctx.restore();
        }
      }

      // Center large percentage + status text
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      ctx.fillStyle = '#ffffff';
      ctx.font = `700 ${compact ? 22 : 27}px -apple-system, BlinkMacSystemFont, "SF Pro Display", sans-serif`;
      ctx.fillText(`${data.pct}%`, cx, cy - 6);
      ctx.fillStyle = '#9aa3b5';
      ctx.font = `500 ${compact ? 10.5 : 11.5}px -apple-system, BlinkMacSystemFont, "PingFang SC", sans-serif`;
      ctx.fillText(data.centerSub, cx, cy + 14);

      // Right-hand breakdown column (exact layout of popover-sys-monitor-light.png)
      const rightX = cx + maxR + (compact ? 14 : 22);
      const rightW = W - rightX - 4;
      if (rightW < 95) return;

      ctx.textAlign = 'left';
      ctx.textBaseline = 'alphabetic';
      ctx.fillStyle = '#ffffff';
      ctx.font = `700 ${compact ? 17 : 20}px -apple-system, BlinkMacSystemFont, "SF Pro Display", sans-serif`;
      const headW = ctx.measureText(data.headline).width;
      ctx.fillText(data.headline, rightX, 24);

      ctx.fillStyle = '#9aa3b5';
      ctx.font = `400 ${compact ? 10.5 : 11.5}px -apple-system, BlinkMacSystemFont, "PingFang SC", sans-serif`;
      ctx.fillText(` ${data.headlineTotal}`, rightX + headW + 2, 24);
      ctx.fillText(data.subline, rightX, 41);

      const startY = 62;
      const rowStep = Math.min(23, (H - startY - 6) / data.segments.length);
      data.segments.forEach((seg, idx) => {
        const y = startY + idx * rowStep;
        if (seg.isFree) {
          ctx.strokeStyle = '#7b8496';
          ctx.lineWidth = 1.1;
          ctx.beginPath();
          ctx.roundRect ? ctx.roundRect(rightX, y - 8, 7.5, 7.5, 2) : ctx.rect(rightX, y - 8, 7.5, 7.5);
          ctx.stroke();
        } else {
          ctx.fillStyle = seg.color;
          drawRoundRect(ctx, rightX, y - 8, 7.5, 7.5, 2);
        }
        ctx.fillStyle = '#e5eaf2';
        ctx.font = `450 ${compact ? 11 : 12}px -apple-system, BlinkMacSystemFont, "PingFang SC", sans-serif`;
        ctx.textAlign = 'left';
        ctx.fillText(seg.label, rightX + 14, y - 0.5);

        ctx.fillStyle = '#a6afc0';
        ctx.font = `500 ${compact ? 11 : 12}px ui-monospace, SF Mono, Menlo, monospace`;
        ctx.textAlign = 'right';
        ctx.fillText(seg.val, W - 4, y - 0.5);
      });
    }

    function drawTilesMode(ctx, W, H, data) {
      const compact = W < 340;
      // Top headline
      ctx.textAlign = 'left';
      ctx.textBaseline = 'alphabetic';
      ctx.fillStyle = '#ffffff';
      ctx.font = `700 ${compact ? 16 : 19}px -apple-system, BlinkMacSystemFont, "SF Pro Display", sans-serif`;
      const hw = ctx.measureText(data.headline).width;
      ctx.fillText(data.headline, 2, 18);
      ctx.fillStyle = '#9aa3b5';
      ctx.font = `400 ${compact ? 10.5 : 11.5}px -apple-system, BlinkMacSystemFont, "PingFang SC", sans-serif`;
      ctx.fillText(` ${data.headlineTotal}  ·  ${data.subline}`, 2 + hw + 4, 18);

      // Partitioned 4pt LED treemap grid (1:1 popover-sys-monitor-tiles.png)
      const gridTop = 26;
      const legendH = compact ? 36 : 34;
      const gridH = H - gridTop - legendH - 6;
      const pitch = compact ? 5.6 : 6.2;
      const dotSz = compact ? 3.2 : 3.6;
      const totalCols = Math.max(24, Math.floor((W - 4) / pitch));
      const totalRows = Math.max(9, Math.floor(gridH / pitch));
      const startX = Math.floor((W - totalCols * pitch) / 2);

      // Compute authentic block regions
      const segs = data.segments;
      let blocks = [];
      if (lens === 'storage') {
        const cSys = Math.max(3, Math.round(totalCols * 0.08));
        const cApp = Math.max(12, Math.round(totalCols * 0.39));
        const cMid = Math.max(4, Math.round(totalCols * 0.09));
        const cFreeStart = cSys + 1 + cApp + 1 + cMid + 1;
        const rSplit = Math.round(totalRows * 0.56);
        blocks = [
          { seg: segs[0], c0: 0, c1: cSys - 1, r0: 0, r1: totalRows - 1 },
          { seg: segs[1], c0: cSys + 1, c1: cSys + cApp, r0: 0, r1: totalRows - 1, badge: '应用与文件', badgeVal: '196 GB' },
          { seg: segs[2], c0: cSys + cApp + 2, c1: cSys + cApp + 1 + cMid, r0: 0, r1: rSplit - 1 },
          { seg: segs[3], c0: cSys + cApp + 2, c1: cSys + cApp + 1 + cMid, r0: rSplit + 1, r1: totalRows - 1 },
          { seg: segs[4], c0: cFreeStart, c1: totalCols - 1, r0: 0, r1: totalRows - 1, subtleLabel: '纯空闲空间', subtleVal: '217 GB' },
        ];
      } else {
        // Generic proportional horizontal blocks for mem / cpu / gpu
        let colCursor = 0;
        const usableCols = totalCols - (segs.length - 1);
        const totalShare = segs.reduce((a, s) => a + s.share, 0) || 1;
        segs.forEach((seg, idx) => {
          const span =
            idx === segs.length - 1
              ? Math.max(3, totalCols - colCursor)
              : Math.max(3, Math.round((seg.share / totalShare) * usableCols));
          const c1 = Math.min(totalCols - 1, colCursor + span - 1);
          blocks.push({
            seg,
            c0: colCursor,
            c1,
            r0: 0,
            r1: totalRows - 1,
            badge: idx === 0 && span >= 10 ? seg.label : null,
            badgeVal: idx === 0 && span >= 10 ? seg.val : null,
            subtleLabel: seg.isFree && span >= 10 ? seg.label : null,
            subtleVal: seg.isFree && span >= 10 ? seg.val : null,
          });
          colCursor = c1 + 2;
        });
      }

      blocks.forEach((b, bi) => {
        if (b.c0 > b.c1 || b.r0 > b.r1) return;
        for (let c = b.c0; c <= b.c1; c++) {
          for (let r = b.r0; r <= b.r1; r++) {
            const x = startX + c * pitch;
            const y = gridTop + r * pitch;
            const onBorder = c === b.c0 || c === b.c1 || r === b.r0 || r === b.r1;
            if (b.seg.isFree) {
              ctx.fillStyle = onBorder ? 'rgba(255,255,255,0.16)' : dotColor(b.seg.color, c * 11 + r * 7, true);
              drawRoundRect(ctx, x, y, dotSz * 0.65, dotSz * 0.65, 0.5);
            } else {
              ctx.fillStyle = dotColor(b.seg.color, c * 13 + r * 17 + bi * 5, false);
              drawRoundRect(ctx, x, y, dotSz, dotSz, 0.8);
            }
          }
        }
        if (b.badge) {
          const bx = startX + b.c0 * pitch + 5;
          const by = gridTop + b.r0 * pitch + 5;
          ctx.fillStyle = 'rgba(13, 16, 24, 0.78)';
          drawRoundRect(ctx, bx, by, compact ? 74 : 84, 34, 6);
          ctx.fillStyle = '#ffffff';
          ctx.font = `600 ${compact ? 10 : 11}px -apple-system, BlinkMacSystemFont, "PingFang SC", sans-serif`;
          ctx.fillText(b.badge, bx + 6, by + 14);
          ctx.fillStyle = '#cbd5e1';
          ctx.font = `500 ${compact ? 10 : 10.5}px ui-monospace, SF Mono, Menlo, monospace`;
          ctx.fillText(b.badgeVal, bx + 6, by + 27);
        }
        if (b.subtleLabel) {
          const bx = startX + b.c0 * pitch + 8;
          const by = gridTop + b.r0 * pitch + 16;
          ctx.fillStyle = '#9aa3b5';
          ctx.font = `500 ${compact ? 10 : 11}px -apple-system, BlinkMacSystemFont, "PingFang SC", sans-serif`;
          ctx.fillText(b.subtleLabel, bx, by);
          ctx.fillStyle = '#747d8f';
          ctx.font = `500 ${compact ? 10 : 10.5}px ui-monospace, SF Mono, Menlo, monospace`;
          ctx.fillText(b.subtleVal, bx, by + 13);
        }
      });

      // Bottom 2-row-safe legend (never clipped!)
      let lx = 2;
      let ly = H - 20;
      ctx.font = `450 ${compact ? 10 : 10.5}px -apple-system, BlinkMacSystemFont, "PingFang SC", sans-serif`;
      segs.forEach((seg) => {
        const txt = `${seg.label} ${seg.val}`;
        const tw = ctx.measureText(txt).width + 18;
        if (lx + tw > W - 2 && ly < H - 8) {
          lx = 2;
          ly = H - 5;
        }
        if (seg.isFree) {
          ctx.strokeStyle = '#8b95a7';
          ctx.lineWidth = 1;
          ctx.strokeRect(lx, ly - 7.5, 6.8, 6.8);
        } else {
          ctx.fillStyle = seg.color;
          drawRoundRect(ctx, lx, ly - 7.5, 6.8, 6.8, 1.8);
        }
        ctx.fillStyle = '#cbd3e1';
        ctx.fillText(txt, lx + 10.5, ly - 1);
        lx += tw;
      });
    }

    function drawColumnsMode(ctx, W, H, data) {
      const compact = W < 340;
      // Top headline
      ctx.textAlign = 'left';
      ctx.textBaseline = 'alphabetic';
      ctx.fillStyle = '#ffffff';
      ctx.font = `700 ${compact ? 16 : 19}px -apple-system, BlinkMacSystemFont, "SF Pro Display", sans-serif`;
      const hw = ctx.measureText(data.headline).width;
      ctx.fillText(data.headline, 2, 18);
      ctx.fillStyle = '#9aa3b5';
      ctx.font = `400 ${compact ? 10.5 : 11.5}px -apple-system, BlinkMacSystemFont, "PingFang SC", sans-serif`;
      ctx.fillText(` ${data.headlineTotal}  ·  ${data.subline}`, 2 + hw + 4, 18);

      // 5 (or N) side-by-side independent vertical LED equalizer dot columns (1:1 popover-sys-monitor-columns.png)
      const segs = data.segments;
      const count = segs.length;
      const topY = 30;
      const labelH = 38;
      const colH = H - topY - labelH;
      const slotW = W / count;
      const dotCols = compact ? 7 : 8;
      const dotRows = 14;
      const pitchX = Math.min(6.4, (slotW - 14) / dotCols);
      const pitchY = colH / dotRows;
      const dotSz = Math.min(3.6, pitchX * 0.64, pitchY * 0.64);
      const binW = dotCols * pitchX;

      segs.forEach((seg, si) => {
        const binX = Math.round(si * slotW + (slotW - binW) / 2);
        const litRows = seg.isFree
          ? 0
          : Math.max(1, Math.min(dotRows, Math.round(seg.share * dotRows * 1.95)));

        if (seg.isFree) {
          ctx.save();
          ctx.setLineDash([2.5, 2.5]);
          ctx.strokeStyle = 'rgba(255,255,255,0.22)';
          ctx.lineWidth = 1;
          ctx.strokeRect(binX - 2, topY - 2, binW + 2, colH + 2);
          ctx.restore();
        }

        for (let r = 0; r < dotRows; r++) {
          const rowFromBottom = dotRows - 1 - r;
          const isLit = !seg.isFree && rowFromBottom < litRows;
          for (let c = 0; c < dotCols; c++) {
            const x = binX + c * pitchX;
            const y = topY + r * pitchY;
            if (isLit) {
              ctx.fillStyle = dotColor(seg.color, si * 29 + r * 11 + c * 7, false);
              drawRoundRect(ctx, x, y, dotSz, dotSz, 0.7);
            } else {
              ctx.fillStyle = dotColor('#394150', si * 17 + r * 13 + c * 5, true);
              drawRoundRect(ctx, x + dotSz * 0.18, y + dotSz * 0.18, dotSz * 0.62, dotSz * 0.62, 0.5);
            }
          }
        }

        // Category color dot + name + value beneath each column
        const centerX = binX + binW / 2;
        ctx.fillStyle = seg.isFree ? '#7b8496' : seg.color;
        drawRoundRect(ctx, centerX - 3.5, topY + colH + 7, 7, 7, 2);

        ctx.textAlign = 'center';
        ctx.fillStyle = '#e5eaf2';
        ctx.font = `500 ${compact ? 10 : 11}px -apple-system, BlinkMacSystemFont, "PingFang SC", sans-serif`;
        ctx.fillText(seg.label, centerX, topY + colH + 25);

        ctx.fillStyle = '#9aa3b5';
        ctx.font = `500 ${compact ? 9.5 : 10.5}px ui-monospace, SF Mono, Menlo, monospace`;
        ctx.fillText(seg.val, centerX, topY + colH + 37);
      });
    }

    function renderLedCanvas() {
      const rect = canvas.getBoundingClientRect();
      if (!rect.width || !rect.height) return;
      const dpr = Math.min(window.devicePixelRatio || 1, 2);
      const cw = Math.round(rect.width * dpr);
      const ch = Math.round(rect.height * dpr);
      if (canvas.width !== cw || canvas.height !== ch) {
        canvas.width = cw;
        canvas.height = ch;
      }
      const ctx = canvas.getContext('2d');
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      ctx.clearRect(0, 0, rect.width, rect.height);

      const data = getLensDataset(lens);
      footerEl.textContent = data.footer;
      memPctEl.textContent = `${orphanCleaned ? 68 : 76}%`;

      if (mode === 'rings') drawRingMode(ctx, rect.width, rect.height, data);
      else if (mode === 'tiles') drawTilesMode(ctx, rect.width, rect.height, data);
      else drawColumnsMode(ctx, rect.width, rect.height, data);
    }

    function selectLens(nextLens, isUser) {
      lens = nextLens;
      if (isUser) userPickedLens = true;
      lensBtns.forEach((b) => {
        const active = b.dataset.lens === lens;
        b.classList.toggle('is-active', active);
        b.setAttribute('aria-selected', String(active));
      });
      renderLedCanvas();
    }

    lensBtns.forEach((b) => b.addEventListener('click', () => selectLens(b.dataset.lens, true)));

    initSegmented(section.querySelector('[data-t4-mode-seg]'), (val) => {
      mode = val;
      // Showcase authentic APFS treemap / 5-column views immediately when exploring tiles/columns
      if (!userPickedLens && (val === 'tiles' || val === 'columns')) {
        selectLens('storage', false);
      } else if (!userPickedLens && val === 'rings') {
        selectLens('mem', false);
      } else {
        renderLedCanvas();
      }
    });

    /* ---- 3-Tab Process List (占 CPU / 占内存 / AI 后台) ---- */
    function renderProcessList() {
      aiTabBtn.textContent = orphanCleaned ? 'AI 后台 (2)' : 'AI 后台 (3)';

      if (procTab === 'cpu') {
        procListEl.innerHTML = `
          <div class="mn-proc-row">
            <div class="mn-proc-info">
              <div class="mn-proc-name-line"><span class="mn-proc-name">Meonest</span><span class="mn-sys-tag">系统</span></div>
              <span class="mn-proc-detail">CPU 6.2% · GPU 1.8% · 内存 142 MB</span>
            </div>
            <span class="mn-proc-live-tag">常驻</span>
          </div>
          <div class="mn-proc-row">
            <div class="mn-proc-info">
              <div class="mn-proc-name-line"><span class="mn-proc-name">Antigravity</span></div>
              <span class="mn-proc-detail">CPU 16.7% · GPU 8.1% · 内存 2.7 GB</span>
            </div>
            <span class="mn-proc-live-tag">活跃</span>
          </div>
          <div class="mn-proc-row">
            <div class="mn-proc-info">
              <div class="mn-proc-name-line"><span class="mn-proc-name">sys-monitor</span><span class="mn-sys-tag">系统</span></div>
              <span class="mn-proc-detail">CPU 0.8% · 内存 16 MB</span>
            </div>
            <span class="mn-proc-live-tag">原生助手</span>
          </div>
        `;
        return;
      }

      if (procTab === 'mem') {
        procListEl.innerHTML = `
          <div class="mn-proc-row">
            <div class="mn-proc-info">
              <div class="mn-proc-name-line"><span class="mn-proc-name">Antigravity</span></div>
              <span class="mn-proc-detail">内存 2.7 GB · CPU 16.7%</span>
            </div>
            <span class="mn-proc-live-tag">活跃</span>
          </div>
          <div class="mn-proc-row${orphanCleaned ? ' mn-proc-row--cleaned' : ''}">
            <div class="mn-proc-info">
              <div class="mn-proc-name-line"><span class="mn-proc-name">${orphanCleaned ? '已清理 node dev server' : 'node dev server'}</span></div>
              <span class="mn-proc-detail">${orphanCleaned ? '已释放 1.4 GB 内存' : '内存 1.4 GB · CPU 0.1% · 孤立后台'}</span>
            </div>
            ${
              orphanCleaned
                ? '<button type="button" class="mn-link-btn" data-t4-restore>复原</button>'
                : '<button type="button" class="mn-kill-btn" data-t4-kill>强退</button>'
            }
          </div>
          <div class="mn-proc-row">
            <div class="mn-proc-info">
              <div class="mn-proc-name-line"><span class="mn-proc-name">Figma</span></div>
              <span class="mn-proc-detail">内存 1.1 GB · CPU 2.4%</span>
            </div>
            <span class="mn-proc-live-tag">运行中</span>
          </div>
        `;
      } else {
        procListEl.innerHTML = `
          <div class="mn-proc-row${orphanCleaned ? ' mn-proc-row--cleaned' : ''}">
            <div class="mn-proc-info">
              <div class="mn-proc-name-line"><span class="mn-proc-name">${orphanCleaned ? '已温和清理 node dev server' : '官网交互原型构建服务'}</span></div>
              <span class="mn-proc-detail">${orphanCleaned ? '已释放 1.4 GB 内存，未影响其他活跃会话' : 'node dev server · 内存 1.4 GB · 原会话已结束 42 分钟'}</span>
            </div>
            ${
              orphanCleaned
                ? '<button type="button" class="mn-link-btn" data-t4-restore>复原</button>'
                : '<button type="button" class="mn-kill-btn" data-t4-kill>强退</button>'
            }
          </div>
          <div class="mn-proc-row">
            <div class="mn-proc-info">
              <div class="mn-proc-name-line"><span class="mn-proc-name">跨端快照导出器单测</span></div>
              <span class="mn-proc-detail">swift-build · CPU 4.2% · 内存 640 MB</span>
            </div>
            <span class="mn-proc-live-tag">运行中</span>
          </div>
          <div class="mn-proc-row">
            <div class="mn-proc-info">
              <div class="mn-proc-name-line"><span class="mn-proc-name">日志去重回归检查</span></div>
              <span class="mn-proc-detail">python3 · CPU 1.1% · 内存 310 MB</span>
            </div>
            <span class="mn-proc-live-tag">运行中</span>
          </div>
        `;
      }

      const killBtn = procListEl.querySelector('[data-t4-kill]');
      if (killBtn) {
        killBtn.addEventListener('click', () => {
          orphanCleaned = true;
          renderProcessList();
          renderLedCanvas();
        });
      }
      const restoreBtn = procListEl.querySelector('[data-t4-restore]');
      if (restoreBtn) {
        restoreBtn.addEventListener('click', () => {
          orphanCleaned = false;
          renderProcessList();
          renderLedCanvas();
        });
      }
    }

    initSegmented(section.querySelector('[data-t4-proc-seg]'), (val) => {
      procTab = val;
      renderProcessList();
    });

    renderProcessList();
    requestAnimationFrame(renderLedCanvas);
    if (typeof ResizeObserver !== 'undefined') {
      new ResizeObserver(renderLedCanvas).observe(canvas);
    } else {
      window.addEventListener('resize', renderLedCanvas);
    }

    return section;
  }

  /* --------------------------------------------------------------------------
     Tile 5: Remote Suite (1:1 popover-remote-suite-light.png)
     -------------------------------------------------------------------------- */
  function buildTile5() {
    const section = document.createElement('section');
    section.className = 'cp-tile mn-tile';
    section.dataset.tileIndex = '4';
    section.setAttribute('aria-label', TILE_META_CATALOG[4].title);

    const displayModes = {
      landscape: {
        res: '2560×1440 HiDPI · 60Hz',
        receipt: '已切到 16:9 虚拟屏，适配平板和横屏桌面',
      },
      portrait: {
        res: '1290×2796 HiDPI · 60Hz',
        receipt: '已切到 9:16 竖屏比例，适配手机单手浏览',
      },
      native: {
        res: '3024×1964 原生内建屏',
        receipt: '已收回临时虚拟屏，恢复 Mac 原生显示',
      },
    };

    section.innerHTML = `
      <header class="mn-head">
        <div class="mn-head-left">
          <h3 class="mn-title">远控</h3>
          <span class="mn-head-sub">Meon MacBook Pro · 插电防休眠</span>
        </div>
        <span class="mn-status-pill mn-status-pill--ok">宿主在线</span>
      </header>

      <div class="mn-rm-section-label">
        <span>我的设备</span>
        <span class="mn-mono" data-t5-online-count>2/3 在线</span>
      </div>

      <div class="mn-rm-devices">
        <div class="mn-rm-row">
          <div class="mn-rm-lead">
            <span class="mn-rm-ico" aria-hidden="true">
              <svg viewBox="0 0 16 16" fill="none"><rect x="4.5" y="1.8" width="7" height="12.4" rx="1.6" stroke="currentColor" stroke-width="1.35"/><path d="M7 11.8h2" stroke="currentColor" stroke-width="1.3" stroke-linecap="round"/></svg>
            </span>
            <div class="mn-rm-info">
              <div class="mn-rm-name-line">
                <span class="mn-rm-name">Meonow</span>
                <span class="mn-rm-trust">免确认</span>
              </div>
              <span class="mn-rm-state"><span class="mn-dot mn-dot--green"></span>局域网直连 2ms</span>
            </div>
          </div>
          <span class="mn-rm-tag">端到端加密</span>
        </div>

        <div class="mn-rm-row">
          <div class="mn-rm-lead">
            <span class="mn-rm-ico" aria-hidden="true">
              <svg viewBox="0 0 16 16" fill="none"><rect x="2" y="2.5" width="12" height="8.5" rx="1.5" stroke="currentColor" stroke-width="1.35"/><path d="M5.5 13.5h5M8 11v2.5" stroke="currentColor" stroke-width="1.35" stroke-linecap="round"/></svg>
            </span>
            <div class="mn-rm-info">
              <div class="mn-rm-name-line">
                <span class="mn-rm-name">Studio 工作站</span>
                <span class="mn-rm-trust">免确认</span>
              </div>
              <span class="mn-rm-state"><span class="mn-dot mn-dot--green"></span>P2P 直连 9ms</span>
            </div>
          </div>
          <span class="mn-rm-tag">远控就绪</span>
        </div>

        <div class="mn-rm-row">
          <div class="mn-rm-lead">
            <span class="mn-rm-ico mn-rm-ico--off" data-t5-mini-ico aria-hidden="true">
              <svg viewBox="0 0 16 16" fill="none"><rect x="2" y="5" width="12" height="6" rx="1.8" stroke="currentColor" stroke-width="1.35"/><circle cx="11.5" cy="8" r="0.8" fill="currentColor"/></svg>
            </span>
            <div class="mn-rm-info">
              <div class="mn-rm-name-line">
                <span class="mn-rm-name">书房 Mac mini</span>
                <span class="mn-rm-trust">免确认</span>
              </div>
              <span class="mn-rm-state" data-t5-mini-state><span class="mn-dot mn-dot--muted"></span>离线</span>
            </div>
          </div>
          <button type="button" class="mn-btn mn-btn--sm" data-t5-wake>唤醒</button>
          <button type="button" class="mn-link-btn" data-t5-reset-wake hidden>重置</button>
        </div>
      </div>

      <!-- Virtual Display Hot-Switch -->
      <div class="mn-vdisp-box">
        <div class="mn-vdisp-stage">
          <div class="mn-vdisp-canvas" aria-hidden="true">
            <div class="mn-vdisp-frame" data-mode="landscape" data-t5-frame></div>
          </div>
          <div class="mn-vdisp-meta" aria-live="polite">
            <span class="mn-vdisp-res" data-t5-res>${displayModes.landscape.res}</span>
            <span class="mn-vdisp-receipt" data-t5-receipt>${displayModes.landscape.receipt}</span>
          </div>
        </div>
        <div class="mn-seg mn-vdisp-seg" role="tablist" aria-label="虚拟屏比例热切" data-t5-seg>
          <span class="mn-seg-thumb" aria-hidden="true"></span>
          <button type="button" class="mn-seg-btn is-active" role="tab" aria-selected="true" data-value="landscape">横屏</button>
          <button type="button" class="mn-seg-btn" role="tab" aria-selected="false" data-value="portrait">竖屏</button>
          <button type="button" class="mn-seg-btn" role="tab" aria-selected="false" data-value="native">还原</button>
        </div>
      </div>

      <!-- Control Center Switches -->
      <div class="mn-cc-list">
        <div class="mn-cc-row">
          <div class="mn-cc-text">
            <span class="mn-cc-label" id="mn-lbl-curtain">外接屏空闲自动防窥黑幕</span>
            <span class="mn-cc-sub" data-t5-curtain-sub>已开启 · 离开工位自动盖上防窥黑幕</span>
          </div>
          <button type="button" class="mn-switch" role="switch" aria-checked="true" aria-labelledby="mn-lbl-curtain" data-t5-switch="curtain">
            <span class="mn-switch-knob"></span>
          </button>
        </div>
        <div class="mn-cc-row">
          <div class="mn-cc-text">
            <span class="mn-cc-label" id="mn-lbl-online">插电保持在线</span>
            <span class="mn-cc-sub" data-t5-online-sub>已开启 · 锁屏不断网，随时可以连上</span>
          </div>
          <button type="button" class="mn-switch" role="switch" aria-checked="true" aria-labelledby="mn-lbl-online" data-t5-switch="online">
            <span class="mn-switch-knob"></span>
          </button>
        </div>
        <div class="mn-cc-row">
          <div class="mn-cc-text">
            <span class="mn-cc-label">合盖防休眠（仅手动授权）</span>
            <span class="mn-cc-sub" data-t5-clamshell-sub>绝不自动改写系统全局休眠，避免合盖过热</span>
          </div>
          <button type="button" class="mn-manual-pill" data-t5-clamshell-btn>仅手动授权</button>
        </div>
      </div>

      <div class="mn-code-strip">
        <span class="mn-code-left">
          <span class="mn-code-label">连接码</span>
          <span class="mn-code-val">rc1q9x7…r5t6y2u1</span>
        </span>
        <button type="button" class="mn-btn mn-btn--sm" data-copy-feedback="none" data-t5-copy-code>复制</button>
      </div>

      <div class="tile-meta">
        <p>远控守护、虚拟屏热切、真实锁屏解锁和文件网关全跑在 Mac 里，主应用关掉就自停。</p>
        <p>所有系统重活都留在桌前扛着，下面的手机和手表端才能装上就用、保持轻快。</p>
      </div>
    `;

    // Wake Mac mini interaction
    const onlineCountEl = section.querySelector('[data-t5-online-count]');
    const miniIco = section.querySelector('[data-t5-mini-ico]');
    const miniState = section.querySelector('[data-t5-mini-state]');
    const wakeBtn = section.querySelector('[data-t5-wake]');
    const resetWakeBtn = section.querySelector('[data-t5-reset-wake]');
    let wakeTimer = null;

    wakeBtn.addEventListener('click', () => {
      wakeBtn.disabled = true;
      wakeBtn.textContent = '唤醒中…';
      miniState.innerHTML = '<span class="mn-dot mn-dot--orange"></span>已发魔术包，等待上线…';
      window.clearTimeout(wakeTimer);
      wakeTimer = window.setTimeout(() => {
        miniIco.classList.remove('mn-rm-ico--off');
        miniState.innerHTML = '<span class="mn-dot mn-dot--green"></span>局域网直连 4ms';
        onlineCountEl.textContent = '3/3 在线';
        wakeBtn.hidden = true;
        wakeBtn.disabled = false;
        wakeBtn.textContent = '唤醒';
        resetWakeBtn.hidden = false;
      }, 950);
    });

    resetWakeBtn.addEventListener('click', () => {
      miniIco.classList.add('mn-rm-ico--off');
      miniState.innerHTML = '<span class="mn-dot mn-dot--muted"></span>离线';
      onlineCountEl.textContent = '2/3 在线';
      wakeBtn.hidden = false;
      resetWakeBtn.hidden = true;
    });

    // Virtual display switcher
    const frameEl = section.querySelector('[data-t5-frame]');
    const resEl = section.querySelector('[data-t5-res]');
    const receiptEl = section.querySelector('[data-t5-receipt]');
    initSegmented(section.querySelector('[data-t5-seg]'), (mode) => {
      const cfg = displayModes[mode];
      if (!cfg) return;
      frameEl.dataset.mode = mode;
      resEl.textContent = cfg.res;
      receiptEl.textContent = cfg.receipt;
    });

    // Switches
    const switchCopy = {
      curtain: {
        subEl: section.querySelector('[data-t5-curtain-sub]'),
        on: '已开启 · 离开工位自动盖上防窥黑幕',
        off: '已关闭 · 保持外接屏常亮不遮罩',
      },
      online: {
        subEl: section.querySelector('[data-t5-online-sub]'),
        on: '已开启 · 锁屏不断网，随时可以连上',
        off: '已关闭 · 按 macOS 默认规则空闲休眠',
      },
    };
    section.querySelectorAll('[data-t5-switch]').forEach((sw) => {
      sw.addEventListener('click', () => {
        const key = sw.getAttribute('data-t5-switch');
        const next = sw.getAttribute('aria-checked') !== 'true';
        sw.setAttribute('aria-checked', String(next));
        const info = switchCopy[key];
        if (info && info.subEl) info.subEl.textContent = next ? info.on : info.off;
      });
    });

    // Clamshell manual safety redline
    const clamshellBtn = section.querySelector('[data-t5-clamshell-btn]');
    const clamshellSub = section.querySelector('[data-t5-clamshell-sub]');
    let clamshellTimer = null;
    clamshellBtn.addEventListener('click', () => {
      clamshellBtn.classList.remove('is-nudge');
      void clamshellBtn.offsetWidth;
      clamshellBtn.classList.add('is-nudge');
      clamshellSub.textContent = '安全限制：只能接电时手动授权，退出应用会强制恢复';
      clamshellSub.classList.add('is-alert');
      window.clearTimeout(clamshellTimer);
      clamshellTimer = window.setTimeout(() => {
        clamshellSub.textContent = '绝不自动改写系统全局休眠，避免合盖过热';
        clamshellSub.classList.remove('is-alert');
      }, 2800);
    });

    // Copy sanitized connection code
    const copyCodeBtn = section.querySelector('[data-t5-copy-code]');
    let codeTimer = null;
    copyCodeBtn.addEventListener('click', async () => {
      await copyText('rc1q9x7…r5t6y2u1', copyCodeBtn);
      copyCodeBtn.textContent = '已复制 ✓';
      copyCodeBtn.classList.add('mn-btn--copied');
      window.clearTimeout(codeTimer);
      codeTimer = window.setTimeout(() => {
        copyCodeBtn.textContent = '复制';
        copyCodeBtn.classList.remove('mn-btn--copied');
      }, 1900);
    });

    return section;
  }

  /* --------------------------------------------------------------------------
     Active Tile Observer (dispatches meon:meonest-active-tile)
     -------------------------------------------------------------------------- */
  function setupActiveTileObserver(tiles) {
    let lastDispatched = -1;

    function dispatchActive(index) {
      if (index === lastDispatched || index < 0 || index >= TILE_META_CATALOG.length) return;
      lastDispatched = index;
      tiles.forEach((tile, i) => tile.classList.toggle('is-tile-active', i === index));
      const d = TILE_META_CATALOG[index];
      window.dispatchEvent(
        new CustomEvent('meon:meonest-active-tile', {
          detail: { index: d.index, title: d.title, summary: d.summary },
        })
      );
    }

    function pickCenteredTile() {
      const targetY = window.innerHeight * 0.45;
      let bestIdx = 0;
      let bestDist = Infinity;
      tiles.forEach((tile, idx) => {
        const r = tile.getBoundingClientRect();
        const dist = Math.abs(r.top + r.height * 0.5 - targetY);
        if (dist < bestDist) {
          bestDist = dist;
          bestIdx = idx;
        }
      });
      dispatchActive(bestIdx);
    }

    if (typeof IntersectionObserver !== 'undefined') {
      const ratios = new Map();
      const io = new IntersectionObserver(
        (entries) => {
          entries.forEach((entry) => {
            ratios.set(Number(entry.target.dataset.tileIndex), entry.isIntersecting ? entry.intersectionRatio : 0);
          });
          let bestIdx = -1;
          let bestRatio = 0;
          ratios.forEach((ratio, idx) => {
            if (ratio > bestRatio) {
              bestRatio = ratio;
              bestIdx = idx;
            }
          });
          if (bestIdx >= 0) dispatchActive(bestIdx);
          else pickCenteredTile();
        },
        { rootMargin: '-28% 0px -38% 0px', threshold: [0, 0.25, 0.5, 0.75, 1] }
      );
      tiles.forEach((tile) => io.observe(tile));
    }

    let rafPending = false;
    window.addEventListener(
      'scroll',
      () => {
        if (rafPending) return;
        rafPending = true;
        requestAnimationFrame(() => {
          rafPending = false;
          const firstRect = tiles[0].getBoundingClientRect();
          const lastRect = tiles[tiles.length - 1].getBoundingClientRect();
          if (firstRect.top < window.innerHeight && lastRect.bottom > 0) pickCenteredTile();
        });
      },
      { passive: true }
    );

    dispatchActive(0);
  }

  /* --------------------------------------------------------------------------
     Bootstrap
     -------------------------------------------------------------------------- */
  function mountMeonestTiles() {
    const mount = document.getElementById(MOUNT_ID);
    if (!mount || mount.dataset.mounted === 'true') return;
    mount.dataset.mounted = 'true';

    const tiles = [buildTile1(), buildTile2(), buildTile3(), buildTile4(), buildTile5()];
    const frag = document.createDocumentFragment();
    tiles.forEach((t) => frag.appendChild(t));
    mount.innerHTML = '';
    mount.appendChild(frag);

    setupActiveTileObserver(tiles);
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', mountMeonestTiles, { once: true });
  } else {
    mountMeonestTiles();
  }
})();
