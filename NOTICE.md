# Third-Party Notices & License Boundaries

## Repository License Boundaries

This monorepo combines components under compatible open-source licenses (see GPL-3.0 Section 13 regarding combination with AGPL-3.0). Each subtree and binary follows its respective license:

| Component / Path | License | Notes |
| --- | --- | --- |
| Root macOS desktop app (`Sources/MeonBar/`, `Sources/MeonBarModulesCore/`, `Sources/MeonBarGlassBridge/`, `Resources/`) | **GPL-3.0** (`LICENSE`) | Derived from Tungsten Edge (`GPL-3.0-or-later`) and QuotaView (`GPL-3.0`), plus MIT components below. Communicates with `Contents/Helpers/remote-control` strictly as an independent executable over local Unix socket / CLI IPC. |
| Remote control & cross-device subtree (`remote-control/`, including headless daemon `Contents/Helpers/remote-control`, Android/iOS `Meonow`, Watch `Meonum`, shared Rust crates, and `rc-relay`) | **AGPL-3.0-only** (`remote-control/LICENSE`) | Derived from `Remote Control`. All mobile/watch clients linking `remote-control/crates/*` and network deployments of `rc-relay` are governed by `AGPL-3.0-only`. |
| Standalone macOS native helpers (`Helpers/display-guard.m`, `Helpers/virtual-display.m`, `Helpers/sys-monitor.m`) & design tokens adapted from `Liquid-Glass-Design-Spec` | **MIT** | Permissive components integrated into the GPL-3.0 macOS host app. |

## Tungsten Edge
MeonBar incorporates core window-tracking, placement, and macOS Liquid Glass backdrop components derived from **Tungsten Edge** (`https://github.com/moonbai-studio/tungsten-edge`), licensed under the **GNU General Public License v3.0 or later (GPL-3.0-or-later)**. See `LICENSE` for the full license text.

In accordance with `TRADEMARK.md` of the upstream project, MeonBar uses an independent application name (`Meonest` / `MeonBar`), bundle identifier (`local.meon.meonbar`), and application icon, and removes upstream licensing, feedback, and Sparkle update services.

## QuotaView & Liquid-Glass-Design-Spec
MeonBar's Left Wing AI Hub (volumetric Liquid AI Orb Metal shader, `CodexActivityRippleGlowShader.txt` fluid orb & completion checkmark shader, `CodexActivityStateSmokeShader.txt` Quantum Noise / State Smoke / Liquid Wave Metal shaders, `IslandCardCompletion` wave shader, QuotaView Bento quota rings, token heatmap, luminous emerald micro-badge, shimmer status line, and live task notification banner grammar) incorporates code and design specifications adapted from:
- **QuotaView** (`https://github.com/Duoasa/QuotaView`), licensed under the **GNU General Public License v3.0 (GPL-3.0)**.
- **Liquid-Glass-Design-Spec** (`https://github.com/Duoasa/Liquid-Glass-Design-Spec`), licensed under the **MIT License**.

## Remote Control & Upstream Assets
MeonBar's Right Wing Remote Control & Display Suite integrates the `remote-control/` subproject in-tree and embeds the headless cross-platform daemon (`Contents/Helpers/remote-control`) derived from **Remote Control** (`https://github.com/Peteroooooooo/remote-control`), licensed under the **GNU Affero General Public License v3.0 (AGPL-3.0-only)**, providing Rust & iroh QUIC end-to-end encrypted remote desktop/terminal control, bidirectional file & text transfer, virtual displays, privacy curtain, and self-hosted `rc-relay` support.

Upstream Windows-only virtual display driver binaries under `remote-control/apps/remote-control/assets/sudovda/` originate from SudoMaker (`SudoVDA`) as bundled by upstream `Remote Control` and are not loaded or executed on macOS, Android, iOS, or Wear OS builds.

## Meon's Tools Native Helpers
`Helpers/display-guard.m`, `Helpers/virtual-display.m`, and `Helpers/sys-monitor.m` are adapted from the personal `Meon's Tools` (`chat-context-menu`, MIT License) project for standalone macOS runtime execution.

## Third-Party Provider Icons
Official brand marks under `Resources/ProviderIcons/` (Antigravity, Codex, Claude Code, OpenCode, DeepSeek Harness, Cursor, Gemini CLI, Kimi Code, GitHub Copilot CLI, Devin, Grok Build, Qoder, Orca, Pi, T3 Code, WorkBuddy, ZCode) belong to their respective owners and are used solely to identify connected local AI tools, following upstream `QuotaView` (`ProviderIconNotices.txt`) MIT/product-mark attributions (including `primer/octicons` MIT, `anomalyco/opencode` MIT, and `pingdotgg/t3code` MIT).
