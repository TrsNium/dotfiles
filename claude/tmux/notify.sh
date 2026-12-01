#!/bin/bash
# Claude Code hook: macOS notification that names the tmux pane it came from.
# Usage: notify.sh <fallback message>  (Notification events carry their own message on stdin)
msg=$(jq -r '.message // empty' 2>/dev/null)
[ -z "$msg" ] && msg=$1

title="Claude Code"
if [ -n "$TMUX_PANE" ] && command -v tmux >/dev/null 2>&1; then
  title=$(tmux display -p -t "$TMUX_PANE" '#S:#I.#P #{s|^✳ ||:pane_title}' 2>/dev/null || echo "$title")
fi

osascript -e 'on run argv' -e 'display notification (item 1 of argv) with title (item 2 of argv)' -e 'end run' "$msg" "$title" >/dev/null 2>&1
exit 0
