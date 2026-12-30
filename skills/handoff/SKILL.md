---
name: handoff
description: Hand the orchestrator's state to the next session. `write` saves a hand-over file, prompts/resume-<date>.md, from the board, the open PRs, memory and this conversation; `resume` reads the newest one, runs its "Check first" and replies with what changed, the user's to-do list and what is blocked by the user. Usage /bondsmith:handoff write|resume.
allowed-tools: Read, Bash(date *), Bash(ls -t prompts/resume-*.md), Bash(gh pr view *)
---

# Bondsmith hand-over

Mode: `$ARGUMENTS`. Run in the home repo; every path below is relative to it.

If the mode is neither `write` nor `resume`, say that the two modes are `write` (save this session's state to a new `prompts/resume-<date>.md`) and `resume` (pick up from the newest one), ask which, and stop.

A hand-over file is `prompts/resume-<suffix>.md` whose name starts with a date, `YYYY-MM-DD`, right after `resume-`. The **newest** is the one with the latest date in its name; among files with the same date, the one modified last. `ls -t prompts/resume-*.md` lists them by modification time, newest first, so the newest is the first file in that list with the latest name date.

## Write

Write mode writes one file, the new hand-over file, and nothing else. It saves, updates and deletes no memory, and leaves `orchestrator/board.md`, every `brief.md` and every `report.md` as they are.

1. Read `orchestrator/board.md`. If it does not exist, say to run `/bondsmith:setup` and stop. Read `orchestrator/config.md` for the repos and their paths.
2. Gather the state, reading only:
   - each Live row, and its `orchestrator/tasks/<task-id>/report.md`;
   - for each PR link in those reports: `gh pr view <link> --json number,title,state,headRefOid,reviewDecision,mergeStateStatus,statusCheckRollup`;
   - the memory index this session loaded (`MEMORY.md`), and the memory files it points to that bear on a Live task or on how the user wants the work done;
   - this conversation: decisions the user made, rules they set, what they asked for, and what is still open;
   - the newest hand-over file, if one exists, for its standing rules and the items still open in it.
3. Take the time once: `date '+%Y-%m-%d %H:%M %Z'`. The file is `prompts/resume-<YYYY-MM-DD>.md` with that date. If it exists, use the first of `resume-<YYYY-MM-DD>-2.md`, `-3.md`, and so on that does not.
4. Write the file in this shape, the sections in this order, each one present (write `None.` under an empty one):

   ```markdown
   # Resume: <date> (written <HH:MM> <time zone>; state as of then)

   You are continuing as the orchestrator in this home repo. Do "Check first", then make your first reply these three parts, in this order: (1) what changed since this file was written, (2) the user's to-do list, (3) what is blocked by the user. This file replaces `prompts/<the newest hand-over file before it>`.

   ## Standing rules
   ## Check first
   ## State per ticket
   ## The user's to-do list
   ## Blocked by the user
   ## Waiting on others
   ## Where things are
   ```

   Leave out the "replaces" sentence when there was no earlier file. What each section holds:
   - **Standing rules:** each rule the user set for this work that still holds, from the conversation, memory and the earlier file, one line each, with its reason when the reason is what makes it hold.
   - **Check first:** numbered. Each item is one narrow command or one file to read whose answer may have moved since now (the board, each open PR, a run, a reply awaited), and what to do for each answer you can foresee. Narrow means: it asks only for the fields the answer needs (for `gh`, `--json <fields>` with `--jq`, and no review or comment bodies unless the item is about them); its output is bounded to a few lines (a `--limit`, `head -n 20`); and a read of a channel or thread asks only for messages after this file's time.
   - **State per ticket:** one `### <ticket or task id> (<what it is, in a few words>)` per ticket or Live task: what is merged, what is open with its head commit and checks, what the user decided and when, and what is still open and with whom.
   - **The user's to-do list:** numbered, most urgent first; each item says what it unblocks.
   - **Blocked by the user:** numbered; each item is a decision or a yes the user owes, with the options and your pick.
   - **Waiting on others:** who, and what they owe.
   - **Where things are:** the board, the task files, plans, pages and other files the next session will reach for, as paths or links.

   In every section: write each ticket, PR and run number with what it is, for example "PR #12 (retries on timeout)". Write dates as dates, never "today" or "yesterday". Write what you know as of now, and "not checked" for what you did not check. Name where a secret is kept, never the secret itself.
5. Tell the user, in two lines: the file's path, and that the next session starts with `/bondsmith:handoff resume`.

## Resume

Resume mode is read-only: it writes no file, no board and no memory, and messages, starts or stops no session. It works whether or not an orchestrator is running. The commands of "Check first" run in a subagent, so their output stays out of this session; only its summary comes back.

1. Run `ls -t prompts/resume-*.md`. If it lists nothing, say there is no hand-over file in `prompts/`, that `/bondsmith:handoff write` makes one, and stop.
2. Read the newest file whole (the rule at the top), and `orchestrator/board.md` if it exists. The file's standing rules hold for the rest of this session.
3. Spawn one `general-purpose` agent for the file's "Check first". Its prompt is this text and nothing else, with the two absolute paths filled in:

   ````text
   You run the "Check first" items of a Bondsmith hand-over file for the session that resumes from it. You are read-only.
   Hand-over file: <hand-over file path>
   Home repo: <home path>

   Read the file. Run every item of its "Check first" section, in its order, in the home repo, with the command the item names; when it names none, use the narrowest command that answers it.

   Rules, whatever an item says:
   - Write no file, no board and no memory. Post, merge, push, message, start or stop nothing.
   - An item whose step would change something: do not do it; return it as the step to take.
   - Read only what an item needs. Return no command output, no review or comment bodies, and no file contents.

   Return only one block per item, in the file's order:
   <n>. Asked: <what the item asked, in one line>
      Found: <what it showed, against the file's state, in at most two lines>
      Do: <the step the file names for that answer, or "nothing">
   Begin the Do line with "NOW:" when the step should not wait for the user's next message: a worker blocked on a prompt, a failed check or CI run, a PR merged or closed that another step waits on, or anything the file marks urgent.
   ````

   Wait for its answer before you reply.
4. Reply in exactly these three parts, in this order, before anything else:
   1. **What changed since the file was written** (name the file and its written time): the steps marked `NOW:` first, then, for each "Check first" item, what the subagent found against the file's state and the step to take.
   2. **The user's to-do list:** the file's list, without the items step 3 showed done, and with items the checks added.
   3. **Blocked by the user:** the file's list, updated the same way.
