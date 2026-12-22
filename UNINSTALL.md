# Uninstall chief-mate

Instructions for the agent that removes chief-mate. Work in the clone's root folder. This removes the omp extension link, the Rex turn state, and, if the user wants, this folder. Tools and skills stay, even those the Install added, because other work may use them.

## 1. Check for unfinished Tasks

Read `ledger.md`. When any row has a status other than `reported`, stop here and remove nothing. Name those Tasks with their status, and tell the user to finish them, or to ask chief-mate to abandon and tear them down, first.

Rows with status `reported` still have a worktree. Keep them for the report in step 4, with the path from the `worktree id` column. A Rex or Tern row holds the plain path; in an Orca row, the path is the part after `::`.

## 2. Remove the omp extension

Run this from the clone's root folder. It acts only when the link belongs to this clone, so another clone keeps working.

```sh
link=~/.omp/agent/extensions/rex-turn-state.ts
if [ -L "$link" ] && [ "$link" -ef bin/rex-turn-hook.ts ]; then
  rm "$link"
  rm -rf ~/.local/state/rex-turns
  echo "removed the extension link and turn state"
else
  echo "kept: the link is absent or belongs to another clone"
fi
```

## 3. Leave everything else

Do not remove omp, Rex, Tern, Orca, `gh`, `bd`, `codegraph`, `jq`, the stage skills, the pstack plugin, any Tern session, any project, or any worktree.

## 4. Ask about the clone folder

First list the worktrees that remain. Then ask one question, with "keep" preselected: delete this folder, `<absolute path>`? Say that `settings.md`, `ledger.md`, `projects.md`, and `briefs/` go with it and are in no git history.

- **Keep:** say that the folder can be deleted by hand later, and that asking an agent to follow `INSTALL.md` here restores chief-mate.
- **Delete:** check that the path is this clone, then run `cd / && rm -rf "<absolute path>"` as the last command. Tell the user to close this chat.

Finish by telling the user what was removed, what was kept, and to restart open omp chats so that they drop the extension.
