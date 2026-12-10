#!/usr/bin/env bash
# Usage: bash tests/static.sh [path...]   (paths limit the existence check; default all)
set -euo pipefail
source "$(dirname "$0")/lib.sh"

command claude plugin validate "$ROOT" --strict >/dev/null || fail "claude plugin validate --strict"

if [ -n "${BONDSMITH_PRIVATE_NAMES:-}" ]; then
  if grep -rniE --exclude-dir=.git --exclude-dir=.smoke -- "$BONDSMITH_PRIVATE_NAMES" "$ROOT"; then
    fail "private names found"
  fi
else
  echo "SKIP: private-name check"
fi

FILES=(
  .claude-plugin/plugin.json .claude-plugin/marketplace.json .gitignore README.md LICENSE
  skills/setup/SKILL.md skills/check/SKILL.md skills/orchestrate/SKILL.md skills/status/SKILL.md
  agents/checker.md
  templates/config.md templates/board.md templates/brief.md templates/start templates/watch templates/view
  tests/lib.sh tests/static.sh tests/setup.sh tests/check.sh tests/e2e.sh
)
[ $# -gt 0 ] && FILES=("$@")
for f in "${FILES[@]}"; do [ -e "$ROOT/$f" ] || fail "missing $f"; done

T="$ROOT/templates"
for f in config board; do
  [ "$(head -n1 "$T/$f.md" 2>/dev/null)" = "format: 1" ] || fail "templates/$f.md line 1 is not format: 1"
done
for h in '## Repos' '## Workers' '## Catalogue' \
  'name | path | owns | base | worktree dir | review steps' \
  'worker model | checker model | permission mode | allowed tools | extra settings | max check rounds | orchestrator name | orchestrator model' \
  'file | send when | validate'; do has "$T/config.md" "$h"; done
for h in '## Live' '## Finished'; do has "$T/board.md" "$h"; done
[ "$(count "$T/board.md" 'task | repo | worktree | session | state | round | waiting on | next | updated | notes')" = 2 ] \
  || fail "templates/board.md needs the board columns under both headings"
for h in '## Goal' '## Done when' '## Read first' '## Checked against' \
  '## Facts and decisions' '## Ask first' '## Worker rules' \
  'You never mark the task complete' 'overwrite report.md first' 'Never merge a PR'; do has "$T/brief.md" "$h"; done
[ "$(count "$T/brief.md" '<orchestrator name>')" = 1 ] || fail "templates/brief.md needs <orchestrator name> exactly once"
for h in 'exec claude' '--autocompact 200000' '/bondsmith:orchestrate $task' 'hasTrustDialogAccepted' "plugin_dir='<plugin root>'"; do has "$T/start" "$h"; done
O="$ROOT/skills/orchestrate/SKILL.md"
# Review step markers reach the brief as written; the checker skips (independent) steps.
has "$O" 'copied unchanged, markers such as ` (worker)` and ` (independent)` included'
has "$ROOT/agents/checker.md" 'A step marked `(independent)` you do not run and you return no line for'
has "$ROOT/agents/checker.md" 'tools: Bash, Read, Grep, Glob, Skill'
O="$ROOT/skills/orchestrate/SKILL.md"
# Review step markers reach the brief as written; the checker skips (independent) steps.
has "$O" 'copied unchanged, markers such as ` (worker)` and ` (independent)` included'
has "$ROOT/agents/checker.md" 'A step marked `(independent)` you do not run and you return no line for'
has "$ROOT/agents/checker.md" 'tools: Bash, Read, Grep, Glob, Skill'
# The permission-prompt reader gets the command as a shell command, not a skill name.
for h in 'The line below is a shell command. Run it once with the Bash tool, exactly as written. Invoke no skill' \
  '   command claude logs <task-id>' \
  'Reply in at most three lines: the tool, the exact command or path it asks for, and the rule its "don'"'"'t ask again" option names, if any.'; do
  has "$O" "$h"; done
O="$ROOT/skills/orchestrate/SKILL.md"
# Review step markers reach the brief as written; the checker skips (independent) steps.
has "$O" 'copied unchanged, markers such as ` (worker)` and ` (independent)` included'
has "$ROOT/agents/checker.md" 'A step marked `(independent)` you do not run and you return no line for'
has "$ROOT/agents/checker.md" 'tools: Bash, Read, Grep, Glob, Skill'
# The permission-prompt reader gets the command as a shell command, not a skill name.
for h in 'The line below is a shell command. Run it once with the Bash tool, exactly as written. Invoke no skill' \
  '   command claude logs <task-id>' \
  'Reply in at most three lines: the tool, the exact command or path it asks for, and the rule its "don'"'"'t ask again" option names, if any.'; do
  has "$O" "$h"; done
# Late rounds continue in a fresh worker; an ordinary answer goes to the same session.
for h in '## Fresh worker' 'command claude stop <its short id>' 'with the same `--name <task-id>` and the same Workers row flags' \
  'An earlier session did this task'"'"'s work so far. Read <home>/orchestrator/tasks/<task-id>/brief.md, <home>/orchestrator/tasks/<task-id>/report.md, <home>/orchestrator/tasks/<task-id>/check.md: those files and this worktree are the whole record. Then continue the task' \
  'leaving out `, <home>/orchestrator/tasks/<task-id>/check.md` when the task has no `check.md`' \
  'set the row'"'"'s `session` as in "New task" step 9' \
  '- An answer to a question: send the worker session (name = task id) the message `The brief changed: <brief path>. Continue.`'; do
  has "$O" "$h"; done
[ "$(count "$O" 'start a fresh worker (see "Fresh worker"). Do not message the old session.')" = 2 ] \
  || fail "orchestrate: changes after validation and go-on after the round limit must both start a fresh worker"
has "$T/brief.md" 'the branch, the head commit, what is'
sh -n "$T/start" || fail "templates/start is not valid sh"
sh -n "$T/watch" || fail "templates/watch is not valid sh"
sh -n "$T/view" || fail "templates/view is not valid sh"

# watch: fires for a blocked worker the board shows waiting on worker, and
# ignores one waiting on the user or finished.
if command -v jq >/dev/null 2>&1; then
  W="$(mktemp -d)"
  mkdir -p "$W/h/orchestrator" "$W/bin"
  cp "$T/watch" "$W/h/orchestrator/watch"
  awk '{print} /^## Live/ {print_rows=1} /^## Finished/ {done_rows=1}
    print_rows && /^\|---/ {print "| t-1 | h | /x | s | running | 0 | worker | wait | 2026 | |"; print "| t-2 | h | /x | s | needs-user | 0 | user | answer a\\nb | 2026 | |"; print_rows=0}
    done_rows && /^\|---/ {print "| t-9 | h | /x | s | closed | 0 | worker | - | 2026 | |"; done_rows=0}' "$T/board.md" > "$W/h/orchestrator/board.md"
  printf '#!/bin/sh\ncat "%s/agents.json"\n' "$W" > "$W/bin/claude"; chmod +x "$W/bin/claude"
  watch_for() { # watch_for <agents json>: prints what watch printed within 2 seconds
    echo "$1" > "$W/agents.json"
    PATH="$W/bin:$PATH" sh "$W/h/orchestrator/watch" > "$W/out" & local p=$!
    sleep 2; kill "$p" 2>/dev/null || true; wait "$p" 2>/dev/null || true; cat "$W/out"
  }
  [ "$(watch_for '[{"name":"t-2","state":"blocked"},{"name":"t-1","state":"blocked"}]')" = "t-1 blocked" ] || fail "watch did not report blocked t-1"
  [ -z "$(watch_for '[{"name":"t-2","state":"blocked"},{"name":"t-9","state":"blocked"},{"name":"t-1","state":"working"}]')" ] \
    || fail "watch fired for a task not waiting on its worker"
  # view: one block per Live task with the session's state now and the report's
  # last Next line; `!` on a task that waits on the user or is blocked.
  cp "$T/view" "$W/h/orchestrator/view"
  mkdir -p "$W/h/orchestrator/tasks/t-1"
  printf '%s\n' 'State: working' 'Next: old' 'Next: push the branch' > "$W/h/orchestrator/tasks/t-1/report.md"
  echo '[{"name":"t-1","state":"working"},{"name":"t-2","state":"blocked","waitingFor":"permission"}]' > "$W/agents.json"
  PATH="$W/bin:$PATH" sh "$W/h/orchestrator/view" 0 > "$W/out"
  has "$W/out" '  t-1  session working | running, round 0, waiting on worker'
  has "$W/out" '! t-2  session blocked (permission) | needs-user, round 0, waiting on user'
  has "$W/out" '    next:   answer a\nb'
  # An interval that is not a number stops at once; sleep would fail and the loop spin.
  PATH="$W/bin:$PATH" sh "$W/h/orchestrator/view" x >/dev/null 2>&1 & p=$!
  sleep 1; ! kill "$p" 2>/dev/null || fail "view kept running with an interval that is not a number"
  grep -qE '^    worker: [0-9-]+ [0-9:]+ push the branch$' "$W/out" || fail "view lacks the report's last Next line: $(cat "$W/out")"
  lacks "$W/out" 't-9'
  echo '[{"name":"t-1","state":"blocked"}]' > "$W/agents.json"
  PATH="$W/bin:$PATH" sh "$W/h/orchestrator/view" 0 > "$W/out"
  has "$W/out" '! t-1  session blocked | running'
  has "$W/out" '! t-2  session none | needs-user'
  # A line is cut at the terminal's width, not at 80, also when it is wider.
  if command -v script >/dev/null 2>&1 && script -q /dev/null true </dev/null >/dev/null 2>&1; then
    awk -v long="$(printf 'x%.0s' $(seq 1 200))" '{ sub(/\| wait \|/, "| " long " |"); print }' \
      "$W/h/orchestrator/board.md" > "$W/b" && mv "$W/b" "$W/h/orchestrator/board.md"
    PATH="$W/bin:$PATH" script -q /dev/null sh -c "stty cols 130; sh '$W/h/orchestrator/view' 0" </dev/null | tr -d '\r' > "$W/out"
    [ "$(awk '{ if (length($0) > m) m = length($0) } END { print m }' "$W/out")" = 130 ] \
      || fail "view did not cut a long line at the terminal width of 130"
  else
    echo "SKIP: view width (no BSD script)"
  fi
  cp "$T/board.md" "$W/h/orchestrator/board.md"
  PATH="$W/bin:$PATH" sh "$W/h/orchestrator/view" 0 > "$W/out"
  has "$W/out" 'no live tasks'
  rm -rf "$W"
else
  echo "SKIP: watch and view behaviour (no jq)"
fi

echo "PASS: static"
