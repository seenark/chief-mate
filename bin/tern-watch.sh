#!/usr/bin/env bash
# Block until one watched Tern Task chat settles after SINCE_MS, then print "<block-id> <state>" and exit.
# States: idle, resumed (a Tern restart interrupted the turn), stopped, missing.
# usage: [SINCE_MS=<epoch ms>] [POLL_SECS=120] bin/tern-watch.sh <tern-block-id>...
# SINCE_MS defaults to now; pass the send time so a turn that ends before the first poll still counts.
set -u
. "$(dirname "$0")/tern-lib.sh"
since=${SINCE_MS:-$(now_ms)}
gone=() # by argument position: 1 when the last check did not list the block
report() { echo "$1 $2"; exit 0; }
while :; do
  i=0
  for id in "$@"; do
    i=$((i + 1))
    state=$(chat_state "$id" "$since")
    case $state in
      clean | steered) report "$id" idle ;;
      resumed | stopped) report "$id" "$state" ;;
      gone) [[ ${gone[i]:-0} == 0 ]] || report "$id" missing ;;
    esac
    if [[ $state == gone ]]; then gone[i]=1; else gone[i]=0; fi
  done
  sleep "${POLL_SECS:-120}"
done
