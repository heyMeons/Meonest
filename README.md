<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./docs/assets/hero-banner-dark.png" />
    <source media="(prefers-color-scheme: light)" srcset="./docs/assets/hero-banner-light.png" />
    <img src="./docs/assets/hero-banner-dark.png" width="880" alt="Meonest · Meonow · Meonum — AI 并行时代的跨屏状态桥梁" />
  </picture>

  <h1>Meonest · Meonow · Meonum</h1>
  <p><strong>把重算力、敏感凭据与宿主控制权锚定在 Mac，让感知与操控沿端到端加密桥梁流向此刻离你最近的那块屏幕。</strong></p>

  <p>
    <a href="https://github.com/heyMeons/Meonest/releases/latest"><img src="https://img.shields.io/badge/Meonest_macOS-v1.0.0_(Apple_Silicon)-1F6BFF?style=flat-square" alt="Meonest macOS v1.0.0" /></a>
    <a href="https://github.com/heyMeons/Meonest/releases/latest"><img src="https://img.shields.io/badge/Meonow_Android-v1.3.32-FF7A1A?style=flat-square" alt="Meonow Android v1.3.32" /></a>
    <a href="https://github.com/heyMeons/Meonest/releases/latest"><img src="https://img.shields.io/badge/Meonow_iOS-0.6.0_Beta-64748B?style=flat-square" alt="Meonow iOS 0.6.0 Beta" /></a>
    <a href="https://github.com/heyMeons/Meonest/releases/latest"><img src="https://img.shields.io/badge/Meonum_Watch-v1.1.3-334155?style=flat-square" alt="Meonum Watch v1.1.3" /></a>
    <a href="./LICENSE"><img src="https://img.shields.io/badge/License-GPL--3.0_%2B_AGPL--3.0-475569?style=flat-square" alt="GPL-3.0 + AGPL-3.0" /></a>
  </p>

  <p>
    <a href="https://github.com/heyMeons/Meonest/releases/latest"><strong>⬇ 下载最新三端安装包（GitHub Releases）</strong></a>
  </p>
  <p>
    <a href="#architecture">桥梁架构</a> ·
    <a href="#meonest">Meonest 桌面</a> ·
    <a href="#meonow">Meonow 手机</a> ·
    <a href="#meonum">Meonum 手表</a> ·
    <a href="#relay">自建中转</a> ·
    <a href="#download">快速开始</a> ·
    <a href="#limits">诚实限制</a>
  </p>
</div>

---

## 为什么会有这三款产品

同时在 Mac 上跑着三五个 AI Agent（写代码、跑构建、卡在命令审批、消耗 5 小时和周限额），收件箱还不断进来登录验证码、Figma 评论和报销发票，而你本人不会一整天钉死在椅子上。你的一天自然地在三种状态间流动：

- **坐在桌前**：主屏专注写代码或做设计，靠余光判断后台 Agent 进度，就地消化审批、邮件和失控进程。
- **离开工位**：倒咖啡、通勤或躺靠时，80% 的念头只是唤醒电脑、瞄一眼卡点、传个文件或锁个屏，只有剩下 20% 才真要接管桌面。
- **双手占满**：连掏手机都嫌重，只想抬腕两秒确认主力 AI 还剩多少额度。

> **一次任务跨三屏**：桌前并行跑起 3 个 Agent，在 **Meonest** 底栏顺手批完第一条命令 → 起身倒水时抬腕看一眼 **Meonum** 确认周余量与进度 → 通勤路上收到待确认告警，用 **Meonow** 免开流把资料甩回 Mac，再半折手机进 1080p 桌面收尾。

传统工具割裂了这套连续状态：桌面监控止步于屏幕边缘，远控软件一连上来就暴力拉视频流，云端看板逼着你把 API Key 和 Cookie 交到别的设备上。Meon 家族只守两条边界律：**所有重算力、敏感凭据与宿主控制权锚定在 Mac**；同时**明确什么该跨桥流向随身屏幕，什么必须停在 Mac 就地消化**。

<table>
  <tr>
    <td width="34%" valign="top">
      <p align="center"><img src="./docs/assets/icon-meonest.png" width="52" alt="Meonest" /></p>
      <h3 align="center">Meonest · macOS</h3>
      <p align="center"><code>nest · 桌前重锚</code> · <code>v1.0.0</code></p>
      <p>桥梁中最重的那根柱子。既是桌前效率中枢，也是移动端无头远控宿主，更是手表端唯一的本地脱敏数据底座。</p>
    </td>
    <td width="33%" valign="top">
      <p align="center"><img src="./docs/assets/icon-meonow.png" width="52" alt="Meonow" /></p>
      <h3 align="center">Meonow · 移动端</h3>
      <p align="center"><code>now · 此刻延展</code> · <code>Android v1.3.32</code></p>
      <p>离席不断线的操控延展。80% 微操作走零开流轻工作台，重操作才切入全形态 1080p+ 桌面接管，同入口常驻 Web Agent。</p>
    </td>
    <td width="33%" valign="top">
      <p align="center"><img src="./docs/assets/icon-meonum.png" width="52" alt="Meonum" /></p>
      <h3 align="center">Meonum · 手表端</h3>
      <p align="center"><code>num · 腕上读数</code> · <code>v1.1.3</code></p>
      <p>抬腕即知的轻量感知末梢。只看 AI 额度与任务态势，按需直拉脱敏快照，拉完即断、零凭据落腕、零后台耗电。</p>
    </td>
  </tr>
</table>

---

<a id="architecture"></a>
## 三端架构：一条桥梁，三种重量

<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./docs/assets/bridge-architecture-dark.png" />
    <source media="(prefers-color-scheme: light)" srcset="./docs/assets/bridge-architecture-light.png" />
    <img src="./docs/assets/bridge-architecture-dark.png" width="880" alt="Meonest · Meonow · Meonum 三端连接桥梁架构图" />
  </picture>
</div>

| 通道 / 边界 | 承接端 | 底层机制 | 核心约束 |
| :--- | :--- | :--- | :--- |
| **全流桌面接管 & 语音** | `Meonest` ⇄ `Meonow` | `iroh` QUIC TLS 1.3 端到端加密；ScreenCaptureKit + VideoToolbox 硬编；高优控制流与 48kHz Opus 虚拟麦环回 | 锁定 1080p 清晰底线，弱网原位降帧不糊字 |
| **免开流文件 & 轻控** | `Meonest` ⇄ `Meonow` | 复用同一 `rc/files/1` 机主通道；虚拟动作路由 `@meonbar/action/*` 经系统通知驱动 Mac 切屏或锁屏 | 不启动视频编解码、不订阅窗口缩略图，零新增端口 |
| **只读脱敏余量快照** | `Meonest` → `Meonum` / `Meonow` | `watch-quota:` 专属只读意图；Mac 原子导出本机 `watch-ai-quota.json`（协议虚拟路径 `@meonbar/watch-quota.json`） | 仅放行单文件、拒绝列目录（403）；锁屏态安全可读，拉完即断 |
| **私密组网与免账号信任** | 全家族 | 每台设备本地生成 Ed25519 密钥（`rc1…` / `rcr1…`）；局域网 → IPv6 P2P → 自建 `rc-relay` | `Meonest` 与 `Meonow` 默认 `public_relays = false`，桌面画面与文件绝不绕道公网中转 |

---

<a id="meonest"></a>
## Meonest · macOS 桌面中枢

> **桥梁中最重的那根柱子**：把桌前工作台、移动端远控宿主、手表端本地金库合为一体。

<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./docs/assets/dock-inline-dark.png" />
    <source media="(prefers-color-scheme: light)" srcset="./docs/assets/dock-inline-light.png" />
    <img src="./docs/assets/dock-inline-dark.png" width="880" alt="Meonest 三段常驻底栏活跃态实景" />
  </picture>
</div>

Meonest 接管并扩展了 macOS 底部 Dock：中央保留运行中应用，AI 任务、AI 额度、行动邮件、系统监控、远控守护与中转站、固定文件夹、废纸篓全部统一为自由槽位，可跨中央应用区左右自由排布。原生 `NSGlassEffectView` 液态玻璃与 Metal 动态反馈仅作为低打扰载体，让常驻底栏退居背景，同时允许你用余光读取后台 AI 状态。

### 1. AI 任务实时追踪与内联审批

<div align="center">
  <img src="./docs/assets/meonest-live-toast.png" width="880" alt="Meonest AI 实时追踪与命令审批横幅" />
</div>

并行跑着多个 Antigravity、Codex 或 Claude Code 任务时，切去 Figma 或浏览器不必反复回终端盯屏。后台 Agent 跑完或卡在危险命令确认时，底栏左侧自动展开状态条并浮出审批横幅，原地点击「允许 / 拒绝 / 回复」或一键跳回对应窗口；活跃与待确认摘要同步汇入跨端快照，成为手机告警条与手表态势卡的直接源头。

- **双轨混合发现**：低频只读扫描本地会话数据库（含子 Agent 树）与日志尾部估算实时吐字速率；同时监听本地 Unix Socket（`agent-activity.sock`），收到需人工决策的事件时挂起原请求连接，点批后即时回写结果唤醒终端进程（未开启内联审批时透传回终端）。

### 2. 18 工具 AI 额度账本与全家族数据源

<table>
  <tr>
    <td width="46%" valign="middle" align="center">
      <img src="./docs/assets/meonest-ai-quota.png" width="380" alt="Meonest 多工具 AI 额度、周燃尽推演与 98 天热力图" />
    </td>
    <td width="54%" valign="top">
      <p>多订阅、多模型池混用时，底栏双环方标常驻显示主工具最紧剩余比例；点开浮层即可对比 5 小时与周限窗口、周消耗节奏预测（结余、透支或预计可撑至重置）、今日与 30 天累计 Token 及 98 天热力图。</p>
      <p>它同时是整个三端家族唯一的 AI 账本真相源：状态变动后，Meonest 自动剥离 API Key、Cookie 与邮箱域名，以仅本机可读权限（<code>0600</code>）原子落盘 <code>watch-ai-quota.json</code>，单向喂给 Meonow 工作台与 Meonum 手表，任何凭据绝不离开 Mac。</p>
      <p><strong>诚实采集分层</strong>：6 家深度读取本地 SQLite/JSONL 账本或官方额度接口；其余 12 家通过无子进程系统扫描与 Hook 识别运行状态，不抓取云端百分比。</p>
    </td>
  </tr>
</table>

<details>
<summary><strong>展开查看 18 个已注册 AI 工具的真实数据来源与审批支持</strong></summary>

| 分层 | 工具清单 | 真实数据来源与能力 |
| :--- | :--- | :--- |
| **深度原生采集（6 家）** | **Antigravity** | 只读 SQLite 会话与子 Agent + 日志尾部解析 + `agy-powertools` 双模型池（Gemini / Claude·GPT）快照与 98 天热力图 + Hook 内联审批 |
| | **Codex** | `session_index.jsonl` + 官方 `wham/usage` 实时 5h/周限/Spark 多池（180s 缓存）+ rollout JSONL + 98 天热力图 + Hook 内联审批 |
| | **Claude Code** | `~/.claude/projects/**/*.jsonl` 聚合今日 / 30 天 / 98 天 Token + Hook 任务追踪与内联审批 |
| | **OpenCode** | `~/.local/share/opencode/opencode.db` 聚合 Token 与 30 天估算美元花费 + Hook 内联审批 |
| | **DeepSeek Harness (DSH)** | `~/.dsh/bot/usage.sqlite` + 会话缓存去重聚合 Token + Hook 内联审批 |
| | **Gemini CLI** | `~/.gemini/tmp/**/session-*.json` 聚合本地 Token 用量（独立判别，不与 Antigravity 混淆） |
| **通用本机检测 + Hook（12 家）** | **Cursor、Kimi Code、Copilot CLI、Devin Desktop、Devin CLI、Grok Build、Qoder、Orca、Pi、T3 Code、WorkBuddy、ZCode** | 本机安装/运行进程检测 + Unix Socket 状态上报（其中 `Devin Desktop`、`Devin CLI` 支持内联审批，合计 **7 个**工具支持内联审批；默认启用 7 家高频工具） |

</details>

### 3. 4 层行动邮件与硬件监控：刻意停在 Mac 边界的桌前防噪

一座好桥梁不仅要定义什么流向手机和手表，更要明确**什么必须停在 Mac 边界、绝不跨桥**。桌前最频繁的打断来自验证码/评论/发票和失控 AI 后台进程——Meonest 把这两类高噪、重系统脏活就地消化在桌前，绝不把私人收件箱与 OS 进程树污染到随身端。

<table>
  <tr>
    <td width="54%" valign="top">
      <h4>4 层行动邮件分拣与历史大扫除</h4>
      <p>90% 的工作邮件不值得打开完整客户端。面板将收件箱按行动紧迫度切为四层：<strong>瞬时卡片</strong>（验证码自动复制、Magic Link 一键打开并归档）、<strong>待拍板决策流</strong>（Figma 审批与评论直跳桌面端 <code>figma://</code>、真人来信快捷回复）、<strong>收纳匣</strong>（电子发票批量存 PDF 至下载目录、订阅按发件人一键退订），以及不计入底栏角标的<strong>静默降噪层</strong>与历史大扫除。</p>
      <p>原生 TLS 直连 <code>IMAP/SMTP</code>，零延迟本地规则优先分类，可选接 OpenAI 兼容接口总结真人来信；应用专用密码锁在仅本机可读的 <code>AES-256-GCM</code> 保险箱中，规避开发重签频繁弹钥匙串授权。</p>
    </td>
    <td width="46%" valign="middle" align="center">
      <img src="./docs/assets/meonest-action-mail-clean.png" width="380" alt="Meonest 4 层行动邮件分拣面板" />
    </td>
  </tr>
</table>

<table>
  <tr>
    <td width="46%" valign="middle" align="center">
      <img src="./docs/assets/meonest-sys-monitor-sessions.png" width="370" alt="Meonest 点阵硬件监控与 AI 后台进程归因" />
    </td>
    <td width="54%" valign="top">
      <h4>原生硬件监控与 AI 后台进程归因</h4>
      <p>并行跑多个编程 Agent 后，最隐蔽的副作用是一堆遗留的 <code>node</code> / <code>python</code> 开发服务器把内存和风扇拉满——系统活动监视器里全叫同名进程，根本不敢乱杀。</p>
      <p>除了实时监测芯片温耗、风扇转速、内存压力、APFS 精确磁盘占用与 Top 进程安全强退，Meonest 独设<strong>「AI 后台」归因视图</strong>：自动把孤立后台进程反查回它所属的 Antigravity 或 Codex 会话标题，一眼看清哪条旧任务已经结束、一键精准回收。</p>
      <p>数据由独立原生 Objective-C 守护直调 <code>Apple SMC</code>、GPU 加速接口与文件系统卷统计，物理网卡单独计量避免 VPN 流量双算。</p>
    </td>
  </tr>
</table>

### 4. 内嵌无头远控宿主、虚拟屏热切与电源防窥守护

<table>
  <tr>
    <td width="54%" valign="top">
      <p>移动端能轻装上阵、手表端能拉完即断，是因为所有系统级重担全落在 Meonest：主应用托管嵌入式 Rust 无头远控守护（主应用退出即自停）与两枚原生显示助手。</p>
      <ul>
        <li><strong>虚拟屏原位热切</strong>：直调 <code>CGVirtualDisplay</code> 秒切分辨率与横竖屏，支持手机连入自动切屏与断开还原，另支持最多 4 块临时扩展屏。</li>
        <li><strong>锁屏托管与语音环回</strong>：承担 ScreenCaptureKit 真实锁屏采集与本机钥匙串自动解锁（见下文 Meonow）；手机 48kHz Opus 语音直注 Mac 虚拟麦并触发语音输入法，松手无条件还原物理麦。</li>
        <li><strong>电源与防窥红线</strong>：外接屏空闲自动套安全黑幕或软断连；接电保持系统不断网但屏幕照常锁屏，绝不自动改写全局禁休眠，合盖未禁休眠时拒绝断连最后一块物理屏。</li>
      </ul>
    </td>
    <td width="46%" valign="middle" align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="./docs/assets/meonest-remote-suite-dark.png" />
        <source media="(prefers-color-scheme: light)" srcset="./docs/assets/meonest-remote-suite-light.png" />
        <img src="./docs/assets/meonest-remote-suite-dark.png" width="380" alt="Meonest 远控宿主守护、虚拟屏与防窥电源控制浮层" />
      </picture>
    </td>
  </tr>
</table>

<details>
<summary><strong>展开查看宿主机解锁安全与虚拟屏工程细节</strong></summary>

- **钥匙串安全解锁**：自动解锁密码录入前先经系统账户接口校验真实性，存入仅本机不同步云端的 Login Keychain；解锁期间暂存于防换页的随机掩码内存以绕过锁屏态系统访问限制，每次锁屏周期最多尝试一次、失败即熔断防锁账号。
- **虚拟屏零记录泄漏**：主虚拟屏绑定固定 UUID 与标准 sRGB ColorSync 配置文件，切分辨率时在单屏模式上原位生效而非反复销毁重建；临时扩展虚拟屏在断连后保留 120 秒宽限自动回收。

</details>

---

<a id="meonow"></a>
## Meonow · 移动端操控延展

> **离席不断线的操控延展**：不把每一件小事都逼进视频流；真正要接管桌面时，再按手机、折叠屏或平板的物理形态长出最顺手的界面。

### 1. 零开流轻工作台（L1 → L2 → L3）

<div align="center">
  <img src="./docs/assets/meonow-workbench-clean.png" width="820" alt="Meonow 零开流轻工作台：左 L1 原位 WOL 唤醒，右 L2 免开流快控与 L3 AI 态势" />
</div>

传统远控一点进电脑就拉视频流与缩略图，带来建连等待、发热耗电和锁屏黑屏。Meonow Android（`v1.3.32`）把设备着陆页做成**纯数据面轻工作台**：默认不开桌面流、不订阅窗口缩略图，所有高频离席动作复用免视频通道秒级完成。

- **L1 · 原位 WOL 唤醒**：唯一主按钮随宿主机状态平滑切换（进全屏 / 原位唤醒 / 重试），内置防闪状态机避免假离线跳动；离线时并发本地局域网魔术包与自建中转签名跨网唤醒，Mac 上线自动静默刷新态势。
- **L2 · 免开流快传、收包卡与 Mac 快控**：支持多选/系统分享发文件、推剪贴板、发文字，以及通过 `@meonbar/action/*` 一键切 Mac 虚拟屏横竖屏、还原分辨率或立即锁屏；Mac 推来的文件或新版本 APK 以底部卡片弹出，按钮原地变成进度条，下滑可收成磁吸贴边气泡。
- **L3 · Mac AI 实时态势**：直读 Mac 脱敏快照，有待审批任务时在顶卡下方弹出醒目告警条一键跳转；Mac 离线无缓存时自动折叠降噪。

### 2. 全形态自适应桌面接管与 1080p 清晰底线

<div align="center">
  <img src="./docs/assets/meonow-foldable-4states.png" width="880" alt="Meonow 折叠屏半折笔记本下屏 4 态：键鼠同屏 / 功能键 / 全触控板 / 全键盘" />
</div>

需要真正操作 Mac 时，点开主按钮进入低延迟全屏桌面，交互随硬件形态自动变形：

- **折叠屏三态 + 半折五五笔记本态**：严格区分外屏/直板（横握外屏也锁定手机态，绝不误判平板）、展开竖屏与展开横屏平板；物理半折时上屏显示完整桌面，下屏避开折痕谷底，提供紧凑 Mac/PC 键盘、逐点流星余晖触控板与滑动自动隐匿的右缘滚轮，一键切为全触控板或全键盘。
- **虚拟屏分辨率自动联动 + 1080p 防模糊推流**：旋转、展开或半折时自动通知 Mac 原位热切虚拟屏比例（仅展开横屏平板启用 `1.5×` 锐利缩放，其余锁定 `1.0×` 杜绝蚂蚁字）；传输层彻底移除 720p/540p 降档，弱网锁定 1080p 短边与 `1.5 Mbps` 底线，改为零重建原位降帧（`60 → 30 → 20 fps`）并配合 QUIC `BBRv3` 拥塞控制与最高优先级控制流，外网看 IDE 小字清晰、光标不排队。
- **单手贴边微操 + 合并键盘球 + 双模语音**：全屏边缘悬浮球闲置 8 秒自动贴边隐匿，避开屏幕挖孔并优先保护底角不被系统侧滑返回误触；右下角单键盘球轻点开悬浮 PC 键盘、长按左滑直接唤出手机系统输入法；按住麦克风可直推 Mac 虚拟麦或回退本地语音续听，配独立回车键防口述长指令误发。

### 3. 免开流电脑文件直览

<div align="center">
  <img src="./docs/assets/meonow-remote-files.png" width="800" alt="Meonow 免开流电脑文件直览（暗/浅双色）" />
</div>

外出想找 Mac 桌面上刚导出的 PDF 或设计稿，完全不用打开远程桌面缩放找窗口。基于 `rc/files/1` 机主文件通道，在轻工作台里即可直览下载、桌面、文稿、图片、主目录与外接磁盘，支持实时文件名筛选、显示隐藏文件、单文件直拉本地打开以及手机反向上传。

### 4. 应用内持久化 Agent 工作入口

离席工作时常见一条双轨节奏：先用 Web 版 Agent（如 Antigravity）下发或跟进任务，卡在本地构建或要操作图形软件时再顺手接管 Mac。系统浏览器经常丢会话、反复重登账号，地址栏还吞掉大块屏幕。Meonow 在首页电脑列表下方内建持久化 **Agent 工具区**：

- 首次登录账号后双阶段持久化 Cookie 长期保活，完整支持 WebRTC、语音权限、文件上传与弹窗内联接管；
- 粘贴 CLI 输出可自动识别链接与主机名，支持把具体会话钉选回首页；
- 顶栏一键进入纯净全屏（隐藏顶栏、状态栏与底部手势条，无悬浮退出钮，一次边缘侧滑返回即退出）。

### 5. 真实锁屏直出与非阻塞玻璃提示

<div align="center">
  <img src="./docs/assets/meonow-lockscreen-clean.png" width="760" alt="Meonow 真实 macOS 锁屏直出与非阻塞玻璃提示胶囊双态" />
</div>

当 Mac 锁屏时，宿主机直接唤醒屏幕并经 ScreenCaptureKit 推流真实 macOS 登录界面，手机上能直接看到密码圆点输入，不再用黑屏占位图糊弄。如果桌面端因重签导致钥匙串自动解锁需要重绑，或上次自动解锁未通过，顶部仅浮出轻盈玻璃提示胶囊——**不挡视线、不弹确认框、完全不拦截触摸与键盘输入**，解锁瞬间自动淡出。

### Android 正式版 vs iOS 侧载测试版

> [!NOTE]
> iOS 版与 Android 版复用同一套 Rust 共享加密引擎，但上层界面尚未同步 Android `v1.3.32` 的轻工作台重构，以下是真实能力边界：

| 能力维度 | Meonow Android（`v1.3.32` 正式版） | Meonow iOS / iPadOS（`0.6.0` 侧载测试版） |
| :--- | :--- | :--- |
| **端到端直连 / `public_relays = false` / 自建中转 / WOL** | 完整支持（支持热点/USB 网卡发现与跨网唤醒） | 完整支持（局域网单播扫描绕过系统组播权限限制） |
| **全屏硬解 / 双向文件与剪贴板 / 真实锁屏非阻塞提示** | 完整支持 | 完整支持（`VideoToolbox` 硬解、画中画、iPad 键鼠与 Apple Pencil） |
| **零开流轻工作台（原位 WOL / Mac 快控 / AI 态势）** | **完整支持** | **尚未同步**（目前仍为视频预览式设备页，暂未切换至零开流工作台） |
| **免开流电脑文件直览 & 应用内 Agent 容器** | **完整支持** | **尚未同步** |
| **折叠屏半折笔记本态 / 合并键盘球 / 双模语音** | **完整支持** | 不适用 / **尚未同步** |
| **分发与后台行为** | 独立 APK 直接安装与端内推送收包更新 | 需自签 / AltStore / Sideloadly 侧载（退后台约 30 秒挂起，3 分钟内回前台可恢复） |

---

<a id="meonum"></a>
## Meonum · 手表端轻量感知末梢

> **刻意只做一件事**：抬腕两秒确认 AI 余量与任务态势，拉完即断。

<div align="center">
  <img src="./docs/assets/meonum-wrist-glance.png" width="720" alt="Meonum 表盘余量槽位与腕上实时余量卡片" />
</div>

- **表盘余量槽位**：0ms 读本地缓存，抬腕即见主力 AI 剩余进度弧；点击直入卡片并刷新。
- **腕上实时卡片**：置顶主工具 5 小时 / 周限进度与燃尽预测、活跃任务与用量汇总，其余工具按紧迫度排序，离线保留缓存不白屏。
- **按需直拉、拉完即断**：零 API Key 落腕、零后台轮询；仅打开或点刷时经 `watch-quota:` 锁屏只读通道拉取 Mac 脱敏快照，完事立刻断开。

---

<a id="relay"></a>
## 私密直连底座与自建 `rc-relay`

<div align="center">
  <img src="./docs/assets/relay-tui.png" width="740" alt="rc-relay 自建私有中转终端管理界面（TUI）" />
</div>

个人自有设备互连不该默认把握手与流量绕道公共节点。Meonest 与 Meonow 默认关闭公共中转（`public_relays = false`），严格按 **局域网直连（含手机热点 / USB 共享） → IPv6 P2P 打洞 → 自建私有 `rc-relay`** 顺位选路；极少数无 IPv6 且未自建中转的环境，仍可在设置页手动开启公共中转。

- **免账号密码学配对**：每台设备本地生成 `Ed25519` 密钥，编码为 `rc1…` 连接码与 `rcr1…` 中转码（含地址与 TLS 指纹）；全程 `iroh` QUIC TLS 1.3 端到端加密，中转服务端无法解密任何画面、按键或文件。
- **快切多路径与 UDP 转发**：直连断路 2 秒内切换至自建中转，并带冷却防抖避免反复震荡；`rc-relay` 支持同端口 UDP 快速通道（不通自动回退 TCP）、实时踢出访客 1 秒生效，以及部署在家庭内网时代理跨网签名 WOL 唤醒。

**单容器快速自建 `rc-relay`**（放行 `7843/TCP+UDP` 与 `7842/UDP`）：

```bash
cd remote-control
docker build -f apps/rc-relay/Dockerfile -t rc-relay .
docker run -d --name rc-relay --restart unless-stopped \
  --network host \
  -v rc-relay:/var/lib/rc-relay \
  rc-relay
# 查看初始 rcr1… 中转码，或进入交互式终端管理面板
docker logs rc-relay
docker exec -it rc-relay ui
```

---

<a id="download"></a>
## 下载与快速开始

### 三端安装包下载

所有发行版统一发布于 **[heyMeons/Meonest GitHub Releases](https://github.com/heyMeons/Meonest/releases/latest)**：

| 产品 | 平台与要求 | 当前版本 | 获取方式与说明 |
| :--- | :--- | :--- | :--- |
| **Meonest** | macOS 14.0+（Apple Silicon `arm64`） | `v1.0.0` | 从 [Releases](https://github.com/heyMeons/Meonest/releases/latest) 下载 macOS 包拖入「应用程序」（未公证时首次右键「打开」或在系统设置中放行） |
| **Meonow（Android）** | Android 10+（`arm64-v8a`） | `v1.3.32` | 从 [Releases](https://github.com/heyMeons/Meonest/releases/latest) 下载 Android APK 直接安装 |
| **Meonow（iOS）** | iOS / iPadOS 16.0+（侧载测试版） | `0.6.0` | 从 [Releases](https://github.com/heyMeons/Meonest/releases/latest) 获取未签名 IPA 或通过 Xcode 自行构建，使用 AltStore / Sideloadly 自签安装（免费 Apple ID 7 天重签） |
| **Meonum** | Wear OS / Android 独立手表端（API 29+） | `v1.1.3` | 从 [Releases](https://github.com/heyMeons/Meonest/releases/latest) 下载 Watch APK 安装至手表 |
| **rc-relay（可选）** | Linux `amd64` / `arm64` / Docker | `v1.3.3` | 从 [Releases](https://github.com/heyMeons/Meonest/releases/latest) 获取二进制或按上方命令直接构建 Docker 镜像 |

### 三步跑通整座桥梁

1. **启动桌面重柱（Meonest）**：在 Mac 上运行 Meonest 并授予「屏幕录制」与「辅助功能」权限；AI 额度监控与行动邮件可在设置页按需开启，本机 AI 账本会自动只读发现。
2. **配对手机与手表**：点开底栏右侧「远控」浮层复制 `rc1…` 连接码——在 **Meonow** 中扫码或粘贴导入，在 **Meonum** 中输入或粘贴同一连接码；在 Mac 端设为「我的设备」后即开启零开流工作台、文件直览与只读余量快照。
3. **跨网增强（可选）**：两端均有 IPv6 时外网可直接打洞；若处于双端对称 NAT 或需跨网唤醒睡眠 Mac，部署 `rc-relay` 后将 `rcr1…` 贴入 Meonest 与 Meonow 设置页。*提示：Meonum 从 `rc1…` 继承宿主机中转地址，若后置启用自建中转，请在 Meonest 贴完 `rcr1…` 后再复制最新 `rc1…` 给 Meonum 换绑。*

<details>
<summary><strong>从源码构建与 Monorepo 目录结构</strong></summary>

本仓库以 Monorepo 统一维护三端与共享 Rust 协议栈，避免跨端协议与快照 schema 产生版本漂移：

```text
.
├── Sources/MeonBar/              # Meonest macOS 主应用（SwiftUI / AppKit / Metal）
├── Sources/MeonBarGlassBridge/   # macOS 液态玻璃桥接层
├── Sources/MeonBarModulesCore/   # 跨模块纯逻辑内核与单测目标
├── Helpers/                      # 3 枚原生 Obj-C 助手（display-guard / virtual-display / sys-monitor）
├── Resources/                    # 应用图标、Info.plist 与本地工具标识资源
├── Scripts/build_and_run.sh      # macOS 全量打包脚本（编译 Swift + 3 助手 + 内嵌 Rust 守护）
└── remote-control/               # AGPL-3.0-only 同仓远控与多端传输引擎
    ├── crates/                   # 共享 Rust 底座（rc-net / rc-stream / rc-proto / rc-viewer / rc-mobile / rc-watch / rc-ios）
    └── apps/
        ├── remote-control/       # 内嵌于 Meonest 的无头宿主守护
        ├── rc-android/           # Meonow Android 客户端（Kotlin / Jetpack Compose）
        ├── rc-ios/               # Meonow iOS / iPadOS 客户端（SwiftUI / UIKit）
        ├── rc-watch/             # Meonum 手表端（Kotlin / Compose）
        └── rc-relay/             # 可自建私有加密中转服务端（Rust / Docker）
```

```bash
# 1. 构建并验证 macOS Meonest（自动编入 3 枚 Obj-C 助手与内嵌 Rust 远控守护）
#    自定义本地代码签名证书：MEONBAR_SIGNING_IDENTITY="<身份>" ./Scripts/build_and_run.sh --verify
./Scripts/build_and_run.sh --verify

# 2. 运行 Swift 核心单元测试
swift test

# 3. 编译自建中转或检查 Rust 核心单测
cd remote-control
cargo build --release -p rc-relay
cargo test -p rc-proto -p rc-relay -p rc-watch
```

</details>

---

<a id="limits"></a>
## 当前边界与诚实限制

- **macOS 架构与私有 API 依赖**：Meonest 当前仅构建 Apple Silicon（`arm64`, macOS 14.0+），不提供 Intel 通用包；虚拟屏（`CGVirtualDisplay`）、物理屏软断连与高阶液态玻璃依赖 macOS 私有或运行时接口，跨 macOS 大版本时可能需跟进适配。
- **权限与重签重绑**：远控宿主强依赖「屏幕录制 + 辅助功能」权限；更换签名证书覆盖安装后，系统钥匙串会拒绝旧授权，需在 Meonest 远控设置中重输一次本机锁屏密码重新绑定自动解锁。
- **AI 工具与邮件范围**：18 个已注册工具中仅前 6 家读取本地账本或官方额度接口，其余 12 家仅做本机进程识别与 Hook 状态上报，不抓云端剩余百分比；行动邮件面向支持 `IMAP/SMTP` 应用专用密码的邮箱（默认配置为 Gmail，无 OAuth 登录流）。
- **电源安全底线**：为避免合盖过热或系统异常，Meonest 绝不自动改写系统全局禁休眠（仅接电时由用户管理员授权手动开启，退出应用时强制询问恢复），也不自动开启虚拟屏或黑屏。
- **移动端与手表端状态**：iOS 版（`0.6.0`）目前为侧载测试阶段，尚未同步 Android `v1.3.32` 的轻工作台、AI 态势、文件直览与内置 Agent 容器；Meonum（`v1.1.3`）目前为独立 Wear OS / Android 手表端，暂无 Apple Watch（watchOS）版本，仅作只读感知末梢，不提供腕上远控或远程唤醒。

---

## 开源协议与上游致谢

本仓库明确区分宿主壳层与跨端远控引擎的开源协议边界，分发与二次开发请完整保留根目录 [`LICENSE`](./LICENSE)、[`remote-control/LICENSE`](./remote-control/LICENSE) 与 [`NOTICE.md`](./NOTICE.md)：

| 模块范围 | 适用许可证 | 说明 |
| :--- | :--- | :--- |
| `Sources/MeonBar/`、`Sources/MeonBarGlassBridge/`、`Sources/MeonBarModulesCore/`、`Resources/` | **`GPL-3.0`** | 衍生自 Tungsten Edge (`GPL-3.0-or-later`) 与 QuotaView (`GPL-3.0`)；与内嵌远控守护以独立进程经 Unix Socket 通信 |
| `remote-control/` 全子树（内嵌无头守护、Meonow、Meonum、`rc-relay`） | **`AGPL-3.0-only`** | 衍生自 Remote Control (`AGPL-3.0-only`)；修改后作为网络服务对外提供须遵守 AGPL 源码义务 |
| `Helpers/*.m`（原生硬件助手）与视觉分层规范引用 | **`MIT`** | 适配自 `Meon's Tools` 与 `Liquid-Glass-Design-Spec` |

**上游开源项目致谢**：

- **[Tungsten Edge](https://github.com/moonbai-studio/tungsten-edge)** (`GPL-3.0-or-later`) — 窗口跟踪、底栏定位与 macOS 液态玻璃基础架构。本项目遵守其 `TRADEMARK.md`，采用独立应用名、Bundle ID（`local.meon.meonbar`）与应用图标，并移除上游授权、反馈与 Sparkle 更新服务。
- **[QuotaView](https://github.com/Duoasa/QuotaView)** (`GPL-3.0`) & **[Liquid-Glass-Design-Spec](https://github.com/Duoasa/Liquid-Glass-Design-Spec)** (`MIT`) — AI 状态光球、Metal 动态着色器、Bento 额度环、Token 热力图与通知横幅语法参考。
- **[Remote Control](https://github.com/Peteroooooooo/remote-control)** (`AGPL-3.0-only`) — 基于 Rust 与 `iroh` QUIC 的跨平台端到端加密远程桌面、文件传输、虚拟屏与自建 `rc-relay` 核心底座。
- **第三方 AI 工具图标归属**：`Resources/ProviderIcons/` 下各工具标识归其各自版权方所有，仅用于标识用户本机已连接的本地工具，详见 [`NOTICE.md`](./NOTICE.md)。

---

<p align="center">
  <sub>Built by <a href="https://meon.uno">Meon</a> · <a href="https://github.com/heyMeons/Meonest">GitHub</a> · <a href="https://github.com/heyMeons/Meonest/releases/latest">Releases</a></sub>
</p>
---

Made by **[Meon (吴迪)](https://meon.uno/)** · [Meon Lab](https://meon.uno/lab/) · [Clients](https://meon.uno/clients/)
