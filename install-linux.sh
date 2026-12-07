#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_SCRIPT="${SCRIPT_DIR}/agent-wezterm-hooks/wezterm-agent-state.sh"
BIN_DIR="${HOME}/.local/bin"
DEST_SCRIPT="${BIN_DIR}/wezterm-agent-state.sh"
TMUX_CONF="${HOME}/.tmux.conf"

if [ ! -f "$SRC_SCRIPT" ]; then
  echo "Không tìm thấy $SRC_SCRIPT" >&2
  exit 1
fi

mkdir -p "$BIN_DIR"
cp "$SRC_SCRIPT" "$DEST_SCRIPT"
sed -i 's/\r$//' "$DEST_SCRIPT" 2>/dev/null || true
chmod +x "$DEST_SCRIPT"
echo "[OK] Đã cài đặt script tại: $DEST_SCRIPT"

if [ -f "$TMUX_CONF" ]; then
  if grep -Eq '^[[:space:]]*set(-option)?[[:space:]]+-g[[:space:]]+allow-passthrough[[:space:]]+on' "$TMUX_CONF"; then
    echo "[OK] ~/.tmux.conf đã có 'allow-passthrough on'."
  else
    printf '\n# Cho phép OSC 1337 SetUserVar đi xuyên tmux về WezTerm\nset -g allow-passthrough on\n' >> "$TMUX_CONF"
    echo "[OK] Đã thêm 'set -g allow-passthrough on' vào $TMUX_CONF"
  fi
else
  printf '# Cho phép OSC 1337 SetUserVar đi xuyên tmux về WezTerm\nset -g allow-passthrough on\n' > "$TMUX_CONF"
  echo "[OK] Đã tạo $TMUX_CONF với 'set -g allow-passthrough on'"
fi

if [ -n "${TMUX:-}" ] && command -v tmux >/dev/null 2>&1; then
  tmux source-file "$TMUX_CONF" 2>/dev/null || true
  echo "[OK] Đã reload tmux config."
fi

cat <<'EOF'

Bước tiếp theo (nếu dùng Claude Code):
  Gộp nội dung file agent-wezterm-hooks/claude-hooks-snippet.json vào ~/.claude/settings.json

Test nhanh ngay trong tab SSH WezTerm:
  ~/.local/bin/wezterm-agent-state.sh running demo-agent && sleep 2 && ~/.local/bin/wezterm-agent-state.sh done demo-agent
EOF
