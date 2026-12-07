#!/usr/bin/env bash
set -euo pipefail

# Phát OSC 1337 SetUserVar để báo trạng thái CLI Agent về WezTerm (hỗ trợ cả tmux passthrough).
# Cách dùng: wezterm-agent-state.sh <running|waiting|done|idle> [agent_name]

if [ "$#" -lt 1 ]; then
  echo "Usage: $0 <running|waiting|done|idle> [agent_name]" >&2
  exit 1
fi

state="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
case "$state" in
  running|waiting|done|idle) ;;
  *)
    echo "Invalid state '$1'. Expected one of: running, waiting, done, idle" >&2
    exit 1
    ;;
esac

agent_name="${2:-${WEZTERM_AGENT_NAME:-$(basename "$PWD")}}"

# Chọn TTY đích để hook vẫn hoạt động ngay cả khi stdout bị redirect/capture
resolve_tty() {
  if [ -w /dev/tty ]; then
    printf '/dev/tty'
    return 0
  fi

  if [ -n "${TMUX:-}" ] && [ -n "${TMUX_PANE:-}" ] && command -v tmux >/dev/null 2>&1; then
    local pane_tty
    pane_tty="$(tmux display-message -t "$TMUX_PANE" -p '#{pane_tty}' 2>/dev/null || true)"
    if [ -n "$pane_tty" ] && [ -w "$pane_tty" ]; then
      printf '%s' "$pane_tty"
      return 0
    fi
  fi

  printf '/dev/stdout'
}

TARGET_TTY="$(resolve_tty)"

b64_encode() {
  printf '%s' "$1" | base64 | tr -d '\r\n'
}

emit_user_var() {
  local key="$1"
  local val="$2"
  local encoded osc
  encoded="$(b64_encode "$val")"
  osc="$(printf '\033]1337;SetUserVar=%s=%s\007' "$key" "$encoded")"

  if [ -n "${TMUX:-}" ]; then
    printf '\033Ptmux;\033%s\033\\' "$osc" > "$TARGET_TTY"
  else
    printf '%s' "$osc" > "$TARGET_TTY"
  fi
}

# Gửi IS_AGENT và AGENT_NAME trước, rồi gửi AGENT_STATE cuối cùng để WezTerm
# đọc đủ tên project/agent khi sự kiện user-var-changed kích hoạt Toast.
emit_user_var "IS_AGENT" "1"
if [ -n "$agent_name" ]; then
  emit_user_var "AGENT_NAME" "$agent_name"
fi
emit_user_var "AGENT_STATE" "$state"
