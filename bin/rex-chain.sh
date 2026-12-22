#!/usr/bin/env bash
# Send message files to one Rex Task chat in order; each waits until the previous turn ends.
# The last message is sent without waiting; the epoch ms of that send is printed.
# usage: [POLL_SECS=20] bin/rex-chain.sh <rex-block-id> <message-file>...
set -euo pipefail
. "$(dirname "$0")/rex-lib.sh"
id=$1
shift
n=$#
i=0
for f in "$@"; do
  i=$((i + 1))
  sent=$(now_ms)
  # Newlines would submit the editor early; flatten them.
  rex send -s "$id" -b "$id" "$(tr '\n' ' ' <"$f")"
  rex send-key -s "$id" -b "$id" enter
  if ((i == n)); then
    echo "$sent"
    exit 0
  fi
  while :; do
    rc=0
    turn_done "$id" "$sent" || rc=$?
    ((rc == 0)) && break
    ((rc == 2)) && { echo "block $id vanished after $f" >&2; exit 1; }
    sleep "${POLL_SECS:-20}"
  done
done
