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
      title: 'AI 任务实时追踪与内联审批',
      summary: '双轨发现后台多任务，就地放行或拒绝命令并同步待确认摘要。',
    },
    {
      index: 1,
      title: '18 工具 AI 额度账本与热力图',
      summary: '诚实区分 6 家深度原生采集与 12 家进程识别，脱敏原子导出给全家族。',
    },
    {
      index: 2,
      title: '4 层行动邮件分拣',
      summary: '验证码、待拍板与发票在 Mac 桌前消化，刻意止步桌面。',
    },
    {
      index: 3,
      title: '点阵硬件与 AI 后台进程监控',
      summary: '4pt 点阵直读硬件与 APFS 卷，按会话回收孤立进程。',
    },
    {
      index: 4,
      title: '无头远控宿主、虚拟屏与电源守护',
      summary: '原位热切虚拟屏比例并守住防窥与电源红线，让手机与手表保持轻盈。',
    },
  ];

  /* --------------------------------------------------------------------------
     Clipboard helper (prefers window.meonCopyText from js/core.js)
     -------------------------------------------------------------------------- */
  async function copyText(text, triggerEl) {
    if (typeof window.meonCopyText === 'function') {
      try {
        await window.meonCopyText(text, triggerEl);
        return true;
      } catch (_) {
        // fall through to local copy fallback
      }
    }
    try {
      if (navigator.clipboard && navigator.clipboard.writeText) {
        await navigator.clipboard.writeText(text);
        return true;
      }
    } catch (_) {
      // fall through to textarea fallback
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
     Segmented control sliding thumb helper
     -------------------------------------------------------------------------- */
  function initSegmented(segEl, onSelect) {
    const buttons = Array.from(segEl.querySelectorAll('.mn-seg-btn'));
    const thumb = segEl.querySelector('.mn-seg-thumb');
    if (!buttons.length || !thumb) return { sync: () => {} };

    let activeIndex = Math.max(
      0,
      buttons.findIndex((b) => b.getAttribute('aria-selected') === 'true')
    );

    function positionThumb(idx) {
      const target = buttons[idx];
      if (!target) return;
      const offset = target.offsetLeft - 3;
      const width = target.offsetWidth;
      thumb.style.width = `${width}px`;
      thumb.style.transform = `translateX(${offset}px)`;
    }

    function activate(idx, emit) {
      activeIndex = idx;
      buttons.forEach((btn, i) => {
        const isCurrent = i === idx;
        btn.setAttribute('aria-selected', String(isCurrent));
        btn.classList.toggle('is-active', isCurrent);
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
      const ro = new ResizeObserver(sync);
      ro.observe(segEl);
    } else {
      window.addEventListener('resize', sync);
    }

    return { activate, sync };
  }

  /* --------------------------------------------------------------------------
     Tile 1: AI Task Live Tracking & Inline Approval
     -------------------------------------------------------------------------- */
  function buildTile1() {
    const section = document.createElement('section');
    section.className = 'cp-tile mn-tile';
    section.dataset.tileIndex = '0';
    section.setAttribute('aria-label', TILE_META_CATALOG[0].title);

    section.innerHTML = `
      <header class="mn-head">
        <div class="mn-head-left">
          <span class="mn-dot mn-dot--orange mn-dot--pulse" data-t1-dot></span>
          <h3 class="mn-title">AI 任务实时追踪与内联审批</h3>
        </div>
        <span class="mn-status-pill mn-status-pill--warn" data-t1-count aria-live="polite">2 进行中 · 1 待确认</span>
      </header>

      <div class="mn-approval-card" data-state="pending" data-t1-card>
        <div class="mn-approval-pending">
          <div class="mn-approval-top">
            <span class="mn-approval-agent">
              <span class="mn-dot mn-dot--orange"></span>
              <span>Codex · 请求执行本地构建</span>
            </span>
            <span class="mn-approval-tag">挂起等待确认</span>
          </div>
          <div class="mn-cmd-chip">./Scripts/build_and_run.sh --verify</div>
          <div class="mn-approval-actions">
            <button type="button" class="mn-btn mn-btn--primary" data-t1-action="allow">允许</button>
            <button type="button" class="mn-btn" data-t1-action="session">本会话</button>
            <button type="button" class="mn-btn mn-btn--ghost" data-t1-action="reject">拒绝</button>
          </div>
        </div>
        <div class="mn-approval-resolved" aria-live="polite">
          <div class="mn-resolved-lead">
            <span class="mn-resolved-icon" data-t1-res-icon>✓</span>
            <div class="mn-resolved-copy">
              <span class="mn-resolved-title" data-t1-res-title>已放行</span>
              <span class="mn-resolved-sub" data-t1-res-sub>结果已回写本机通道，终端构建进程已唤醒</span>
            </div>
          </div>
          <button type="button" class="mn-link-btn" data-t1-replay>重演</button>
        </div>
      </div>

      <div class="mn-task-list">
        <div class="mn-task-item">
          <div class="mn-task-main">
            <div class="mn-task-info">
              <span class="mn-agent-badge">Antigravity</span>
              <span class="mn-task-name">重构跨端脱敏快照导出器</span>
            </div>
            <span class="mn-tok-rate">
              <span class="mn-dot mn-dot--blue mn-dot--pulse"></span>
              <span data-t1-rate="0">74 tok/s</span>
            </span>
          </div>
          <div class="mn-subagent">
            <span class="mn-subagent-label">
              <span class="mn-tree-glyph">└</span>
              <span>子代理 · 校验敏感字段剥离边界</span>
            </span>
            <span class="mn-mono" data-t1-rate="1">31 tok/s</span>
          </div>
        </div>
        <div class="mn-task-item">
          <div class="mn-task-main">
            <div class="mn-task-info">
              <span class="mn-agent-badge mn-agent-badge--neutral">Claude Code</span>
              <span class="mn-task-name">补齐断线重连与冷却防抖单测</span>
            </div>
            <span class="mn-tok-rate">
              <span class="mn-dot mn-dot--blue mn-dot--pulse"></span>
              <span data-t1-rate="2">48 tok/s</span>
            </span>
          </div>
        </div>
      </div>

      <div class="tile-meta">
        <p>只读本地会话库与主动 Unix Socket Hook 双轨发现，卡点原地确认即唤醒终端。</p>
        <p>活跃进度与待确认摘要同步至 Meonow 与 Meonum，液态玻璃仅作低打扰余光反馈。</p>
      </div>
    `;

    const card = section.querySelector('[data-t1-card]');
    const dot = section.querySelector('[data-t1-dot]');
    const countPill = section.querySelector('[data-t1-count]');
    const resIcon = section.querySelector('[data-t1-res-icon]');
    const resTitle = section.querySelector('[data-t1-res-title]');
    const resSub = section.querySelector('[data-t1-res-sub]');
    const replayBtn = section.querySelector('[data-t1-replay]');

    const decisions = {
      allow: {
        state: 'approved',
        icon: '✓',
        title: '已放行本次命令',
        sub: './Scripts/build_and_run.sh --verify 已唤醒继续执行',
        count: '3 进行中 · 0 待确认',
        pillClass: 'mn-status-pill mn-status-pill--ok',
      },
      session: {
        state: 'approved',
        icon: '✓',
        title: '已放行（本会话同类构建）',
        sub: '本次会话后续验证命令将自动通过，无需重复打断',
        count: '3 进行中 · 0 待确认',
        pillClass: 'mn-status-pill mn-status-pill--ok',
      },
      reject: {
        state: 'rejected',
        icon: '×',
        title: '已拒绝执行',
        sub: '拒绝回执已送回终端进程，工作区保持原状',
        count: '2 进行中 · 0 待确认',
        pillClass: 'mn-status-pill',
      },
    };

    section.querySelectorAll('[data-t1-action]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const key = btn.getAttribute('data-t1-action');
        const cfg = decisions[key];
        if (!cfg) return;
        card.dataset.state = cfg.state;
        resIcon.textContent = cfg.icon;
        resTitle.textContent = cfg.title;
        resSub.textContent = cfg.sub;
        countPill.textContent = cfg.count;
        countPill.className = cfg.pillClass;
        dot.className =
          cfg.state === 'approved'
            ? 'mn-dot mn-dot--blue mn-dot--pulse'
            : 'mn-dot mn-dot--blue';
      });
    });

    replayBtn.addEventListener('click', () => {
      card.dataset.state = 'pending';
      countPill.textContent = '2 进行中 · 1 待确认';
      countPill.className = 'mn-status-pill mn-status-pill--warn';
      dot.className = 'mn-dot mn-dot--orange mn-dot--pulse';
    });

    // Subtle live tok/s rhythm (pauses under reduced-motion or hidden tab)
    const rateEls = Array.from(section.querySelectorAll('[data-t1-rate]'));
    const rateSeeds = [
      [74, 79, 71, 83, 76],
      [31, 35, 29, 34, 32],
      [48, 52, 44, 51, 47],
    ];
    let step = 0;
    if (!REDUCED_MOTION()) {
      window.setInterval(() => {
        if (document.hidden) return;
        step = (step + 1) % 5;
        rateEls.forEach((el, idx) => {
          const val = rateSeeds[idx][step];
          el.textContent = `${val} tok/s`;
        });
      }, 2400);
    }

    return section;
  }

  /* --------------------------------------------------------------------------
     Tile 2: 18-Tool AI Quota Ledger & 98-Day Interactive Heatmap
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
    // Deterministic realistic 98-day intensity pattern (14 weeks x 7 days)
    const today = new Date();
    const days = [];
    for (let i = 0; i < 98; i++) {
      const daysAgo = 97 - i;
      const d = new Date(today.getFullYear(), today.getMonth(), today.getDate() - daysAgo);
      const dow = d.getDay();
      const isWeekend = dow === 0 || dow === 6;
      const wave =
        Math.sin(i * 0.43) * 0.5 +
        Math.cos(i * 0.19 + 1.1) * 0.35 +
        ((i * 17) % 11) / 22;

      let level;
      if (daysAgo === 0) {
        level = 3;
      } else if (isWeekend && wave < 0.25) {
        level = 0;
      } else if (wave < -0.18) {
        level = 0;
      } else if (wave < 0.22) {
        level = 1;
      } else if (wave < 0.62) {
        level = 2;
      } else if (wave < 0.94) {
        level = 3;
      } else {
        level = 4;
      }

      const tokenKMap = [0, 190, 460, 820, 1480];
      const jitter = ((i * 37 + 13) % 19) * 14.3;
      let tokK = level === 0 ? 0 : Math.round((tokenKMap[level] + jitter) * 10) / 10;
      let primaryTool = tools[(i * 5 + (level * 3)) % tools.length];

      // Weight recent active days toward Antigravity / Codex / Claude Code
      if (daysAgo < 35 && level > 0) {
        primaryTool = tools[(i + level) % 3];
      }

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
    const deepTools = [
      'Antigravity',
      'Codex',
      'Claude Code',
      'OpenCode',
      'DeepSeek Harness',
      'Gemini CLI',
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
          <span class="mn-dot mn-dot--blue"></span>
          <h3 class="mn-title">18 工具 AI 额度账本与 98 天热力图</h3>
        </div>
        <span class="mn-status-pill mn-status-pill--blue">全家族真相源</span>
      </header>

      <div class="mn-kpi-grid">
        <div class="mn-kpi-cell">
          <span class="mn-kpi-label">今日消耗</span>
          <span class="mn-kpi-val">652.3K tok</span>
        </div>
        <div class="mn-kpi-cell">
          <span class="mn-kpi-label">30 天累计</span>
          <span class="mn-kpi-val">36.6M</span>
        </div>
        <div class="mn-kpi-cell">
          <span class="mn-kpi-label">30 天估算</span>
          <span class="mn-kpi-val">$12.60</span>
        </div>
      </div>

      <div class="mn-quota-tracks">
        <div class="mn-quota-group">
          <div class="mn-quota-row-top">
            <span class="mn-quota-name">Antigravity <span class="mn-quota-sub">· Gemini 池</span></span>
            <span class="mn-quota-pace mn-quota-pace--ok">周节奏 结余 +24%</span>
          </div>
          <div class="mn-bars-dual">
            <div class="mn-bar-item">
              <div class="mn-bar-meta"><span>5h 窗口</span><strong>81%</strong></div>
              <div class="mn-bar-track"><div class="mn-bar-fill" style="width: 81%"></div></div>
            </div>
            <div class="mn-bar-item">
              <div class="mn-bar-meta"><span>周限余量</span><strong>51%</strong></div>
              <div class="mn-bar-track"><div class="mn-bar-fill mn-bar-fill--soft" style="width: 51%"></div></div>
            </div>
          </div>
        </div>

        <div class="mn-quota-group">
          <div class="mn-quota-row-top">
            <span class="mn-quota-name">Codex <span class="mn-quota-sub">· 官方实时窗口</span></span>
            <span class="mn-quota-pace mn-quota-pace--warn">周限 88% · 接近阈值</span>
          </div>
          <div class="mn-bar-track"><div class="mn-bar-fill mn-bar-fill--orange" style="width: 88%"></div></div>
        </div>
      </div>

      <div class="mn-heatmap-box">
        <div class="mn-heatmap-head">
          <span>近 98 天 Token 活跃分布（14×7）</span>
          <span class="mn-heatmap-legend" aria-hidden="true">
            <span>低</span>
            <i class="mn-legend-sw" style="background: var(--mn-heat-0)"></i>
            <i class="mn-legend-sw" style="background: var(--mn-heat-1)"></i>
            <i class="mn-legend-sw" style="background: var(--mn-heat-2)"></i>
            <i class="mn-legend-sw" style="background: var(--mn-heat-3)"></i>
            <i class="mn-legend-sw" style="background: var(--mn-heat-4)"></i>
            <span>高</span>
          </span>
        </div>
        <div class="mn-heatmap-grid" role="grid" aria-label="98 天 Token 活动热力图" data-t2-grid></div>
        <div class="mn-hm-readout" aria-live="polite" data-t2-readout>
          <span data-t2-date>今天 · 652.3K tok</span>
          <span class="mn-hm-tool" data-t2-tool>主力 Antigravity</span>
        </div>
      </div>

      <div class="mn-drawer-wrap">
        <button type="button" class="mn-pill-toggle" aria-expanded="false" data-t2-toggle>
          <span data-t2-toggle-label>展开 18 工具真实采集分层</span>
          <svg class="mn-pill-chevron" viewBox="0 0 12 12" fill="none" aria-hidden="true">
            <path d="M2.5 4.25L6 7.75L9.5 4.25" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>
          </svg>
        </button>

        <div class="mn-tier-drawer" data-t2-drawer>
          <div class="mn-tier-drawer-inner">
            <div class="mn-tier-content">
              <div class="mn-tier-group">
                <div class="mn-tier-title">
                  <span>深度原生采集</span>
                  <span class="mn-mono">6 家</span>
                </div>
                <div class="mn-tool-chips">
                  ${deepTools.map((t) => `<span class="mn-tool-chip">${t}</span>`).join('')}
                </div>
                <div class="mn-tier-note">读取本地会话账本或官方额度接口，聚合实时窗口、Token 用量与 98 天分布。</div>
              </div>
              <div class="mn-tier-group">
                <div class="mn-tier-title">
                  <span>本机进程与 Hook 识别</span>
                  <span class="mn-mono">12 家</span>
                </div>
                <div class="mn-tool-chips">
                  ${passiveTools.map((t) => `<span class="mn-tool-chip mn-tool-chip--passive">${t}</span>`).join('')}
                </div>
                <div class="mn-tier-note">仅做本机安装、运行进程检测与状态上报，绝不臆造云端剩余百分比。</div>
              </div>
            </div>
          </div>
        </div>
      </div>

      <div class="tile-meta">
        <p>状态变化经防抖原子脱敏导出（仅本机 0600、零凭据），单向喂给手机与手表端。</p>
        <p>诚实区分 6 家深度原生采集与 12 家进程识别，所有密钥与原始账本始终留在 Mac。</p>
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

    function setSelectedVisual(idx) {
      cellNodes.forEach((c, i) => c.classList.toggle('is-selected', i === idx));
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

      cell.addEventListener('mouseenter', () => {
        renderReadout(day);
      });
      cell.addEventListener('focus', () => {
        renderReadout(day);
      });
      cell.addEventListener('click', () => {
        pinnedIdx = idx;
        setSelectedVisual(idx);
        renderReadout(day);
      });

      cellNodes.push(cell);
      frag.appendChild(cell);
    });
    gridEl.appendChild(frag);

    gridEl.addEventListener('mouseleave', () => {
      renderReadout(heatmapDays[pinnedIdx]);
    });

    renderReadout(heatmapDays[pinnedIdx]);

    const toggleBtn = section.querySelector('[data-t2-toggle]');
    const toggleLabel = section.querySelector('[data-t2-toggle-label]');
    const drawerEl = section.querySelector('[data-t2-drawer]');

    toggleBtn.addEventListener('click', () => {
      const open = !drawerEl.classList.contains('is-open');
      drawerEl.classList.toggle('is-open', open);
      toggleBtn.setAttribute('aria-expanded', String(open));
      toggleLabel.textContent = open
        ? '收起 18 工具真实采集分层'
        : '展开 18 工具真实采集分层';
    });

    return section;
  }

  /* --------------------------------------------------------------------------
     Tile 3: 4-Layer Action Mail Triage (Deliberately Stops at Mac Boundary)
     -------------------------------------------------------------------------- */
  function buildTile3() {
    const section = document.createElement('section');
    section.className = 'cp-tile mn-tile';
    section.dataset.tileIndex = '2';
    section.setAttribute('aria-label', TILE_META_CATALOG[2].title);

    section.innerHTML = `
      <header class="mn-head">
        <div class="mn-head-left">
          <span class="mn-dot mn-dot--blue"></span>
          <h3 class="mn-title">4 层行动邮件分拣</h3>
        </div>
        <span class="mn-status-pill">仅停在 Mac 边界</span>
      </header>

      <div class="mn-mail-stack">
        <!-- 1. Instant Layer -->
        <div class="mn-mail-row">
          <div class="mn-mail-live">
            <div class="mn-mail-lead">
              <span class="mn-tier-pill mn-tier-pill--instant">瞬时</span>
              <div class="mn-mail-body">
                <div class="mn-mail-title">
                  <span>Acme Cloud</span>
                  <span class="mn-otp-code">482916</span>
                </div>
                <span class="mn-mail-sub">一次性登录验证码 · 10 分钟内有效</span>
              </div>
            </div>
            <button type="button" class="mn-btn mn-btn--sm" data-copy-feedback="none" data-t3-copy>复制</button>
          </div>
        </div>

        <!-- 2. Decision Layer -->
        <div class="mn-mail-row" data-t3-decision-row>
          <div class="mn-mail-live">
            <div class="mn-mail-lead">
              <span class="mn-tier-pill mn-tier-pill--decision">决策</span>
              <div class="mn-mail-body">
                <div class="mn-mail-title">Figma · Design_System_v3</div>
                <span class="mn-mail-sub">评论提及：确认日间玻璃卡片对比度与间距</span>
              </div>
            </div>
            <button type="button" class="mn-check-btn" title="归档该决策" aria-label="归档 Figma Design_System_v3" data-t3-archive>✓</button>
          </div>
          <div class="mn-mail-archived-msg" aria-live="polite">
            <span>✓ 已归档 Figma · Design_System_v3</span>
            <button type="button" class="mn-link-btn" data-t3-undo-archive>撤销</button>
          </div>
        </div>

        <!-- 3. Vault / Invoice Layer -->
        <div class="mn-mail-row" data-t3-invoice-row>
          <div class="mn-mail-live">
            <div class="mn-mail-lead">
              <span class="mn-tier-pill mn-tier-pill--vault">收纳匣</span>
              <div class="mn-mail-body">
                <div class="mn-mail-title">待存电子发票 2 张 · <span class="mn-mono">¥268.00</span></div>
                <span class="mn-mail-sub" data-t3-invoice-sub>自动按月份与抬头重命名导出</span>
              </div>
            </div>
            <button type="button" class="mn-btn mn-btn--sm mn-btn--primary" data-t3-save-pdf>全部存 PDF</button>
          </div>
          <div class="mn-mail-archived-msg" aria-live="polite">
            <span class="mn-invoice-done">✓ 已归档至 Downloads/Invoices</span>
            <button type="button" class="mn-link-btn" data-t3-reset-pdf>重演</button>
          </div>
        </div>

        <!-- 4. Silent Layer -->
        <div class="mn-mail-silent">
          <span>已静默归档 2 封条款与收据，不计入底栏角标</span>
        </div>
      </div>

      <div class="tile-meta">
        <p>验证码、待拍板与电子发票在 Mac 桌前分层消化，应用密码仅锁在本机保险箱。</p>
        <p>遵守桥梁另一半边界律：高噪私人收件箱刻意停在桌面，绝不推送打扰手机与手表。</p>
      </div>
    `;

    const copyBtn = section.querySelector('[data-t3-copy]');
    let copyTimer = null;
    copyBtn.addEventListener('click', async () => {
      await copyText('482916', copyBtn);
      copyBtn.textContent = '已复制 ✓';
      copyBtn.classList.add('mn-btn--copied');
      window.clearTimeout(copyTimer);
      copyTimer = window.setTimeout(() => {
        copyBtn.textContent = '复制';
        copyBtn.classList.remove('mn-btn--copied');
      }, 2000);
    });

    const decisionRow = section.querySelector('[data-t3-decision-row]');
    section.querySelector('[data-t3-archive]').addEventListener('click', () => {
      decisionRow.classList.add('is-archived');
    });
    section.querySelector('[data-t3-undo-archive]').addEventListener('click', () => {
      decisionRow.classList.remove('is-archived');
    });

    const invoiceRow = section.querySelector('[data-t3-invoice-row]');
    const savePdfBtn = section.querySelector('[data-t3-save-pdf]');
    let pdfTimer = null;
    savePdfBtn.addEventListener('click', () => {
      savePdfBtn.disabled = true;
      savePdfBtn.textContent = '保存中…';
      window.clearTimeout(pdfTimer);
      pdfTimer = window.setTimeout(() => {
        invoiceRow.classList.add('is-archived');
        savePdfBtn.disabled = false;
        savePdfBtn.textContent = '全部存 PDF';
      }, 340);
    });
    section.querySelector('[data-t3-reset-pdf]').addEventListener('click', () => {
      invoiceRow.classList.remove('is-archived');
    });

    return section;
  }

  /* --------------------------------------------------------------------------
     Tile 4: 4pt Dot-Matrix LED Hardware & AI Background Process Monitor
     -------------------------------------------------------------------------- */
  function buildRingSvg(percent, label, accentColor, warmTip) {
    const cx = 64;
    const cy = 64;
    const outerCount = 28;
    const innerCount = 20;
    const outerLit = Math.round((percent / 100) * outerCount);
    const innerLit = Math.round((percent / 100) * innerCount);
    let dots = '';

    for (let i = 0; i < outerCount; i++) {
      const angle = (i / outerCount) * Math.PI * 2 - Math.PI / 2;
      const x = (cx + Math.cos(angle) * 51).toFixed(2);
      const y = (cy + Math.sin(angle) * 51).toFixed(2);
      const lit = i < outerLit;
      const isTip = warmTip && lit && i >= outerLit - 3;
      const fill = !lit
        ? 'rgba(255,255,255,0.13)'
        : isTip
          ? '#ff9338'
          : accentColor;
      dots += `<circle cx="${x}" cy="${y}" r="2.1" fill="${fill}" />`;
    }

    for (let i = 0; i < innerCount; i++) {
      const angle = (i / innerCount) * Math.PI * 2 - Math.PI / 2;
      const x = (cx + Math.cos(angle) * 42).toFixed(2);
      const y = (cy + Math.sin(angle) * 42).toFixed(2);
      const lit = i < innerLit;
      const fill = !lit ? 'rgba(255,255,255,0.085)' : accentColor;
      const opacity = lit ? '0.68' : '1';
      dots += `<circle cx="${x}" cy="${y}" r="1.9" fill="${fill}" opacity="${opacity}" />`;
    }

    return `
      <svg class="mn-ring-svg" viewBox="0 0 128 128" role="img" aria-label="${label} ${percent}%">
        ${dots}
        <text x="64" y="62" text-anchor="middle" fill="#f3f5f9" font-size="22" font-weight="600" font-family="ui-monospace, SF Mono, Menlo, monospace">${percent}%</text>
        <text x="64" y="79" text-anchor="middle" fill="#a9b1c1" font-size="11" font-weight="500">${label}</text>
      </svg>
    `;
  }

  function buildApfsDotMatrixSvg() {
    // 46 cols x 10 rows of crisp 4pt dots spanning the full LED viewport cleanly
    const cols = 46;
    const rows = 10;
    const pitch = 8.6;
    const padX = 5;
    const padY = 5;
    let dots = '';

    for (let c = 0; c < cols; c++) {
      for (let r = 0; r < rows; r++) {
        let cat = 'free';
        let fill = 'rgba(255,255,255,0.15)';
        let opacity = 0.82;

        if (c <= 3) {
          cat = 'sys';
          fill = '#cbd5e1';
          opacity = (c + r) % 3 === 0 ? 0.96 : 0.72;
        } else if (c === 4 || c === 23 || c === 28 || (c >= 24 && c <= 27 && r === 6)) {
          continue;
        } else if (c >= 5 && c <= 22) {
          cat = 'app';
          fill = (c * 3 + r) % 5 === 0 ? '#69b1ff' : '#2f7df6';
          opacity = (c + r * 2) % 4 === 0 ? 1 : 0.82;
        } else if (c >= 24 && c <= 27 && r <= 5) {
          cat = 'purge';
          fill = (c + r) % 2 === 0 ? '#ff943b' : '#e67217';
        } else if (c >= 24 && c <= 27 && r >= 7) {
          cat = 'swap';
          fill = '#f25c84';
        } else {
          cat = 'free';
          fill = 'rgba(255,255,255,0.16)';
          opacity = 0.78;
        }

        const cx = (padX + c * pitch).toFixed(1);
        const cy = (padY + r * pitch).toFixed(1);
        dots += `<rect class="mn-apfs-dot" data-cat="${cat}" x="${cx}" y="${cy}" width="4.2" height="4.2" rx="1.2" fill="${fill}" opacity="${opacity}" />`;
      }
    }

    return `
      <svg class="mn-apfs-svg" viewBox="0 0 404 94" preserveAspectRatio="xMidYMid meet" role="img" aria-label="APFS 磁盘卷 4pt 点阵分布" data-t4-apfs-svg>
        ${dots}
      </svg>
    `;
  }

  function buildTile4() {
    const section = document.createElement('section');
    section.className = 'cp-tile mn-tile';
    section.dataset.tileIndex = '3';
    section.setAttribute('aria-label', TILE_META_CATALOG[3].title);

    let orphanCleaned = false;

    section.innerHTML = `
      <header class="mn-head">
        <div class="mn-head-left">
          <span class="mn-dot mn-dot--blue"></span>
          <h3 class="mn-title">4pt 点阵硬件与 AI 后台监控</h3>
        </div>
        <span class="mn-status-pill">仅停在 Mac 边界</span>
      </header>

      <div class="mn-seg mn-hw-seg" role="tablist" aria-label="硬件监控视图切换" data-t4-seg>
        <span class="mn-seg-thumb" aria-hidden="true"></span>
        <button type="button" class="mn-seg-btn is-active" role="tab" aria-selected="true" data-value="rings">环状 · CPU/内存</button>
        <button type="button" class="mn-seg-btn" role="tab" aria-selected="false" data-value="apfs">磁贴 · APFS 存储</button>
        <button type="button" class="mn-seg-btn" role="tab" aria-selected="false" data-value="procs" data-t4-proc-tab>AI 后台 (3)</button>
      </div>

      <div class="mn-led-viewport">
        <!-- Panel 1: Rings -->
        <div class="mn-led-panel is-active" role="tabpanel" data-t4-panel="rings">
          <div class="mn-led-bezel mn-led-bezel--rings">
            <div class="mn-rings-grid">
              <div class="mn-ring-card">
                <div data-t4-cpu-ring>${buildRingSvg(24, 'CPU', '#5ca6ff', false)}</div>
                <span class="mn-ring-sub">48°C · 风扇静音停转</span>
              </div>
              <div class="mn-ring-card">
                <div data-t4-mem-ring>${buildRingSvg(68, '内存压力', '#5ca6ff', true)}</div>
                <span class="mn-ring-sub" data-t4-ring-mem-sub>可用内存 10.2 GB</span>
              </div>
            </div>
          </div>
          <div class="mn-led-footer-strip">
            <span>整机 10.1 W · <span class="mn-led-ok">凉爽</span></span>
            <span>物理网口 ↓ 8 KB/s · 排除 VPN 双算</span>
          </div>
        </div>

        <!-- Panel 2: APFS Dot Matrix -->
        <div class="mn-led-panel" role="tabpanel" data-t4-panel="apfs">
          <div class="mn-apfs-top">
            <span class="mn-apfs-big">231 GB <span>/ 460 GB 已用</span></span>
            <span class="mn-apfs-avail">含 13.2 GB 可自动回收</span>
          </div>
          <div class="mn-led-bezel mn-led-bezel--apfs">
            ${buildApfsDotMatrixSvg()}
          </div>
          <div class="mn-apfs-legend" data-t4-apfs-legend>
            <button type="button" class="mn-apfs-leg-btn" data-cat="sys"><i class="mn-apfs-swatch" style="background:#94a3b8"></i>系统 31.9G</button>
            <button type="button" class="mn-apfs-leg-btn" data-cat="app"><i class="mn-apfs-swatch" style="background:#2575fc"></i>应用 196G</button>
            <button type="button" class="mn-apfs-leg-btn" data-cat="purge"><i class="mn-apfs-swatch" style="background:#f57e20"></i>可释放 13.2G</button>
            <button type="button" class="mn-apfs-leg-btn" data-cat="swap"><i class="mn-apfs-swatch" style="background:#e54872"></i>交换 2.7G</button>
            <button type="button" class="mn-apfs-leg-btn" data-cat="free"><i class="mn-apfs-swatch mn-apfs-swatch--free"></i>空闲 217G</button>
          </div>
        </div>

        <!-- Panel 3: AI Background Processes (Daylight Liquid Glass) -->
        <div class="mn-led-panel" role="tabpanel" data-t4-panel="procs">
          <div class="mn-proc-head">
            <span>按会话归因 AI 后台子进程</span>
            <span class="mn-proc-mem" data-t4-avail-mem aria-live="polite">可用内存 10.2 GB</span>
          </div>
          <div class="mn-proc-list">
            <div class="mn-proc-row mn-proc-row--orphan" data-t4-orphan-row>
              <div class="mn-proc-info">
                <div class="mn-proc-title">
                  <span data-t4-orphan-name>node dev server</span>
                  <span class="mn-proc-size" data-t4-orphan-size>1.4 GB</span>
                </div>
                <span class="mn-proc-session" data-t4-orphan-session>归因会话：Codex · 官网交互原型（已结束 42 分钟）</span>
              </div>
              <button type="button" class="mn-led-clean-btn" data-t4-clean-btn>清理</button>
              <button type="button" class="mn-led-restore-btn" data-t4-restore-btn hidden>复原</button>
            </div>

            <div class="mn-proc-row">
              <div class="mn-proc-info">
                <div class="mn-proc-title">
                  <span>swift-build</span>
                  <span class="mn-proc-size mn-proc-size--muted">640 MB</span>
                </div>
                <span class="mn-proc-session">归因会话：Antigravity · 快照导出器测试</span>
              </div>
              <span class="mn-proc-active-tag">运行中</span>
            </div>

            <div class="mn-proc-row">
              <div class="mn-proc-info">
                <div class="mn-proc-title">
                  <span>python3 worker</span>
                  <span class="mn-proc-size mn-proc-size--muted">310 MB</span>
                </div>
                <span class="mn-proc-session">归因会话：Claude Code · 日志回归检查</span>
              </div>
              <span class="mn-proc-active-tag">运行中</span>
            </div>
          </div>
        </div>
      </div>

      <div class="tile-meta">
        <p>原生硬件传感器与 APFS 精确卷统计，在通透玻璃内以 4pt 点阵直读芯片与存储状态。</p>
        <p>失控 AI 后台子进程按会话标题精准归因并就地回收，同样止步于 Mac 桌前边界。</p>
      </div>
    `;

    const segEl = section.querySelector('[data-t4-seg]');
    const panels = Array.from(section.querySelectorAll('[data-t4-panel]'));
    initSegmented(segEl, (value) => {
      panels.forEach((p) => {
        p.classList.toggle('is-active', p.getAttribute('data-t4-panel') === value);
      });
    });

    // APFS Legend hover/click focus
    const apfsSvg = section.querySelector('[data-t4-apfs-svg]');
    const legBtns = Array.from(section.querySelectorAll('.mn-apfs-leg-btn'));
    let lockedCat = null;

    function setApfsFocus(cat) {
      if (cat) {
        apfsSvg.setAttribute('data-focus', cat);
      } else {
        apfsSvg.removeAttribute('data-focus');
      }
      legBtns.forEach((b) => b.classList.toggle('is-active', b.dataset.cat === cat));
    }

    legBtns.forEach((btn) => {
      btn.addEventListener('mouseenter', () => {
        if (!lockedCat) setApfsFocus(btn.dataset.cat);
      });
      btn.addEventListener('mouseleave', () => {
        if (!lockedCat) setApfsFocus(null);
      });
      btn.addEventListener('click', () => {
        lockedCat = lockedCat === btn.dataset.cat ? null : btn.dataset.cat;
        setApfsFocus(lockedCat);
      });
    });

    // Orphan process cleanup + live memory sync across Tab 3 & Tab 1
    const procTabBtn = section.querySelector('[data-t4-proc-tab]');
    const availMemEl = section.querySelector('[data-t4-avail-mem]');
    const orphanRow = section.querySelector('[data-t4-orphan-row]');
    const orphanName = section.querySelector('[data-t4-orphan-name]');
    const orphanSize = section.querySelector('[data-t4-orphan-size]');
    const orphanSession = section.querySelector('[data-t4-orphan-session]');
    const cleanBtn = section.querySelector('[data-t4-clean-btn]');
    const restoreBtn = section.querySelector('[data-t4-restore-btn]');
    const memRingBox = section.querySelector('[data-t4-mem-ring]');
    const ringMemSub = section.querySelector('[data-t4-ring-mem-sub]');

    function syncOrphanState() {
      if (orphanCleaned) {
        procTabBtn.textContent = 'AI 后台 (2)';
        availMemEl.textContent = '可用内存 11.6 GB (+1.4 GB)';
        availMemEl.classList.add('is-reclaimed');
        orphanRow.className = 'mn-proc-row mn-proc-row--cleaned';
        orphanName.textContent = '已温和回收 node dev server';
        orphanSize.textContent = '释放 1.4 GB';
        orphanSize.className = 'mn-proc-size mn-proc-size--reclaimed';
        orphanSession.textContent = '原会话已安全收尾，未影响其他活跃 Agent';
        cleanBtn.hidden = true;
        restoreBtn.hidden = false;
        memRingBox.innerHTML = buildRingSvg(62, '内存压力', '#5ca6ff', false);
        ringMemSub.textContent = '可用内存 11.6 GB';
      } else {
        procTabBtn.textContent = 'AI 后台 (3)';
        availMemEl.textContent = '可用内存 10.2 GB';
        availMemEl.classList.remove('is-reclaimed');
        orphanRow.className = 'mn-proc-row mn-proc-row--orphan';
        orphanName.textContent = 'node dev server';
        orphanSize.textContent = '1.4 GB';
        orphanSize.className = 'mn-proc-size';
        orphanSession.textContent = '归因会话：Codex · 官网交互原型（已结束 42 分钟）';
        cleanBtn.hidden = false;
        restoreBtn.hidden = true;
        memRingBox.innerHTML = buildRingSvg(68, '内存压力', '#5ca6ff', true);
        ringMemSub.textContent = '可用内存 10.2 GB';
      }
    }

    cleanBtn.addEventListener('click', () => {
      orphanCleaned = true;
      syncOrphanState();
    });

    restoreBtn.addEventListener('click', () => {
      orphanCleaned = false;
      syncOrphanState();
    });

    return section;
  }

  /* --------------------------------------------------------------------------
     Tile 5: Headless Remote Host, Virtual Display Hot-Switch & Power Guard
     -------------------------------------------------------------------------- */
  function buildTile5() {
    const section = document.createElement('section');
    section.className = 'cp-tile mn-tile';
    section.dataset.tileIndex = '4';
    section.setAttribute('aria-label', TILE_META_CATALOG[4].title);

    const displayModes = {
      landscape: {
        res: '2560×1440 HiDPI · 60Hz',
        receipt: '已原位热切 16:9 虚拟屏，适配平板与桌面接管',
      },
      portrait: {
        res: '1290×2796 HiDPI · 60Hz',
        receipt: '已原位热切 9:16 竖屏比例，适配手机单手浏览',
      },
      native: {
        res: '3024×1964 原生内建屏',
        receipt: '已释放临时虚拟屏，恢复 MacBook 原生排布',
      },
    };

    section.innerHTML = `
      <header class="mn-head">
        <div class="mn-head-left">
          <span class="mn-dot mn-dot--green"></span>
          <h3 class="mn-title">无头远控宿主、虚拟屏热切与电源守护</h3>
        </div>
        <span class="mn-status-pill mn-status-pill--ok">宿主运行中</span>
      </header>

      <!-- Group 1: Virtual Display Hot-Switch -->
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

      <!-- Group 2: Monocle Control Center Switches -->
      <div class="mn-cc-list">
        <div class="mn-cc-row">
          <div class="mn-cc-text">
            <span class="mn-cc-label" id="mn-lbl-curtain">外接屏空闲自动防窥黑幕</span>
            <span class="mn-cc-sub" data-t5-curtain-sub>已开启 · 离席空闲自动覆盖安全黑幕</span>
          </div>
          <button type="button" class="mn-switch" role="switch" aria-checked="true" aria-labelledby="mn-lbl-curtain" data-t5-switch="curtain">
            <span class="mn-switch-knob"></span>
          </button>
        </div>

        <div class="mn-cc-row">
          <div class="mn-cc-text">
            <span class="mn-cc-label" id="mn-lbl-online">插电保持在线</span>
            <span class="mn-cc-sub" data-t5-online-sub>已开启 · 锁屏不断网，随时响应手机连接</span>
          </div>
          <button type="button" class="mn-switch" role="switch" aria-checked="true" aria-labelledby="mn-lbl-online" data-t5-switch="online">
            <span class="mn-switch-knob"></span>
          </button>
        </div>

        <div class="mn-cc-row">
          <div class="mn-cc-text">
            <span class="mn-cc-label">合盖防休眠（仅手动授权）</span>
            <span class="mn-cc-sub" data-t5-clamshell-sub>绝不自动改写全局休眠，防止合盖过热</span>
          </div>
          <button type="button" class="mn-manual-pill" data-t5-clamshell-btn>仅手动授权</button>
        </div>
      </div>

      <!-- Group 3: Connected Bridge Devices & Connection Code -->
      <div class="mn-bridge-box">
        <div class="mn-bridge-devices">
          <div class="mn-device-row">
            <span class="mn-device-lead">
              <span class="mn-dot mn-dot--green"></span>
              <span class="mn-device-name">Meonow</span>
              <span class="mn-device-lat">局域网 2ms</span>
            </span>
            <span class="mn-device-tag">端到端加密</span>
          </div>
          <div class="mn-device-row">
            <span class="mn-device-lead">
              <span class="mn-dot mn-dot--blue"></span>
              <span class="mn-device-name">Meonum</span>
              <span class="mn-device-lat">只读快照</span>
            </span>
            <span class="mn-device-tag">按需直拉 · 即连即断</span>
          </div>
        </div>

        <div class="mn-code-strip">
          <span class="mn-code-left">
            <span class="mn-code-label">连接码</span>
            <span class="mn-code-val">rc1q9x7…r5t6y2u1</span>
          </span>
          <button type="button" class="mn-btn mn-btn--sm" data-copy-feedback="none" data-t5-copy-code>复制</button>
        </div>
      </div>

      <div class="tile-meta">
        <p>所有重算力、虚拟屏热切、真实锁屏直出与文件网关统一下沉在 Mac 桌面宿主内。</p>
        <p>正因桌前重柱扛下了全部系统级重担，下方的 Meonow 与 Meonum 才得以轻盈运行。</p>
      </div>
    `;

    // Virtual display segmented switcher
    const segEl = section.querySelector('[data-t5-seg]');
    const frameEl = section.querySelector('[data-t5-frame]');
    const resEl = section.querySelector('[data-t5-res]');
    const receiptEl = section.querySelector('[data-t5-receipt]');

    initSegmented(segEl, (mode) => {
      const cfg = displayModes[mode];
      if (!cfg) return;
      frameEl.dataset.mode = mode;
      resEl.textContent = cfg.res;
      receiptEl.textContent = cfg.receipt;
    });

    // Apple-blue switches
    const switchCopy = {
      curtain: {
        subEl: section.querySelector('[data-t5-curtain-sub]'),
        on: '已开启 · 离席空闲自动覆盖安全黑幕',
        off: '已关闭 · 保持外接屏常亮不遮罩',
      },
      online: {
        subEl: section.querySelector('[data-t5-online-sub]'),
        on: '已开启 · 锁屏不断网，随时响应手机连接',
        off: '已关闭 · 遵循 macOS 默认空闲休眠',
      },
    };

    section.querySelectorAll('[data-t5-switch]').forEach((sw) => {
      sw.addEventListener('click', () => {
        const key = sw.getAttribute('data-t5-switch');
        const next = sw.getAttribute('aria-checked') !== 'true';
        sw.setAttribute('aria-checked', String(next));
        const info = switchCopy[key];
        if (info && info.subEl) {
          info.subEl.textContent = next ? info.on : info.off;
        }
      });
    });

    // Clamshell safety redline pill
    const clamshellBtn = section.querySelector('[data-t5-clamshell-btn]');
    const clamshellSub = section.querySelector('[data-t5-clamshell-sub]');
    let clamshellTimer = null;
    clamshellBtn.addEventListener('click', () => {
      clamshellBtn.classList.remove('is-nudge');
      void clamshellBtn.offsetWidth;
      clamshellBtn.classList.add('is-nudge');
      clamshellSub.textContent = '电源红线：需接电时由管理员手动确认，退出应用强制询问恢复';
      clamshellSub.classList.add('is-alert');
      window.clearTimeout(clamshellTimer);
      clamshellTimer = window.setTimeout(() => {
        clamshellSub.textContent = '绝不自动改写全局休眠，防止合盖过热';
        clamshellSub.classList.remove('is-alert');
      }, 2800);
    });

    // Sanitized connection code copy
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
      }, 2000);
    });

    return section;
  }

  /* --------------------------------------------------------------------------
     Active Tile Focus Observer (dispatches meon:meonest-active-tile)
     -------------------------------------------------------------------------- */
  function setupActiveTileObserver(tiles) {
    let lastDispatched = -1;

    function dispatchActive(index) {
      if (index === lastDispatched || index < 0 || index >= TILE_META_CATALOG.length) {
        return;
      }
      lastDispatched = index;
      tiles.forEach((tile, i) => {
        tile.classList.toggle('is-tile-active', i === index);
      });
      const detail = TILE_META_CATALOG[index];
      window.dispatchEvent(
        new CustomEvent('meon:meonest-active-tile', {
          detail: {
            index: detail.index,
            title: detail.title,
            summary: detail.summary,
          },
        })
      );
    }

    function pickCenteredTile() {
      const targetY = window.innerHeight * 0.45;
      let bestIdx = 0;
      let bestDist = Infinity;

      tiles.forEach((tile, idx) => {
        const rect = tile.getBoundingClientRect();
        const mid = rect.top + rect.height * 0.5;
        const dist = Math.abs(mid - targetY);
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
            const idx = Number(entry.target.dataset.tileIndex);
            ratios.set(idx, entry.isIntersecting ? entry.intersectionRatio : 0);
          });

          let bestIdx = -1;
          let bestRatio = 0;
          ratios.forEach((ratio, idx) => {
            if (ratio > bestRatio) {
              bestRatio = ratio;
              bestIdx = idx;
            }
          });

          if (bestIdx >= 0) {
            dispatchActive(bestIdx);
          } else {
            pickCenteredTile();
          }
        },
        {
          rootMargin: '-28% 0px -38% 0px',
          threshold: [0, 0.25, 0.5, 0.75, 1],
        }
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
          if (firstRect.top < window.innerHeight && lastRect.bottom > 0) {
            pickCenteredTile();
          }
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

    const tiles = [
      buildTile1(),
      buildTile2(),
      buildTile3(),
      buildTile4(),
      buildTile5(),
    ];

    const frag = document.createDocumentFragment();
    tiles.forEach((tile) => frag.appendChild(tile));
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
