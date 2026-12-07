# WezTerm Agent State Hooks (Máy Linux / Máy B)

Bộ script và cấu hình mẫu giúp CLI Agent (Claude Code, Gemini CLI, Codex...) chạy trên máy Linux từ xa qua SSH (hoặc trong `tmux`) gửi trạng thái `running` / `waiting` / `done` theo thời gian thực về WezTerm trên Windows qua chuỗi `OSC 1337 SetUserVar`.

---

## 1. Cài đặt trên máy Linux (máy B)

Copy file `wezterm-agent-state.sh` sang máy B (ví dụ dùng `scp` từ Windows hoặc copy thủ công):

```bash
mkdir -p ~/.local/bin
# Sau khi copy wezterm-agent-state.sh vào ~/.local/bin/
chmod +x ~/.local/bin/wezterm-agent-state.sh
```

> Lưu ý: Đảm bảo file dùng line-ending **LF** (`\n`). Nếu copy qua clipboard Windows, có thể chạy `sed -i 's/\r$//' ~/.local/bin/wezterm-agent-state.sh`.

---

## 2. Bật Passthrough nếu dùng `tmux`

Nếu bạn chạy Agent bên trong `tmux` trên máy B, `tmux` cần bật `allow-passthrough` để chuỗi OSC 1337 đi xuyên qua SSH về WezTerm:

```bash
echo 'set -g allow-passthrough on' >> ~/.tmux.conf
tmux source-file ~/.tmux.conf
```

*(Script `wezterm-agent-state.sh` tự động phát hiện biến `$TMUX` và bọc chuỗi `\033Ptmux;...\033\\`.)*

---

## 3. Cấu hình Hook cho Claude Code (`~/.claude/settings.json`)

Mở `~/.claude/settings.json` trên máy B và gộp nội dung trong `claude-hooks-snippet.json` vào:

- `UserPromptSubmit` -> `wezterm-agent-state.sh running`
- `Notification` -> `wezterm-agent-state.sh waiting`
- `Stop` -> `wezterm-agent-state.sh done`

Mặc định script sẽ lấy tên thư mục dự án hiện tại (`basename "$PWD"`) làm `AGENT_NAME`, hoặc dùng biến môi trường `WEZTERM_AGENT_NAME` nếu bạn đặt sẵn.

---

## 4. Test nhanh trên máy Linux (máy B)

Chạy thử trong một tab WezTerm đang SSH sang máy B:

```bash
~/.local/bin/wezterm-agent-state.sh running my-project
sleep 2
~/.local/bin/wezterm-agent-state.sh waiting my-project
sleep 2
~/.local/bin/wezterm-agent-state.sh done my-project
```

---

## 5. Đổi User / Host máy B trong WezTerm (Windows)

Nếu cần đổi user hoặc IP/hostname SSH của Agent Profile (`Ctrl+Shift+A` và Launch Menu), tạo hoặc sửa file `%USERPROFILE%\.config\wezterm-agent-monitor\local.lua`:

```lua
return {
  ssh_user = 'your-user',
  ssh_host = 'your-linux-host',
}
```
