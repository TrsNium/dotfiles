#!/bin/bash
# tmux key binding: jump to the next Claude pane that needs you, waiting ones first,
# then ones with an unread reply.
# Usage: next.sh <client_name>
client=$1
cur=$(tmux display -p -c "$client" '#{pane_id}')

for want in wait done err; do
  panes=$(tmux list-panes -a -F "#{?#{==:#{@cc_state},$want},#{pane_id},}" | grep .)
  [ -z "$panes" ] && continue
  next=$(printf '%s\n' "$panes" | awk -v c="$cur" 'found { print; exit } $0 == c { found = 1 }')
  [ -z "$next" ] && next=$(printf '%s\n' "$panes" | head -1)
  tmux switch-client -c "$client" -t "$next" \; select-window -t "$next" \; select-pane -t "$next"
  exit 0
done
tmux display-message -c "$client" "待っている Claude はありません"
