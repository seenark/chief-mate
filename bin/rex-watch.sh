#!/usr/bin/env bash
# Block until one watched Rex Task chat ends a turn after SINCE_MS, then print "<block-id> idle|missing" and exit.
# usage: [SINCE_MS=<epoch ms>] [POLL_SECS=120] bin/rex-watch.sh <rex-block-id>...
# SINCE_MS defaults to now; pass the send time so a turn that ends before the first poll still counts.
set -u
. "$(dirname "$0")/rex-lib.sh"
since=${SINCE_MS:-$(now_ms)}
while :; do
  for id in "$@"; do
    rc=0
    turn_done "$id" "$since" || rc=$?
    ((rc == 0)) && { echo "$id idle"; exit 0; }
    ((rc == 2)) && { echo "$id missing"; exit 0; }
  done
  sleep "${POLL_SECS:-120}"
done
