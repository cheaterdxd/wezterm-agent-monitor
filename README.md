# WezTerm Agent Monitor

Bộ cấu hình **WezTerm tối ưu hiệu năng cho Windows** kết hợp **Agent Monitor Dashboard** theo thời gian thực để theo dõi trạng thái nhiều CLI Agent (`agy` CLI, `PI Agent`, `Claude Code`, `Gemini CLI`, `Codex`...) cả trên máy local lẫn từ xa qua SSH / `tmux`.

---

## Tính năng chính

- **Nhẹ & mát máy trên Windows:** Ép `front_end = "WebGpu"` + `webgpu_power_preference = "LowPower"`, giới hạn `max_fps = 60`, `animation_fps = 1`, tắt toàn bộ hiệu ứng làm mờ/trong suốt.
- **Giao diện Flat 2D Dark-Mode (Teal accent):** Nền `#0f1419`, tắt thanh tab mặc định rườm rà (`use_fancy_tab_bar = false`).
- **4 màu trạng thái tách biệt rõ ràng (không Toast/Notify làm phiền):**
  - `[! WAIT]` — **Đỏ (`#dc2626`)**: Agent đang chờ duyệt lệnh / nhập input
  - `[▶ RUN]` — **Teal (`#0f766e`)**: Agent đang chạy
  - `[✓ DONE]` — **Tím Violet (`#6d28d9`)**: Agent đã hoàn thành
  - `[○ IDLE]` — **Xám Slate (`#1e293b`)**: Đang chờ phiên mới
- **Agent Monitor Dashboard tương tác ([`agent-dashboard/dashboard.mjs`](agent-dashboard/dashboard.mjs)):**
  - Chia sidebar 30% màn hình (`Ctrl+Shift+D`) hoặc mở tab riêng (`Leader + d`) để quan sát toàn bộ Agent tab xuyên suốt các cửa sổ WezTerm.
  - Tự co giãn layout theo độ rộng pane (dạng thẻ 2 dòng cho sidebar hẹp, dạng bảng đầy đủ cột cho tab rộng).
  - Bấm phím số `1`–`9` hoặc `↑`/`↓` + `Enter` để nhảy thẳng tới tab Agent cần xử lý.
- **Tích hợp sẵn cho nhiều CLI Agent:**
  - **`agy` CLI (Windows):** Lifecycle hooks qua `hooks.json` + `wezterm-agy-hook.ps1` (khớp theo `cwd`).
  - **`PI Agent`:** Extension TypeScript tự động nạp tại `~/.pi/agent/extensions/wezterm-agent-status.ts` (phát `OSC 1337 SetUserVar`).
  - **SSH / Linux / `tmux` / Claude Code:** Script `wezterm-agent-state.sh` hỗ trợ tự bọc `tmux` passthrough và phát hiện TTY đích.

---

## Cấu trúc thư mục

```text
.
├── wezterm/
│   └── .wezterm.lua                     # Cấu hình WezTerm portable (đọc SSH từ local.lua)
├── agent-dashboard/
│   └── dashboard.mjs                    # TUI Agent Monitor (Node.js thuần, không dependency)
├── integrations/
│   ├── agy/
│   │   ├── hooks.json                   # Cấu hình lifecycle hook cho agy CLI
│   │   └── wezterm-agy-hook.ps1         # Script cập nhật trạng thái agy theo cwd
│   └── pi/
│       └── wezterm-agent-status.ts      # Extension auto-discovery cho PI Agent
├── agent-wezterm-hooks/
│   ├── wezterm-agent-state.sh           # Script gửi OSC 1337 cho máy Linux (hỗ trợ tmux)
│   ├── claude-hooks-snippet.json        # Mẫu hook cho Claude Code (~/.claude/settings.json)
│   └── README.md                        # Hướng dẫn chi tiết cho máy Linux
├── install-windows.ps1                  # Cài đặt tự động trên Windows
└── install-linux.sh                     # Cài đặt tự động trên Linux (máy B)
```

---

## Cài đặt nhanh

### 1. Trên máy Windows (máy A)
Yêu cầu: [WezTerm](https://wezfurlong.org/wezterm/) và [Node.js](https://nodejs.org/) (để chạy Dashboard).

```powershell
git clone https://github.com/cheaterdxd/wezterm-agent-monitor.git
cd wezterm-agent-monitor

# Cài đặt toàn bộ (backup .wezterm.lua cũ tự động)
.\install-windows.ps1 -SshUser your-user -SshHost your-linux-host
```

Tùy chọn thêm:
- `-DryRun`: Xem trước các thao tác mà không ghi file.
- `-SkipAgy`: Bỏ qua cài hook cho `agy` CLI.
- `-SkipPi`: Bỏ qua cài extension cho `PI Agent`.

Sau khi cài, bạn có thể đổi thông tin SSH bất kỳ lúc nào tại `%USERPROFILE%\.config\wezterm-agent-monitor\local.lua`:

```lua
return {
  ssh_user = 'your-user',
  ssh_host = 'your-linux-host',
}
```

### 2. Trên máy Linux từ xa (máy B - qua SSH / `tmux`)

```bash
git clone https://github.com/cheaterdxd/wezterm-agent-monitor.git
cd wezterm-agent-monitor
chmod +x install-linux.sh
./install-linux.sh
```

Script sẽ cài `wezterm-agent-state.sh` vào `~/.local/bin/` và bật `set -g allow-passthrough on` trong `~/.tmux.conf`. Nếu dùng Claude Code, gộp thêm [`agent-wezterm-hooks/claude-hooks-snippet.json`](agent-wezterm-hooks/claude-hooks-snippet.json) vào `~/.claude/settings.json`.

---

## Phím tắt

| Tổ hợp phím | Chức năng |
| :--- | :--- |
| **`Ctrl+Shift+D`** | Chia 30% bên phải mở **Agent Monitor Dashboard** |
| **`Ctrl+Shift+Space` rồi `d`** | Mở **Agent Monitor Dashboard** trong một tab riêng |
| **`Ctrl+Shift+A`** | Mở nhanh tab **Agent SSH** tới máy Linux đã cấu hình |
| **`Ctrl+Shift+Space`** | Leader key cho các thao tác chia pane / tab / `lazygit` / `hx` |

**Bên trong Agent Monitor Dashboard:**
- `1`–`9` hoặc `↑`/`↓` (`j`/`k`) + `Enter`: Chuyển ngay sang tab Agent tương ứng
- `s`: Đổi kiểu sắp xếp (`urgency` ưu tiên `waiting > running > done > idle` hoặc theo số tab)
- `f`: Lọc chỉ hiển thị tab đang chạy/chờ duyệt hoặc tất cả
- `q`: Đóng Dashboard

---

## Test nhanh tại local (PowerShell)

Mở tab WezTerm bất kỳ và chạy thử chuỗi mô phỏng trạng thái `running` -> `waiting` -> `done`:

```powershell
function Set-WezUserVar($k,$v){ $b=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($v)); Write-Host -NoNewline ("$([char]27)]1337;SetUserVar=$k=$b$([char]7)") }
Set-WezUserVar IS_AGENT 1; Set-WezUserVar AGENT_NAME "demo-agent"; Set-WezUserVar AGENT_STATE running
Start-Sleep -Seconds 2; Set-WezUserVar AGENT_STATE waiting
Start-Sleep -Seconds 2; Set-WezUserVar AGENT_STATE done
```
