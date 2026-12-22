---
name: dispatch
description: Send project work from chief-mate to Orca or Rex chats. Use for any request to start a Task, continue one after grill, open a Side chat, check finished Tasks, or tear down worktrees.
---

# Dispatch

chief-mate launches chats and sends them messages; the chats do the work. Terms are in `GLOSSARY.md`; state lives in `ledger.md` and `projects.md`. Write every message to `briefs/<project>-<slug>-<step>.md` with the write tool, then pass it as `"$(cat <file>)"`.

`<reply language>`, `<small model>`, and the other setting names stand for their values in `settings.md`.

Language: every message to an agent is English, translating the user's words when needed. Agents talk to the user in `<reply language>`.

Backends: run `orca` commands only when `<backends>` lists `orca`, and `rex` commands only when it lists `rex`. Sections 2–7 give the Orca commands; for an item on Rex, use the swaps in section 8.

## 1. Intake

1. Split the request into one item per project. An item prefixed `claude:`, or one that only reads, answers a question, or edits docs, is a Side chat (section 6). Everything else is a Task. Unclear: ask.
2. Resolve each project in `projects.md` by name or path. Missing: find its path in `orca repo list --json` when Orca is in use; otherwise take the path from the user. The form in step 4 confirms the absolute path and asks the default delivery.
3. Size each item: **small** (docs, config, a one-file fix, a question) uses `<small model>` and `<small effort>`; **large** (a feature, or a change across modules) uses `<large model>` and `<large effort>`. Below, `<model>` and `<effort>` mean this choice.
4. One `ask` form for all items in the request: per Task, delivery (`none`, `PR`, `PR+merge`, `PR+merge+deploy`) preselected to the project default, size preselected to your call, and, only when `<backends>` lists both, backend preselected to `<default backend>`; per Side chat, size only. With one backend, use it without asking. Side chats use `<default backend>`.
5. Add the row of each new project: name, absolute path, orca repo id `-`, default delivery.
6. An item on Orca needs the project's orca repo id. When the row has `-`: take it from `orca repo list --json` by path, else run `orca repo add --path <path> --json` (a folder without a git repo: see below); write it in the row.
7. Slug: 2–4 kebab-case words from the topic.

A project folder without a git repo: put `git init -b main` and an initial commit at the top of the `setup` brief. On Orca, register it with `orca repo add --kind folder` before Project setup and run `orca repo add --kind git` on the same path after it (the id stays the same). Rename a folder only while no chat has its cwd there (`lsof +D <path>`).

## 2. Project setup

A project is set up when all four exist in its main checkout: `## Agent skills` and `## Workflow` headings in `AGENTS.md` or `CLAUDE.md`, `.beads/`, `.codegraph/`. Set up: go to section 3. The `setup` brief covers only the missing parts.

Not set up:

1. Brief `setup`: [Messages](#messages).
2. `orca agent launch --agent omp --worktree "id:<repoId>::<repo path>" --model <small model> --effort <small effort> --surface chat --prompt "$(cat <brief>)" --json`. Session id: `.result.outcome.sessionId`.
3. Ledger row with that session id, status `setup`.
4. Run `SINCE_MS=<launch time, epoch ms> POLL_SECS=20 bin/watch.sh <session id>` as a background bash job without a deadline (`timeout: 0`). Tell the user the tab name; the chat may ask them something.
5. When the watcher returns, read the last reply (`orca agent read orca_session_id:<id> --limit 1 --json`). It committed the Project setup: section 3. Otherwise: tell the user, stop.

## 3. Grill

1. Brief `grill` with the user's topic.
2. `orca worktree create --name <project>-<slug> --no-parent --repo id:<repoId> --base-branch <main checkout's current branch> --agent omp --model <model> --effort <effort> --surface chat --prompt "$(cat <brief>)" --json`. The explicit base carries an unpushed Project setup commit. Check `.result.launch.prompt.outcome` is `journaled`; on a lost reply retry only with `--retry-launch <operationId>`.
3. Name the tab: `orca chat rename --session <.result.launch.outcome.sessionId> --name "<project> · <slug>" --json`.
4. Ledger row (or replace the `setup` row): `.result.worktree.id`, session id, delivery, status `grill`.
5. Tell the user the tab name and stop. The Gate is theirs.

## 4. After the Gate

The user says grill is done for a Task:

1. Briefs `to-spec`, `to-tickets`, `poteto` (with the delivery line).
2. Status `chain`. Run `bin/chain.sh <session id> <to-spec> <to-tickets> <poteto> && date +%s000` as a background bash job without a deadline. It sends each message after the previous turn ends; the last line is the poteto send time.
3. When it prints a requestId: status `running`, then Arm (section 5). If it fails: report the error line and the tab, status `reported`.

## 5. Watch and report

**Arm**: collect `running` rows. For each whose chat is not `working` in `orca agent list --json`, Report it. If any `working` remain and no `bin/watch.sh` job of this session is live (`proc://`), run `SINCE_MS=<oldest poteto send time> bin/watch.sh <id>...` as a background bash job without a deadline; without `SINCE_MS` a turn that ends before the first poll is missed. Between arming and the watcher's exit, check nothing.

**Report**: `orca agent read orca_session_id:<id> --limit 1 --json`, then 1–3 lines in `<reply language>`: `<project> / <slug>`, finished or stopped, the PR, merge, or deploy result, one line on what was done, and, when stopped, the tab to look at. Set status `reported`.

**Watcher exit**: Report the printed id, then Arm again for the rest.

**Re-arm** (session start): no ledger rows, nothing to do. `setup` rows whose chat is not `working`: continue section 2 step 5. `chain` rows: the chain died with the old session; report that it stopped partway and name the tab, status `reported`. Then Arm.

## 6. Side chat

`orca agent launch --agent <omp, or claude when the user said claude:> --worktree "id:<repoId>::<repo path>" --surface chat --prompt "$(cat <brief>)" --json`, the brief being the user's request in English plus `Talk to me in <reply language>.` Add `--model <model> --effort <effort>` for omp, `--model opus` for claude. No worktree, no ledger row, no report. Tell the user the tab name.

## 7. Teardown

The user asks to clean up:

1. For each `reported` row, and each unfinished row that the user names as abandoned, read-only: `git -C <worktree path> status --porcelain` (dirty or clean).
2. One `ask` checkbox form listing them, clean ones preselected, dirty ones marked with their tab.
3. Per chosen row: `orca worktree rm --worktree "id:<worktree id>" --delete-branch --json`, never `--force`. Orca deletes the branch only when it proves it merged. Delete the ledger row only when the worktree is gone; report removed, kept branches, and refusals with their reason. A `setup` row has no worktree: only delete the row.

## Messages

The stage skills are user-invoked only (`disable-model-invocation`): a message must start with `/skill:<name>` so omp injects the skill. "Use the X skill" in prose does not load it.

`setup`:
```
/skill:setup-matt-pocock-skills Preset answers, do not ask me: edit AGENTS.md; issue tracker: beads; triage labels: defaults; domain docs: single-context.
Then run `codegraph init` and `bd init`, skipping any that is already initialized.
Then add this section to AGENTS.md (or CLAUDE.md if that is the file in use), replacing any existing `## Workflow` section and folding any separate test-seam rule into it:
<contents of templates/workflow-section.md>
Commit only the files this work created or changed, on the current branch. Do not push. Talk to me in <reply language>.
```

`grill`: `/skill:grill-with-docs Topic: <topic in English>. Talk to me in <reply language>. Before the first question, run codegraph init in this worktree (the main checkout's index is untracked, so a worktree has none). Do only this stage: stop after grill and wait for me; write no spec, tickets, or code.`

`to-spec`: `/skill:to-spec I agree with the seams you propose; do not ask me, proceed. Do only this stage, then stop.`

`to-tickets`: `/skill:to-tickets I approve the drafted tickets; do not ask me, publish them. Do only this stage, then stop.`

`poteto`: `/poteto do all, orchestrate, always talk in English but talk with me in <reply language>, I will go sleep.` followed by the delivery line:

| delivery | line |
|---|---|
| none | `Do not open a PR, merge, or deploy; leave the work committed on this branch.` |
| PR | `When done, push and open a PR. Do not merge or deploy.` |
| PR+merge | `When done, open a PR and merge it once checks pass. Do not deploy.` |
| PR+merge+deploy | `When done, open a PR, merge it once checks pass, then deploy per the project's deploy docs.` |

## 8. Rex backend

For every item on Rex. The chat is an omp terminal in a tab of the Rex session `<rex session>`; its ledger `backend` is `rex`, `chat id` is the Rex block id, `omp session id` is the UUID it was launched with, `worktree id` is the worktree path (the project path during Project setup). Orca rows have `-` in `omp session id`. Sections 2–7 apply with these swaps.

Every `rex` command on a chat's block passes `-s <block id>`: the block lives in another session, and without `-s` Rex answers `not found`.

**Launch** `<dir> <tab> <model> <effort> <prompt>`:
1. Rex session: the one the user names, else `<rex session>`; when `rex ls --json` has no session with that label, `rex new <label> --window home --json`.
2. `uuid=$(uuidgen | tr A-Z a-z)`.
3. `rex window new "<tab>" -s <session label> -c <dir> --focus=false --json -- omp --model <model> --thinking <effort> --session-id "$uuid" "<prompt>"`. Chat id: `.block_ids[0]`; omp session id: `$uuid`.

| step | Orca | Rex |
|---|---|---|
| Project setup launch (2.2) | `orca agent launch` | Launch `<repo path>` `"<project> · setup"` `<small model>` `<small effort>` `"$(cat <brief>)"` |
| grill launch (3.2–3.3) | `orca worktree create`, `orca chat rename` | `git -C <repo path> worktree add -b <project>-<slug> <rex worktree root>/<project>/<project>-<slug> <main checkout's current branch>`, then Launch `<worktree path>` `"<project> · <slug>"` `<model>` `<effort>` `"$(cat <brief>)"` |
| chain (4.2) | `bin/chain.sh` | `bin/rex-chain.sh <block id> <to-spec> <to-tickets> <poteto>`; its one output line is the poteto send time |
| is it working? (5 Arm, Re-arm) | `orca agent list` | `cat ~/.local/state/rex-turns/<block id>`: `working <ms>` or `idle <ms>` |
| watch (2.4, 5) | `bin/watch.sh` | `SINCE_MS=<send or launch time> bin/rex-watch.sh <block id>...`; prints `<block id> idle` or `missing` |
| read last reply (2.5, 5 Report) | `orca agent read` | `rex capture -s <block id> -b <block id> --trim --unwrap \| tail -n 80`; `missing`: Reopen, then capture |
| Side chat (6) | `orca agent launch` | Launch `<repo path>` `"<project> · side"` `<model>` `<effort>` `"$(cat <brief>)"`; for `claude:`, the command after `--` is `claude --model opus "$(cat <brief>)"` |
| Teardown (7.3) | `orca worktree rm` | `git -C <repo path> worktree remove <worktree path>` first (never `--force`); when git refuses, stop here and keep the chat and the row. Then `rex block close -s <block id> <block id>`; `rm -f ~/.local/state/rex-turns/<block id>`; branch: below |

**Reopen** (tab closed, Rex restarted, or the user asks for the chat back): Launch steps 1 and 3 with the row's worktree path and tab name, `--session-id <omp session id>`, and no `--model`, `--thinking`, or prompt; omp reopens the same conversation with its model and thinking level. `rm -f` the old block's state file, put the new block id in the ledger.

**Branch at Teardown**: `git -C <repo path> branch -d <project>-<slug>`. When git refuses as not merged (a squash merge), run `gh pr list --head <project>-<slug> --state merged --json number` with cwd `<repo path>`; a non-empty list proves the merge, then `git -C <repo path> branch -D <project>-<slug>`. Otherwise keep the branch and report it.

Orca and Rex rows need separate watchers: one `bin/watch.sh` job and one `bin/rex-watch.sh` job may be live at once.

Turn state comes from `bin/rex-turn-hook.ts`, installed for every omp as the symlink `~/.omp/agent/extensions/rex-turn-state.ts`: the lead session's `agent_start`/`agent_end` write `working|idle <epoch ms>` to `~/.local/state/rex-turns/<REX_BLOCK>`; subagents (`hasUI` false) are skipped. omp loads the file at startup: an omp started before the current version never reports idle or reports it early, so `/exit` it and Reopen before chaining.

**Adopt** an existing omp tab (the user ran grill by hand): find its omp session id with `lsof -p <foreground pid> | grep .jsonl` (pid from `rex block call -s <block> -b <block> process`). Read the editor line (the `│` line under the status bar) with `rex capture --format=vt`: text in the theme's dim gray is omp's prompt prediction, not a draft, and is safe; other text is the user's draft, so quote it to the user and ask before touching the tab, because `/exit` and every chain message would destroy or merge into it. If the omp started before the extension's last change (`ps -o lstart= -p <pid>` vs `stat` of `bin/rex-turn-hook.ts`), `/exit`, then send `omp --session-id <id>` at the shell prompt. Ledger `worktree id` is its cwd.

A tab made by Launch runs omp as its program, so `/exit` closes the tab: restart such a chat with Reopen, never by typing at a shell prompt. omp reads MCP config only at startup: when a grill brief has the chat copy `.mcp.json` or `.omp/mcp.json` into a new worktree, the chat stops after the copy; `/exit` it, Reopen, and send a message that says the MCP servers should be loaded now and names the step of the brief to continue from.
