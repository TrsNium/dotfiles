# Claude Code × tmux

Shows Claude Code state in tmux (see `tmux/.tmux.conf`).

- Tabs: `▲` per pane waiting for permission, `●` per pane with an unread reply, `✗` on API error, then the session title
- Pane border: state, session name (e.g. `my-app-3f`), context usage
- Status right: account usage (`5h` / `7d` when Claude Code reports them)
- `prefix W`: jump to the next pane that needs you
- `prefix A`: popup that follows the subagents of the session in the current pane (`q` to close)

## Install

```sh
mkdir -p ~/.claude/tmux
cp claude/tmux/*.sh ~/.claude/tmux/
cp tmux/.tmux.conf ~/.tmux.conf
```

Merge `claude/settings.tmux.json` into `~/.claude/settings.json` (it holds only the
`statusLine` and the hooks these scripts need; append to existing hook arrays instead of
replacing them). Then detach and attach tmux again so `focus-events` takes effect.

Requires tmux 3.3+ and `jq`.

## Caveats

- The session name and the subagent popup read Claude Code's internal files
  (`~/.claude/sessions/<pid>.json`, `<transcript>/subagents/*.meta.json`). They are not
  documented and may change; the border falls back to the terminal title.
- `rate_limits` is only sent for some plans; the usage segment stays empty otherwise.
