# Install chief-mate

Instructions for the agent that installs or updates chief-mate. Work in the clone's root folder. A person can follow the same steps by hand; the README has a short version.

The Install can be run again at any time. It creates what is missing and never overwrites `settings.md`, `ledger.md`, or `projects.md`.

## 1. Check the machine

Find these out yourself. Do not ask the user, and change nothing yet.

| check | how | where it comes from |
|---|---|---|
| git, `jq`, `npm` | `command -v` | `brew install git jq node` |
| omp 18.11.1 or later | `omp --version` | <https://omp.sh/docs/install> |
| Rex | `command -v rex`; when absent, look for `/Applications/Rex.app` | <https://www.superlogical.com/rex/download> |
| Tern | `command -v tern`; it works from any terminal, so no Tern tab is needed | `curl -fsSL https://stencil.so/tern.sh \| sh`, or <https://build.stencil.so/tern> |
| Orca | `command -v orca` | <https://orca.dev/docs/install>, then register the command under **Settings → General → Orca CLI** |
| GitHub CLI, signed in | `gh auth status` | `brew install gh`, then the user runs `gh auth login` |
| beads | `command -v bd` | `npm install -g @beads/bd` |
| codegraph | `command -v codegraph` | `npm install -g @colbymchenry/codegraph` |
| stage skills: `grill-with-docs`, `grilling`, `domain-modeling`, `to-spec`, `to-tickets`, `setup-matt-pocock-skills` | each has a `SKILL.md` under `~/.omp/agent/skills/` or `~/.agents/skills/`; omp does not read `~/.claude/skills/` | `npx skills@latest add mattpocock/skills -g -a pi -y -s grill-with-docs grilling domain-modeling to-spec to-tickets setup-matt-pocock-skills` |
| `/poteto` | `omp plugin list` shows `@codesook/omp-pstack` | `omp plugin install github:seenark/omp-pstack` |
| models | `omp models` | the user runs `omp login` |
| Claude Code, optional: only for Side chats that start with `claude:` | `command -v claude` | <https://code.claude.com/docs> |

Also note whether `settings.md`, `ledger.md`, and `projects.md` exist, and where the link `~/.omp/agent/extensions/rex-turn-state.ts` points, if it exists.

**No Rex, Tern, or Orca:** tell the user that chief-mate has nowhere to send work, give all three download links, and stop. Write no file, even when the user asks for one: chief-mate would then treat the Install as finished.

**Rex is installed but `rex` is not on `PATH`:** Rex adds its command to `PATH` only in its own terminals. Ask the user to open this folder in a Rex tab and start omp there, now and every time they use chief-mate with Rex. Stop, unless they want to go on with another backend that was found.

**One or two of them:** say which were not found and that chief-mate works without them. Continue.

## 2. Ask the user

When `settings.md` exists, keep it and ask only about missing prerequisites and about an extension link that points to another clone.

Otherwise ask everything in one form, with the `ask` tool in omp or your own question tool. Without one, ask in chat and wait. Preselect the value in the last column.

| question | preselect |
|---|---|
| Which language should chief-mate and its chats use with you? | Thai |
| Which backends should it use? Only when more than one was found. | every one found |
| Which one is the default? Only when more than one was found. | the first one found of Rex, Tern, Orca |
| Model and effort for small work: docs, config, one-file fixes | the values in `settings.example.md` when `omp models` lists that model, else a fast model from the list |
| Model and effort for large work: features, changes across modules | the same, else the strongest model from the list |
| Folder for Rex worktrees, as an absolute path. Only with Rex. | nothing; show `~/worktrees` as an example |
| Name of the Rex session that holds Task tabs. Only with Rex. | `chief-mate-tasks` |
| Folder for Tern worktrees, as an absolute path. It may be the same as the Rex folder. Only with Tern. | nothing; show `~/worktrees` as an example |
| Which missing prerequisites should I install? Show the exact command for each. | all except the optional one |
| The extension link points to another clone, `<its path>`. Point it here? That clone then uses this clone's version. Only when that is so, and only with Rex. | no |

Offer only models that `omp models` lists, written as `provider/model`. A worktree folder has no default, so ask again when it is empty.

## 3. Install what the user approved

Run only the approved commands. When one fails, show its error and go on with the rest. For Rex, Tern, Orca, `gh auth login`, and `omp login`, tell the user what to do; they need the user's own hands.

## 4. Link the omp extension

Only when the user uses Rex. The extension records when a chat's turn ends, which is how chief-mate knows that a Rex chat has finished. Tern needs no extension.

```sh
mkdir -p ~/.omp/agent/extensions
ln -s "$PWD/bin/rex-turn-hook.ts" ~/.omp/agent/extensions/rex-turn-state.ts
```

- The link already points to this clone: leave it.
- It points to a file that no longer exists: replace it with `ln -sfn`.
- It points to another clone: replace it with `ln -sfn` only when the user said yes. When they said no, leave it; Rex turn state works through that clone's copy.

## 5. Create the personal files

Create `settings.md` last. chief-mate treats the Install as finished when that file exists, so an Install that stops earlier starts again next time.

1. When `ledger.md` is absent, copy `templates/ledger.md`. When `projects.md` is absent, copy `templates/projects.md`.
2. With Rex or Tern, create the worktree folder of each.
3. When `settings.md` is absent, copy `settings.example.md` to it and fill in every row:
   - `backends` and `default backend`: the user's choice, or the one backend that was found.
   - `rex worktree root`: the absolute path, with `~` expanded. `-` without Rex.
   - `rex session`: the user's choice. `-` without Rex.
   - `tern worktree root`: the absolute path, with `~` expanded. `-` without Tern.

## 6. Finish

Check that the three personal files exist and that `readlink ~/.omp/agent/extensions/rex-turn-state.ts` prints an existing file when Rex is used. Then tell the user, in their reply language:

- what was installed, and what is still missing with its command;
- to restart omp in this folder now, and, with Rex, any other omp chat they want chief-mate to work with, because omp loads extensions and skills only at startup;
- that their values are in `settings.md`, and that work starts with a message such as "in my-project, add dark mode".

Do not start any project work in this session.

## Update

1. Note the current commit: `old=$(git rev-parse HEAD)`.
2. Run `git pull --ff-only`. When git refuses, tell the user why, name the files or commits in the way, and stop. Do not stash, reset, merge, or discard anything.
3. When `settings.example.md` has a setting that `settings.md` lacks, ask about each one with the example's value preselected, and add its row. When `backends` does not list `tern`, set `tern worktree root` to `-` without asking. Change no existing row. To use one more backend, the user asks chief-mate to add it.
4. With Rex, check the extension link as in step 4 of the Install.
5. List what changed: `git diff --name-only "$old" HEAD`. When it includes `bin/rex-turn-hook.ts`, tell the user to restart every omp chat in Rex, because running chats keep the old version. When it includes `AGENTS.md` or `.omp/skills/`, tell the user to restart chief-mate.
6. Report the result in one or two lines.
