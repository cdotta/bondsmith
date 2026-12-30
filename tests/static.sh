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
  skills/setup/SKILL.md skills/check/SKILL.md skills/orchestrate/SKILL.md skills/status/SKILL.md skills/handoff/SKILL.md
  agents/checker.md
  templates/config.md templates/board.md templates/brief.md templates/start templates/watch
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
has "$T/board.md" '## Live'; lacks "$T/board.md" '## Finished'
[ "$(count "$T/board.md" 'task | repo | worktree | session | state | round | waiting on | next | updated | notes')" = 1 ] \
  || fail "templates/board.md needs the board columns once, under Live"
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
# Closed rows leave the board for an archive nothing reads by default; an old Finished table moves there once.
for h in 'move the row from `## Live` to the end of `orchestrator/board-archive.md`, unchanged. If the archive does not exist, write it first with this header and nothing else:' \
  '   | task | repo | worktree | session | state | round | waiting on | next | updated | notes |' \
  'The archive only grows, so never read it whole: to append, run `wc -l orchestrator/board-archive.md`, Read the archive from that line on' \
  'If the board still has a `## Finished` section (boards made before the archive), move its rows to the archive as in "Closing" step 2, then delete the section; this happens once.' \
  'Search it, with Grep for the task id, only when the user names a task that is not on the board; never read it whole.' \
  'and `orchestrator/tasks/<task-id>/` must not exist: a closed task keeps its folder after its row leaves the board.' \
  'Only you write `orchestrator/board.md`, `orchestrator/board-archive.md` and the `brief.md` files.' \
  'Bash(wc -l orchestrator/board-archive.md)'; do has "$O" "$h"; done
for f in status check handoff; do lacks "$ROOT/skills/$f/SKILL.md" 'board-archive'; done
lacks "$ROOT/skills/status/SKILL.md" 'Finished'
# handoff: write touches one file only, resume touches none, and the file's sections come in a fixed order.
HO="$ROOT/skills/handoff/SKILL.md"
for h in 'name: handoff' 'If the mode is neither `write` nor `resume`' \
  'The **newest** is the one with the latest date in its name; among files with the same date, the one modified last.' \
  'use the first of `resume-<YYYY-MM-DD>-2.md`, `-3.md`, and so on that does not' \
  'Write mode writes one file, the new hand-over file, and nothing else. It saves, updates and deletes no memory, and leaves `orchestrator/board.md`' \
  'Resume mode is read-only: it writes no file, no board and no memory' \
  'Do "Check first", then make your first reply these three parts, in this order: (1) what changed since this file was written, (2) the user'"'"'s to-do list, (3) what is blocked by the user.' \
  'If it lists nothing, say there is no hand-over file'; do has "$HO" "$h"; done
# resume runs "Check first" in a read-only subagent and keeps only its per-item summary.
for h in 'The commands of "Check first" run in a subagent, so their output stays out of this session; only its summary comes back.' \
  '3. Spawn one `general-purpose` agent for the file'"'"'s "Check first". Its prompt is this text and nothing else' \
  '   - Write no file, no board and no memory. Post, merge, push, message, start or stop nothing.' \
  '   - An item whose step would change something: do not do it; return it as the step to take.' \
  '   - Read only what an item needs. Return no command output, no review or comment bodies, and no file contents.' \
  '   <n>. Asked: <what the item asked, in one line>' \
  '      Found: <what it showed, against the file'"'"'s state, in at most two lines>' \
  '      Do: <the step the file names for that answer, or "nothing">' \
  '   Begin the Do line with "NOW:" when the step should not wait for the user'"'"'s next message' \
  'the steps marked `NOW:` first'; do has "$HO" "$h"; done
has "$HO" 'Narrow means: it asks only for the fields the answer needs (for `gh`, `--json <fields>` with `--jq`, and no review or comment bodies unless the item is about them); its output is bounded to a few lines'
has "$HO" 'a read of a channel or thread asks only for messages after this file'"'"'s time.'
awk '/^   ## Standing rules$/ {a=NR} /^   ## Check first$/ {b=NR} /^   ## State per ticket$/ {c=NR} /^   ## The user'"'"'s to-do list$/ {d=NR}
  /^   ## Blocked by the user$/ {e=NR} /^   ## Waiting on others$/ {f=NR} /^   ## Where things are$/ {g=NR}
  END {exit !(a && a<b && b<c && c<d && d<e && e<f && f<g)}' "$HO" || fail "handoff: the hand-over file's sections are missing or out of order"
awk '/^   1\. \*\*What changed since the file was written\*\*/ {a=NR} /^   2\. \*\*The user'"'"'s to-do list:\*\*/ {b=NR} /^   3\. \*\*Blocked by the user:\*\*/ {c=NR}
  END {exit !(a && a<b && b<c)}' "$HO" || fail "handoff: resume's three reply parts are missing or out of order"
sh -n "$T/start" || fail "templates/start is not valid sh"
sh -n "$T/watch" || fail "templates/watch is not valid sh"

# watch: fires for a blocked worker the board shows waiting on worker, and
# ignores one waiting on the user or finished.
if command -v jq >/dev/null 2>&1; then
  W="$(mktemp -d)"
  mkdir -p "$W/h/orchestrator" "$W/bin"
  cp "$T/watch" "$W/h/orchestrator/watch"
  # The Finished table is the shape of a board made before the archive.
  { awk '{print} /^## Live/ {print_rows=1}
    print_rows && /^\|---/ {print "| t-1 | h | /x | s | running | 0 | worker | wait | 2026 | |"; print "| t-2 | h | /x | s | needs-user | 0 | user | answer | 2026 | |"; print_rows=0}' "$T/board.md"
    printf '\n## Finished\n\n| task | waiting on |\n|---|---|\n| t-9 | worker |\n'; } > "$W/h/orchestrator/board.md"
  printf '#!/bin/sh\ncat "%s/agents.json"\n' "$W" > "$W/bin/claude"; chmod +x "$W/bin/claude"
  watch_for() { # watch_for <agents json>: prints what watch printed within 2 seconds
    echo "$1" > "$W/agents.json"
    PATH="$W/bin:$PATH" sh "$W/h/orchestrator/watch" > "$W/out" & local p=$!
    sleep 2; kill "$p" 2>/dev/null || true; wait "$p" 2>/dev/null || true; cat "$W/out"
  }
  [ "$(watch_for '[{"name":"t-2","state":"blocked"},{"name":"t-1","state":"blocked"}]')" = "t-1 blocked" ] || fail "watch did not report blocked t-1"
  [ -z "$(watch_for '[{"name":"t-2","state":"blocked"},{"name":"t-9","state":"blocked"},{"name":"t-1","state":"working"}]')" ] \
    || fail "watch fired for a task not waiting on its worker"
  rm -rf "$W"
else
  echo "SKIP: watch behaviour (no jq)"
fi

echo "PASS: static"
