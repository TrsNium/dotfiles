#!/bin/bash
# Claude Code hook: record this pane's Claude state in the tmux pane option @cc_state.
# Usage: state.sh idle|run|wait|done|err|clear
input=$(cat)
[ -n "$TMUX_PANE" ] || exit 0
command -v tmux >/dev/null 2>&1 || exit 0
pane=$TMUX_PANE
state=$1

case "$state" in
  clear)
    tmux set -p -t "$pane" -u @cc_state \; set -p -t "$pane" -u @cc_ctx \; set -p -t "$pane" -u @cc_name \; set -p -t "$pane" -u @cc_transcript \; set -p -t "$pane" -u @cc_wait_tool 2>/dev/null
    exit 0 ;;
  wait)
    tool=$(jq -r '.tool_name // empty' <<<"$input" 2>/dev/null)
    if [ -n "$tool" ]; then
      tmux set -p -t "$pane" @cc_state wait \; set -p -t "$pane" @cc_wait_tool "$tool" 2>/dev/null
    else
      tmux set -p -t "$pane" @cc_state wait 2>/dev/null
    fi
    exit 0 ;;
  run)
    # A permission prompt stays open while parallel tool calls and subagents finish.
    # Only a new prompt, or the main agent's call of the tool that asked, ends the wait.
    IFS='|' read -r cur wait_tool < <(tmux display -p -t "$pane" '#{@cc_state}|#{@cc_wait_tool}')
    if [ "$cur" = wait ]; then
      IFS=$'\t' read -r event agent tool < <(jq -r '[.hook_event_name, (.agent_id // "-"), (.tool_name // "-")] | @tsv' <<<"$input")
      if [ "$event" != UserPromptSubmit ]; then
        [ "$agent" != "-" ] && exit 0
        [ -n "$wait_tool" ] && [ "$tool" != "$wait_tool" ] && exit 0
      fi
    fi ;;
  done)
    # A reply in the pane you are looking at is already read.
    seen=$(tmux display -p -t "$pane" '#{&&:#{pane_active},#{&&:#{window_active},#{session_attached}}}')
    [ "$seen" = 1 ] && state=idle ;;
esac
tmux set -p -t "$pane" @cc_state "$state" \; set -p -t "$pane" -u @cc_wait_tool 2>/dev/null
exit 0
