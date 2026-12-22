#!/usr/bin/env bash
# Send message files to one Tern Task chat in order; each waits until the previous turn ends cleanly.
# The last message is sent without waiting; the epoch ms of that send is printed.
# usage: [POLL_SECS=20] bin/tern-chain.sh <tern-block-id> <message-file>...
set -euo pipefail
. "$(dirname "$0")/tern-lib.sh"
id=$1
shift
n=$#
i=0
die() { echo "$*" >&2; exit 1; }
for f in "$@"; do
  i=$((i + 1))
  text=$(cat "$f" 2>/dev/null) || die "cannot read $f"
  sent=$(now_ms)
  # A paste keeps line breaks and does not submit.
  tern send --window "" "$id" paste "$text" >/dev/null 2>&1 &&
    tern send --window "" "$id" keys enter >/dev/null 2>&1 ||
    die "send of $f to block $id failed"
  if ((i == n)); then
    echo "$sent"
    exit 0
  fi
  gone=0
  while :; do
    case $(chat_state "$id" "$sent") in
      clean) break ;;
      gone)
        ((gone == 0)) || die "block $id vanished after $f"
        gone=1
        ;;
      # After a restart the chat stays stalled until omp records the new message.
      open | unknown | stalled) gone=0 ;;
      stopped) die "turn of $f in block $id did not end with stop" ;;
      *) die "turn of $f in block $id was interrupted" ;;
    esac
    sleep "${POLL_SECS:-20}"
  done
done
