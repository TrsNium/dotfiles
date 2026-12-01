#!/bin/bash
# Claude Code statusLine: push context % (per pane) and account usage (global) into tmux
# user options, then print the caveman badge.
input=$(cat)

color_for() {
  if [ "$1" -ge 80 ]; then echo red
  elif [ "$1" -ge 50 ]; then echo yellow
  else echo '#9fa3b5'; fi
}

# Several sessions write the same global usage. A session that has been idle may hold an
# older reading, so keep the reading with the later reset time, and the higher value when
# the reset time is the same. Drop a reading whose reset time has passed.
merge() { # new_pct new_reset old_pct old_reset now -> "pct reset" or ""
  local np=$1 nr=$2 op=$3 or=$4 now=$5
  [ -n "$or" ] && [ "$or" -le "$now" ] && op= && or=
  if [ "$nr" = "-" ]; then [ -n "$or" ] && echo "$op $or"; return; fi
  if [ -z "$or" ] || [ "$nr" -gt "$or" ]; then echo "$np $nr"
  elif [ "$nr" -eq "$or" ] && [ "$np" -gt "$op" ]; then echo "$np $nr"
  else echo "$op $or"; fi
}

usage_part() { # label pct reset date_format
  [ -z "$2" ] && return
  printf '#[fg=%s]%s %s%% ↻%s#[default]  ' "$(color_for "$2")" "$1" "$2" "$(date -r "$3" "+$4")"
}

if [ -n "$TMUX_PANE" ] && command -v tmux >/dev/null 2>&1; then
  IFS=$'\t' read -r sid transcript ctx p5 r5 p7 r7 < <(jq -r '[(.session_id // "-"), (.transcript_path // "-")] + ([
      .context_window.used_percentage,
      .rate_limits.five_hour.used_percentage, .rate_limits.five_hour.resets_at,
      .rate_limits.seven_day.used_percentage, .rate_limits.seven_day.resets_at
    ] | map(if type == "number" then floor else "-" end)) | @tsv' <<<"$input")

  # Claude Code's short session name (e.g. my-app-3f) is not in the statusline input. It is
  # in the session registry, which is internal and may change; tmux falls back to the title.
  reg="$HOME/.claude/sessions/${CLAUDE_PID:-none}.json"
  [ -f "$reg" ] || reg=$(grep -l "\"$sid\"" "$HOME"/.claude/sessions/*.json 2>/dev/null | head -1)
  name=
  # A regex instead of a second jq call: the script is cancelled if it outlives the next update.
  [ -n "$reg" ] && [[ $(<"$reg") =~ \"name\":\ *\"([^\"]*)\" ]] && name=${BASH_REMATCH[1]}
  IFS='|' read -r o5 or5 o7 or7 < <(tmux display -p -t "$TMUX_PANE" '#{@cc_5h}|#{@cc_5h_reset}|#{@cc_7d}|#{@cc_7d_reset}')

  now=$(date +%s)
  read -r f5 fr5 <<<"$(merge "$p5" "$r5" "$o5" "$or5" "$now")"
  read -r f7 fr7 <<<"$(merge "$p7" "$r7" "$o7" "$or7" "$now")"
  usage="$(usage_part 5h "$f5" "$fr5" %H:%M)$(usage_part 7d "$f7" "$fr7" '%m/%d %H:%M')"

  # Idle sessions can report 0 until their next API response; 0 says nothing either way.
  ctx_str=
  [ "$ctx" != "-" ] && [ "$ctx" -gt 0 ] && ctx_str="#[fg=$(color_for "$ctx")]ctx ${ctx}%#[default]"

  tmux set -p -t "$TMUX_PANE" @cc_ctx "$ctx_str" \; set -p -t "$TMUX_PANE" @cc_name "$name" \; \
    set -p -t "$TMUX_PANE" @cc_transcript "${transcript#-}" \; \
    set -g @cc_5h "$f5" \; set -g @cc_5h_reset "$fr5" \; \
    set -g @cc_7d "$f7" \; set -g @cc_7d_reset "$fr7" \; \
    set -g @cc_usage "$usage" 2>/dev/null
fi

# The caveman plugin path contains a version hash that changes on update.
badge=$(ls -t "$HOME"/.claude/plugins/cache/caveman/caveman/*/hooks/caveman-statusline.sh 2>/dev/null | head -1)
[ -n "$badge" ] && bash "$badge"
exit 0
