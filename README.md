# PocketOps

**English** · [Tiếng Việt](#tiếng-việt)

Native iOS (SwiftUI) app for **SSH**, **VNC (direct or over SSH Tunnel)**, **SFTP File Management**, and **Real-Time Server Monitoring** — designed for personal servers, home labs, and VPS without installing any server-side agent.

## Screenshots

| Status | SSH (Ubuntu Theme) | VNC (SSH Tunnel) | Files (SFTP) | Hosts |
|---|---|---|---|---|
| ![Status](docs/screenshots/status.jpg) | ![SSH](docs/screenshots/ssh.png) | ![VNC](docs/screenshots/vnc.png) | ![Files](docs/screenshots/files.jpg) | ![Hosts](docs/screenshots/hosts.png) |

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

```bash
# Automatic .ipa via GitHub Actions (.github/workflows/ios-build.yml)
# Or locally on macOS (Xcode 16+):
brew install xcodegen
xcodegen generate
open PocketOps.xcodeproj
```

---

# Tiếng Việt

Ứng dụng iOS (SwiftUI) hỗ trợ **SSH**, **VNC (trực tiếp hoặc qua SSH Tunnel)**, **Quản lý file SFTP** và **Giám sát tài nguyên server theo thời gian thực** — dành cho server cá nhân, home lab và VPS mà không cần cài thêm agent lên server.

## Tính năng chính

- **Giám sát Server (`Status`)**
  - **1 Host**: Tự động hiển thị đầy đủ chi tiết (CPU Matrix `SYS/USER/IOWAIT`, Cores, Load, Uptime, Memory/Page Cache/Swap, tốc độ mạng RX/TX & tổng lưu lượng, Disk I/O R/W & dung lượng, Top Processes).
  - **Từ 2 Host trở lên**: Tự động thu gọn thành danh sách tổng quan nhiều server (có thể bật/tắt trong Cài đặt) kèm nút mở nhanh `SSH` và `VNC`.
- **SSH Terminal (`SSH`)**
  - Dùng **Citadel** (SwiftNIO SSH2) & **SwiftTerm** (`xterm-256color`).
  - Thanh phím nhanh cho điện thoại (`ESC`, `TAB`, `CTRL` giữ trạng thái, mũi tên, `|`, `/`, `~`, `Ctrl+C`, `Paste` và nút **Ẩn bàn phím**).
  - Hỗ trợ đăng nhập bằng mật khẩu hoặc Private Key (Ed25519 / RSA).
- **Trình xem VNC (`VNC`)**
  - Client **RFB 3.8** thuần Swift hỗ trợ **SSH Tunnel** (`createDirectTCPIPChannel`), không cần mở port `5900`/`5901` ra internet.
  - **Chế độ Toàn màn hình xoay ngang** với menu **3 chấm (`...`) lơ lửng** để bật bàn phím, dán clipboard, gửi `Ctrl+Alt+Del`, reset zoom và thoát toàn màn hình.
  - **Chuột cảm ứng thông minh**: Chạm 1 lần = Chuột trái, Chạm 2 lần = Double-click, Ấn giữ (0.45s) = Chuột phải (có rung phản hồi), Kéo 1 ngón = Kéo chuột, Chụm/mở 2 ngón = Zoom (`1.0x–4.0x`).
- **Truy cập File qua SFTP (`Files`)**
  - Duyệt thư mục từ xa, mở xem/chỉnh sửa file text/config và lưu trực tiếp qua SFTP, vuốt để xóa.
- **Tùy chỉnh giao diện (`Settings`)**
  - Chuyển đổi ngôn ngữ **Tiếng Việt / English** trực tiếp.
  - Nền đen thuần (OLED) hoặc xám gốc iOS, chọn màu nhấn, chu kỳ cập nhật (`1s / 2s / 3s / 5s`) và bật/tắt từng khối monitor.
  - Tùy chỉnh Terminal (**Đen thuần**, **Ubuntu**, **Matrix Green**, **Amber CRT**, **Dracula Dark**, **Solarized Dark**), kiểu chữ (`Menlo`, `Courier New`, `SF Mono`), cỡ chữ (`10–22 pt`) kèm **khung Demo xem trước trực tiếp**.

## Kết nối từ xa tới Server cá nhân

1. **Tailscale (Khuyên dùng — xuyên NAT/CGNAT, không cần mở port router)**
   - Cài Tailscale trên server Linux (`curl -fsSL https://tailscale.com/install.sh | sh && sudo tailscale up`) và trên iPhone.
   - Nhập IP `100.x.y.z` vào PocketOps và bật **Tunnel VNC qua SSH**.
2. **Mở port Router + DDNS**
   - Chỉ cần port-forward cổng SSH (ví dụ ngoài `2222` → trong `22`) trên router; giữ VNC (`5900`/`5901`) ở `127.0.0.1` và bật **Tunnel VNC qua SSH**.

## License & Copyright

Copyright (c) 2026 **HHNiOS**. Released under the [MIT License](LICENSE).
