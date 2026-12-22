# Issue tracker: beads

Issues and specs for this repo live in beads, through the `bd` CLI. The database is in `.beads/`. Issue ids look like `chief-mate-<hash>`.

## Conventions

- Create: `bd create "<title>" --body-file <file> -t <task|bug|feature|epic>` (`--body-file -` reads stdin)
- Read: `bd show <id>`; comments: `bd comments <id>`
- List: `bd list`, filtered with `--label <label>`; unblocked work: `bd ready`
- Comment: `bd comments add <id> "<text>"`
- Triage labels: `bd label add <id> <label>`, `bd label remove <id> <label>` (see `triage-labels.md`)
- Claim: `bd update <id> --claim`
- Close: `bd close <id> --reason "<why>"`

## When a skill says "publish to the issue tracker"

Create a beads issue. A spec is one issue; each ticket is its own issue with `--parent <spec-id>`. Record blocking edges with `bd dep add <blocked-id> <blocker-id>`.

## When a skill says "fetch the relevant ticket"

Run `bd show <id>` and `bd comments <id>`.
