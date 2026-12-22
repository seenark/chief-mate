# Settings

Your own values. Install copies this file to `settings.md`, which git ignores. Edit `settings.md`, or ask chief-mate to change a value; it applies from the next launch.

| setting | value | meaning |
|---|---|---|
| reply language | Thai | The language chief-mate and its chats use with you. |
| backends | rex, tern, orca | The backends chief-mate may use: any of `rex`, `tern`, `orca`. |
| default backend | rex | Preselected for each Task, and used for Side chats. |
| small model | anthropic/claude-sonnet-5-6 | omp model for docs, config, one-file fixes, questions, and Project setup. |
| small effort | low | omp thinking level for small work. |
| large model | anthropic/claude-opus-5-6 | omp model for features and changes across modules. |
| large effort | medium | omp thinking level for large work. |
| rex worktree root | /absolute/path/to/worktrees | Rex Tasks get their worktree in `<root>/<project>/`. `-` without Rex. |
| rex session | chief-mate-tasks | The Rex session that holds Task tabs. `-` without Rex. |
| tern worktree root | /absolute/path/to/worktrees | Tern Tasks get their worktree in `<root>/<project>/`. `-` without Tern. |

## Personal rules

Rules you add here apply on top of the hard rules in `AGENTS.md` and cannot override them.
