# Changelog

All notable public releases of the **Meon** cross-device suite (**Meonest**, **Meonow**, **Meonum**, and **`rc-relay`**) are documented in this file.

## [v1.0.0] - 2026-12-29

Initial public open-source release baseline for the Meon monorepo.

### Release Matrix

| Product | Platform | Version | License | Status |
| :--- | :--- | :--- | :--- | :--- |
| **Meonest** | macOS 14.0+ (Apple Silicon `arm64`) | `v1.0.0` | `GPL-3.0` (`MIT` native helpers) | Stable |
| **Meonow (Android)** | Android 10+ (`arm64-v8a`) | `v1.3.32` | `AGPL-3.0-only` | Stable |
| **Meonow (iOS / iPadOS)** | iOS / iPadOS 16.0+ (`arm64`) | `0.6.0` | `AGPL-3.0-only` | Sideload Beta |
| **Meonum** | Wear OS / Android Watch (API 29+) | `v1.1.3` | `AGPL-3.0-only` | Stable |
| **`rc-relay`** | Linux `amd64` / `arm64` / Docker | `v1.3.3` | `AGPL-3.0-only` | Stable |

### Meonest (`v1.0.0` · macOS Desktop Hub & Host Anchor)
- **Dock & Free-Slot Taskbar**: Unified bottom Dock layout with centered running apps and freely arrangeable slots (AI tasks, AI quota, Action Mail, system monitor, remote host suite, pinned folders, Trash), backed by native `NSGlassEffectView` and Metal visual status cues.
- **Live AI Task Tracking & Inline Approval**: Dual-track discovery combining read-only local session inspection with local Unix socket reporting (`agent-activity.sock`), plus inline Allow / Deny / Reply banners for 7 supported tools.
- **18-Tool AI Quota Ledger & Sanitized Source of Truth**: Deep local/official usage tracking for 6 tools (Antigravity, Codex, Claude Code, OpenCode, DeepSeek Harness, Gemini CLI) plus local process detection and Hook reporting for 12 additional tools; 5-hour/weekly quota bars, weekly burn-rate forecast, 98-day heatmap, and atomic `0600` export of credential-stripped `watch-ai-quota.json`.
- **4-Tier Action Mail Triage**: Native TLS `IMAP/SMTP` inbox triage separating instant OTP/Magic Link cards, decision items (with `figma://` deep links and quick replies), receipt/invoice PDF batch export & sender unsubscribe, and silent noise filtering; local `0600` `AES-256-GCM` app-password vault and optional OpenAI-compatible summary support.
- **Native Hardware Monitor & AI Background Process Attribution**: Objective-C `sys-monitor` helper reading Apple SMC thermals/power/fan, memory pressure, APFS volume stats, and physical NIC throughput, plus an AI background process view mapping orphaned dev servers back to their originating AI session titles.
- **Embedded Headless Remote Host & Display/Power Guard**: Manages the bundled Rust remote-control daemon, `CGVirtualDisplay` in-place resolution/orientation hot-switching (plus up to 4 temporary extended displays), real ScreenCaptureKit lock-screen streaming with Login Keychain auto-unlock (single-attempt circuit breaker), 48 kHz Opus virtual-mic voice loopback, and conservative display/power safety guards.

### Meonow (`Android v1.3.32` / `iOS 0.6.0 Beta` · Mobile Extension & Remote Workbench)
- **Zero-Stream Light Workbench (Android `v1.3.32`)**:
  - **L1 In-Place WOL**: Unified primary action button with an 8-state anti-flicker machine, concurrent LAN Magic Packet broadcast and signed self-hosted relay wake, and silent telemetry refresh on host recovery.
  - **L2 Stream-Free Transfer & Mac Quick Controls**: Multi-file/share-sheet upload, clipboard/text push, proximity bottom receive & APK update card (collapsible to a magnetic edge bubble), and `@meonbar/action/*` controls for Mac virtual display orientation/reset and instant lock screen.
  - **L3 Mac AI Live Status**: Direct read of Meonest's sanitized snapshot with pending-approval alert banners.
- **Adaptive Fullscreen Desktop Takeover (Android `v1.3.32`)**: Adapts across outer/bar phones, unfolded portrait, unfolded landscape tablets, and half-folded 50/50 laptop posture; syncs Mac virtual display proportions, maintains a 1080p clarity floor with zero-rebuild frame-rate step-down (`60 → 30 → 20 fps`) and QUIC `BBRv3`, and includes edge-hiding orbs, a unified keyboard orb, and dual-mode voice input.
- **Stream-Free Remote File Browser & Persistent Agent Workspace (Android `v1.3.32`)**: Browse Mac folders and external drives over `rc/files/1` without starting video; built-in persistent Web Agent container with cookie retention, CLI link recognition, pinned sessions, and pure fullscreen mode.
- **Real Lock-Screen Streaming & Private-First Transport**: Streams the real macOS login screen with a non-blocking glass status capsule; defaults to `public_relays = false` (LAN / hotspot / USB → IPv6 P2P → self-hosted `rc-relay`) with Ed25519 identity keys and `iroh` QUIC TLS 1.3 end-to-end encryption.
- **iOS / iPadOS `0.6.0` (Sideload Beta)**: Shares the same Rust E2EE engine (`RcCore.xcframework`), `public_relays = false` default, unicast LAN discovery, `VideoToolbox` H.264/HEVC decoding, PiP, `AVAudioEngine` audio, bidirectional file/clipboard transfer, non-blocking lock-screen notice, and iPad external keyboard/mouse + Apple Pencil support. *Note: currently retains the video-preview hub UI and does not yet include Android `v1.3.32`'s zero-stream workbench, AI telemetry, remote file browser, or in-app Agent WebView.*

### Meonum (`v1.1.3` · Watch Read-Only Quota Glance)
- **Wrist Quota Cards & Watch Face Complication**: Minimalist pure-black watch interface showing primary tool bottleneck percentage, 5-hour/weekly bars, reset countdown, burn-rate forecast, live task summary, today/30-day totals, and urgency-sorted secondary tools, plus standard `RANGED_VALUE` and `SHORT_TEXT` complications reading local cache at 0 ms.
- **On-Demand Pull & Zero Credentials on Watch**: No API keys, OAuth tokens, or background polling on the watch; connects only on foreground open or manual refresh via the lock-screen-safe read-only `watch-quota:` channel (`@meonbar/watch-quota.json`) and closes the endpoint immediately after updating local cache.

### `rc-relay` (`v1.3.3` · Self-Hosted Private Relay)
- **Private Encrypted Relay & TUI**: Single-container Docker / Linux binary deployment with interactive TUI (`docker exec -it rc-relay ui`), `rcr1…` TLS-pinned relay codes, same-port UDP fast-path with automatic TCP fallback, 1-second peer revocation, and Ed25519-signed `/rc/wake` cross-network WOL forwarding.

### Open-Source & Security Notes
- Published as a clean initial monorepo baseline with explicit license boundaries documented in [`LICENSE`](./LICENSE), [`remote-control/LICENSE`](./remote-control/LICENSE), and [`NOTICE.md`](./NOTICE.md).
- Signing identities, keystores, build artifacts, and local runtime state are excluded from source control; local builds read optional signing configuration strictly from environment variables or out-of-tree config files.
