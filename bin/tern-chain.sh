#!/usr/bin/env bash
# Send message files to one Tern Task chat in order; each waits until the previous turn ends cleanly.
# The last message is sent without waiting for its turn; the epoch ms of that send is printed.
# usage: [POLL_SECS=20] bin/tern-chain.sh <tern-block-id> <message-file>...
set -euo pipefail
. "$(dirname "$0")/tern-lib.sh"
id=$1
shift
n=$#
i=0
die() { echo "$*" >&2; exit 1; }
enter() { tern send --window "" "$id" keys enter >/dev/null 2>&1; }
for f in "$@"; do
  i=$((i + 1))
  text=$(cat "$f" 2>/dev/null) || die "cannot read $f"
  sent=$(now_ms)
  # A paste keeps line breaks and does not submit.
  tern send --window "" "$id" paste "$text" >/dev/null 2>&1 &&
    enter || die "send of $f to block $id failed"
  # omp drops Enter for about 20 s after it starts, with the text left in the editor.
  tries=0
  while :; do
    state=$(chat_state "$id" "$sent")
    case $state in untouched | stalled | unknown) ;; *) break ;; esac
    if [[ $state != unknown ]] && ((tries > 0)); then enter || true; fi
    ((tries < 60)) || die "block $id did not take $f"
    [[ $state == unknown ]] || tries=$((tries + 1))
    sleep "${ENTER_SECS:-3}"
  done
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
      open | unknown) gone=0 ;;
      stopped) die "turn of $f in block $id did not end with stop" ;;
      *) die "turn of $f in block $id was interrupted" ;;
    esac
    sleep "${POLL_SECS:-20}"
  done
done
