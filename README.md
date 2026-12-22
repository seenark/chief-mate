# chief-mate

You talk to one omp chat. It sends your project work to agent chats in [Rex](https://www.superlogical.com/rex/download), [Tern](https://build.stencil.so/tern), or [Orca](https://orca.dev/docs/install), and it never does that work itself.

One piece of work in one project is a Task. Each Task gets its own worktree and chat, and goes through four stages:

```text
you -> chief-mate -> grill -> [Gate] -> to-spec -> to-tickets -> poteto -> report
                              you answer and approve
```

The Gate after grill is the one point where a Task waits for you. You pick the Delivery level for each Task, which says how far it goes after the code is done: `none`, `PR`, `PR+merge`, or `PR+merge+deploy`. When a Task is finished, Teardown removes its worktree, and only after you pick it.

Before the first Task in a project, chief-mate runs Project setup in that project. It adds sections to `AGENTS.md` or `CLAUDE.md`, initializes `bd` and `codegraph`, and commits those files without pushing.

## The name

**Why "chief mate"?** The idea comes from [firstmate](https://github.com/kunchenguid/firstmate) by Kun Chen: you talk to one agent, and it runs the crew. I worked on ships for 8 years and served as a second mate. On Thai and Southeast Asian crews, nobody says "first mate". The officer right under the captain is the "chief mate". So this one is chief-mate.

## What you need

macOS is supported. Linux is untested. You need Rex, Tern, or Orca, and any one alone is enough.

| prerequisite | where it comes from |
|---|---|
| git, `jq`, Node.js | `brew install git jq node` |
| omp 18.11.1 or later | <https://omp.sh/docs/install> |
| Rex | <https://www.superlogical.com/rex/download> |
| Tern | `curl -fsSL https://stencil.so/tern.sh \| sh`, or <https://build.stencil.so/tern> |
| Orca | <https://orca.dev/docs/install>, then register the command under **Settings → General → Orca CLI** |
| GitHub CLI, signed in | `brew install gh`, then `gh auth login` |
| beads | `npm install -g @beads/bd` |
| codegraph | `npm install -g @colbymchenry/codegraph` |
| stage skills | `npx skills@latest add mattpocock/skills -g -a pi -y -s grill-with-docs grilling domain-modeling to-spec to-tickets setup-matt-pocock-skills` |
| `/poteto` | `omp plugin install github:seenark/omp-pstack` |
| models | `omp login`, then `omp models` lists what you can use |

## Install

```sh
git clone https://github.com/seenark/chief-mate
cd chief-mate
omp
```

With Rex, run these in a Rex tab, because the `rex` command is on `PATH` only there. Say hello. The agent follows [INSTALL.md](INSTALL.md): it checks your machine, asks a short form, and shows each install command before it runs. When it finishes, restart omp in this folder. With Rex, also restart any other omp chat you want chief-mate to work with.

### Ask another agent to install it

Paste this prompt into an agent you already use:

```text
Ask me where to put it, then clone https://github.com/seenark/chief-mate there. In the clone's root folder, follow INSTALL.md to install chief-mate. Ask me its questions, and show me each command before you install anything.
```

### Install by hand

Install the prerequisites first. Then run these commands in the clone's root folder. `cp -n` leaves a file that already exists.

```sh
cp -n settings.example.md settings.md
cp -n templates/ledger.md ledger.md
cp -n templates/projects.md projects.md
```

Edit `settings.md`:

- Set `reply language`, the two models, and the two efforts. Use models that `omp models` lists.
- Set `backends` and `default backend` to what you have.
- With Rex, set `rex worktree root` to an absolute path and create that folder.
- With Tern, set `tern worktree root` to an absolute path and create that folder. It may be the same as the Rex folder.
- Without Rex, set `rex worktree root` and `rex session` to `-`.
- Without Tern, set `tern worktree root` to `-`.

With Rex, link the omp extension. It tells chief-mate when a Rex chat finishes a turn. Tern needs no extension.

```sh
mkdir -p ~/.omp/agent/extensions
ln -s "$PWD/bin/rex-turn-hook.ts" ~/.omp/agent/extensions/rex-turn-state.ts
```

If `ln` says the file exists, read [step 4 of INSTALL.md](INSTALL.md#4-link-the-omp-extension). Then restart omp.

## Use

Send these messages to chief-mate from the clone folder.

**Start a Task.**

```text
in my-project, add dark mode
```

chief-mate asks for the Delivery level and the size, and for the backend if you use more than one. For a new project it also confirms the path. It then opens the Task chat and tells you the tab name. Answer the grill questions in that tab.

**Pass the Gate.**

```text
grill is done for dark mode
```

The Task chat runs to-spec, to-tickets, and poteto without further approval from you. chief-mate reports when it finishes or stops.

**Open a Side chat.**

```text
claude: in my-project, explain how login works
```

A Side chat is a one-off chat in the project's main checkout, with no worktree and no report. Questions and doc edits use one. It runs omp, or Claude with `opus` when you start with `claude:`, which needs the `claude` command installed.

**Clean up.**

```text
clean up
```

chief-mate lists the finished Tasks and marks the ones with uncommitted changes. It removes only the worktrees you pick.

## Customize

Your values are in `settings.md`. Edit a row, or ask chief-mate to change it. The change applies from the next launch.

| setting | example value | meaning |
|---|---|---|
| `reply language` | `Thai` | The language chief-mate and its chats use with you. |
| `backends` | `rex, tern, orca` | One or more of `rex`, `tern`, and `orca`. |
| `default backend` | `rex` | Preselected for each Task, and used for Side chats. |
| `small model` | `anthropic/claude-sonnet-5-6` | Docs, config, one-file fixes, questions, and Project setup. |
| `small effort` | `low` | Thinking level for small work. |
| `large model` | `anthropic/claude-opus-5-6` | Features and changes across modules. |
| `large effort` | `medium` | Thinking level for large work. |
| `rex worktree root` | `/absolute/path/to/worktrees` | Rex Tasks get their worktree in `<root>/<project>/`. `-` without Rex. |
| `rex session` | `chief-mate-tasks` | The Rex session that holds Task tabs. `-` without Rex. |
| `tern worktree root` | `/absolute/path/to/worktrees` | Tern Tasks get their worktree in `<root>/<project>/`. `-` without Tern. |

To add Rex later, add it to `backends`, set the two Rex rows, and link the extension as shown above.

To add Tern later, add it to `backends`, set `tern worktree root`, and create that folder. Or ask chief-mate to add Tern; it asks for the folder and creates it.

Write your own rules under **Personal rules** in `settings.md`. They add to the hard rules in [AGENTS.md](AGENTS.md) and cannot override them.

These are the same for everyone:

- The stage order, the single Gate, and the four Delivery levels.
- The stage messages, apart from the reply language.
- Project setup, and the hard rules.
- The omp extension and where it keeps turn state.
- The Side chat agents.

Change `settings.md`, never the tracked files. A local edit to a tracked file can block an update. To change a script or any other shared file, open a pull request.

## Update and uninstall

To update, tell chief-mate `update chief-mate`. It pulls fast-forward only and asks about new settings. Your settings, projects, ledger, and briefs stay. See [Update](INSTALL.md#update).

To remove it, tell chief-mate `uninstall chief-mate`. It stops if a Task is unfinished. It keeps your tools, skills, plugins, projects, and worktrees, and asks before it deletes the clone. See [UNINSTALL.md](UNINSTALL.md).

## License

[MIT](LICENSE)
