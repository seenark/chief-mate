#!/usr/bin/env bash
# Block until one watched Tern Task chat settles after SINCE_MS, then print "<block-id> <state>" and exit.
# States: idle, resumed (a Tern restart interrupted the turn), stopped, missing.
# usage: [SINCE_MS=<epoch ms>] [POLL_SECS=120] bin/tern-watch.sh <tern-block-id>...
# SINCE_MS defaults to now; pass the send time so a turn that ends before the first poll still counts.
set -u
. "$(dirname "$0")/tern-lib.sh"
since=${SINCE_MS:-$(now_ms)}
previous=()
report() { echo "$1 $2"; exit 0; }
while :; do
  i=0
  for id in "$@"; do
    i=$((i + 1))
    state=$(chat_state "$id" "$since")
    case $state in
      clean | steered) report "$id" idle ;;
      resumed | stopped) report "$id" "$state" ;;
      # Both can be brief while Tern restores its chats, so they count when seen twice in a row.
      gone) [[ ${previous[i]:-} == gone ]] && report "$id" missing ;;
      stalled) [[ ${previous[i]:-} == stalled ]] && report "$id" stopped ;;
    esac
    previous[i]=$state
  done
  sleep "${POLL_SECS:-120}"
done
