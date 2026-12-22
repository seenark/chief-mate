#!/usr/bin/env bash
# Print the text of the last assistant message that has text in one omp session.
# It reads the session file, so the tab may be closed and Tern need not run.
# usage: bin/tern-last-reply.sh <omp session id>
set -euo pipefail
. "$(dirname "$0")/tern-lib.sh"
last_reply "$1"
