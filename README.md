# PocketOps

Native iOS (SwiftUI) app for **SSH**, **VNC (direct or over SSH Tunnel)**, **SFTP File Management**, and **Real-Time Server Monitoring** — designed for personal servers, home labs, and VPS without installing any server-side agent.

## Features

- **Server Status & Multi-Monitor (`Status`)**
  - **1 Host**: Automatically displays the full detail dashboard (CPU Matrix `SYS/USER/IOWAIT`, Cores, Load, Uptime, Memory/Page Cache/Swap, Network RX/TX speed & total traffic, Disk I/O R/W & mounts, Top Processes).
  - **2+ Hosts**: Auto-compacts into a multi-server overview list (toggleable in Settings) with quick `SSH` and `VNC` shortcuts.
- **Interactive SSH Terminal (`SSH`)**
  - Powered by **Citadel** (SwiftNIO SSH2) & **SwiftTerm** (`xterm-256color`).
  - Mobile quick-key bar (`ESC`, `TAB`, sticky `CTRL`, arrows, `|`, `/`, `~`, `Ctrl+C`, `Paste`, and **Hide Keyboard**).
  - Supports password and Ed25519 / RSA private key authentication.
- **VNC Viewer (`VNC`)**
  - Native Swift **RFB 3.8** client supporting **SSH Tunneling** (`createDirectTCPIPChannel`) so port `5900`/`5901` never needs to be exposed to the internet.
  - **Fullscreen Landscape Mode** with a floating 3-dots (`...`) menu for keyboard input, clipboard paste/sync, `Ctrl+Alt+Del`, and zoom reset.
  - **Smart Touch Mouse**: Tap = Left Click, Double-Tap = Double Left Click, Long-Press (0.45s) = Right Click (with haptic feedback), 1-finger Drag = Mouse Drag, 2-finger Pinch = Zoom (`1.0x–4.0x`).
- **SFTP File Browser & Editor (`Files`)**
  - Browse remote directories, view/edit text/config files and save directly over SFTP, or swipe to delete.
- **Customizable Native UI (`Settings`)**
  - Language switcher: **Tiếng Việt / English**.
  - Pure Black (OLED) or System Grouped background, selectable accent colors, refresh interval (`1s / 2s / 3s / 5s`), and per-monitor visibility toggles.
  - Terminal theme customizer (**Pure Black**, **Ubuntu**, **Matrix Green**, **Amber CRT**, **Dracula Dark**, **Solarized Dark**), font family (`Menlo`, `Courier New`, `SF Mono`), font size (`10–22 pt`), and **Live Terminal Preview**.

## Remote Connection for Personal / Home Servers

1. **Tailscale (Recommended — works behind NAT/CGNAT with no router port forwarding)**
   - Install Tailscale on your Linux server (`curl -fsSL https://tailscale.com/install.sh | sh && sudo tailscale up`) and on your iPhone.
   - Enter the server's `100.x.y.z` Tailscale IP in PocketOps and enable **Tunnel VNC over SSH**.
2. **Router Port Forwarding + DDNS**
   - Forward only your SSH port (e.g., external `2222` → internal `22`) on your router; keep VNC (`5900`/`5901`) bound to `127.0.0.1` and use **Tunnel VNC over SSH**.

## Build

### GitHub Actions (Automatic `.ipa`)
Every push to `main` runs `.github/workflows/ios-build.yml` on `macos-15` and uploads `PocketOps-unsigned.ipa` as a workflow artifact.

### Local macOS (Xcode 16+)
```bash
brew install xcodegen
xcodegen generate
open PocketOps.xcodeproj
```

## License & Copyright

Copyright (c) 2026 **HHNiOS**. Released under the [MIT License](LICENSE).
