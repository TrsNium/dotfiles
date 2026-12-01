#!/bin/bash
# tmux popup: follow what the subagents of the Claude session in a pane are doing.
# Usage: subagents.sh [pane_id]   (q to close)
# display-popup does not expand formats in its command, so by default ask tmux for the
# pane under the popup.
pane=$1
[[ $pane == %* ]] || pane=$(tmux display -p '#{pane_id}')
transcript=$(tmux display -p -t "$pane" '#{@cc_transcript}')
if [ -z "$transcript" ]; then
  echo "このペインの Claude のセッションが分かりません (statusline がまだ動いていない)。"
  read -rsn1; exit 0
fi
dir="${transcript%.jsonl}/subagents"

trap 'kill 0 2>/dev/null' EXIT
recent_minutes=10

# One line per tool call or text block. Thinking and successful tool results are left out.
render='
  select(.type == "assistant" or .type == "user")
  | .message.content | select(type == "array") | .[]
  | if .type == "tool_use" then
      "\u001b[36m→ \(.name)\u001b[0m " + (.input
        | (.description // .command // .file_path // .path // .pattern // .url // .query // .prompt // tostring)
        | tostring | gsub("\\s+"; " ") | .[0:150])
    elif .type == "text" then "\u001b[2m" + (.text | gsub("\\s+"; " ") | .[0:200]) + "\u001b[0m"
    elif .type == "tool_result" and .is_error == true then "\u001b[31m✗ ツールがエラー\u001b[0m"
    else empty end
  | "\($tag) " + .'

render_file() { # jsonl tag
  jq -r --arg tag "$2" "$render" "$1" 2>/dev/null
}

follow() { # jsonl tag tail_start ("+1" from the top, "0" from the end)
  tail -n "$3" -F "$1" 2>/dev/null | jq --unbuffered -r --arg tag "$2" "$render" 2>/dev/null &
}

printf '\033[1mサブエージェント: %s\033[0m  (q で閉じる)\n\n' \
  "$(tmux display -p -t "$pane" '#{?@cc_name,#{@cc_name},#{pane_title}}')"

seen=" "      # agents handled at open or being followed
finished=" "  # agents already reported as finished; never polled again
first=1
shown=0
while :; do
  pending=()
  for meta in "$dir"/agent-*.meta.json; do
    [ -f "$meta" ] || continue
    id=$(basename "$meta" .meta.json)
    [ "${finished#* $id }" = "$finished" ] && pending+=("$meta")
  done

  # One jq call per tick for all agents that are still running or new.
  if [ ${#pending[@]} -gt 0 ]; then
    while IFS=$'\t' read -r meta is_finished type desc; do
      id=$(basename "$meta" .meta.json)
      jsonl="${meta%.meta.json}.jsonl"
      tag=$(printf '\033[33m[%s %s]\033[0m' "$type" "${id:6:4}")

      if [ "${seen#* $id }" = "$seen" ]; then
        seen="$seen$id "
        if [ $first = 1 ] && [ "$is_finished" = true ]; then
          # At open, show only agents that finished in the last few minutes.
          finished="$finished$id "
          [ -n "$(find "$jsonl" -mmin -$recent_minutes 2>/dev/null)" ] || continue
          echo "$tag ▶ $desc"
          render_file "$jsonl" "$tag" | tail -n 5
          echo "$tag ■ 完了"; echo
          shown=1
          continue
        fi
        echo "$tag ▶ $desc"
        shown=1
        if [ $first = 1 ]; then
          render_file "$jsonl" "$tag" | tail -n 20
          follow "$jsonl" "$tag" 0
        else
          follow "$jsonl" "$tag" +1
        fi
      fi

      if [ "$is_finished" = true ]; then
        sleep 0.3  # let the follower print the last lines first
        echo "$tag ■ 完了"; echo
        finished="$finished$id "
      fi
    done < <(jq -r '[input_filename, (.finished // false), (.agentType // "agent"),
                     (.description // "" | gsub("\\s+"; " "))] | @tsv' "${pending[@]}" 2>/dev/null)
  fi

  if [ $first = 1 ] && [ $shown = 0 ]; then
    echo "動いているサブエージェントはありません。起動すると、ここに流れます。"
  fi
  first=0
  read -rsn1 -t 1 key && [ "$key" = q ] && exit 0
done
