# chief-mate

One chat window that sends project work to agents in Rex, Tern, or Orca and never does that work itself.

## Language

**chief-mate**:
The chat window that sends work to projects.
_Avoid_: dispatcher, first mate

**Task**:
One piece of work in one project, with its own slug, worktree, and Task chat, carried from grill to poteto.
_Avoid_: job, ticket

**Task chat**:
The omp chat that carries one Task from grill through poteto.
_Avoid_: worker, tab, crewmate

**Side chat**:
A one-off chat in a project's main checkout for reading, questions, or doc edits, outside the Task flow; omp unless the user says Claude.
_Avoid_: ad-hoc task

**Gate**:
The single point where a Task waits for the user: the end of grill.
_Avoid_: stage gate, approval

**Delivery**:
How far a Task goes after the code is done: none, PR, PR+merge, or PR+merge+deploy.
_Avoid_: ship mode

**Teardown**:
Removing a finished Task's worktree, after the user picks it.
_Avoid_: cleanup, archive

**Backend**:
The app that holds the chats: Rex, Tern, or Orca.
_Avoid_: platform, runtime

**Settings**:
One user's own values, such as language, models, and backends.
_Avoid_: config, preferences

**Install**:
Putting chief-mate on a machine and creating the user's Settings.
_Avoid_: setup, onboarding

**Uninstall**:
Removing what the Install added to a machine.
_Avoid_: Teardown

**Project setup**:
Preparing one project to receive its first Task.
_Avoid_: setup, Install
