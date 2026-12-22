#!/usr/bin/env bash
# Send message files to one Task chat in order; each waits until the previous turn ends.
# The last message is sent without waiting; its requestId is printed.
# usage: bin/chain.sh <orca-session-id> <message-file>...
set -euo pipefail
id=$1
shift
n=$#
i=0
for f in "$@"; do
  i=$((i + 1))
  req=$(orca agent send "orca_session_id:$id" --text "$(cat "$f")" --json | jq -r '.result.receipt.requestId // empty')
  [[ -n $req ]] || { echo "send of $f returned no requestId" >&2; exit 1; }
  if ((i == n)); then
    echo "$req"
    exit 0
  fi
  while :; do
    rc=0
    out=$(orca agent wait "$req" --timeout 600 --json) || rc=$?
    ((rc == 2)) && continue
    ((rc == 0)) || { echo "wait after $f failed (exit $rc): $out" >&2; exit 1; }
    break
  done
done
