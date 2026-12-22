#!/usr/bin/env bash
# Block until one watched Task chat ends its turn, then print "<session-id> <state>" and exit.
# usage: [SINCE_MS=<epoch ms>] [POLL_SECS=120] bin/watch.sh <orca-session-id>...
# Finished = not "working" and (seen working, or updated after SINCE_MS). SINCE_MS defaults to now;
# pass the send/launch time so a turn that ends before the first poll still counts.
# Polls `orca agent list` instead of holding one `orca agent wait` (a Node process) per Task.
set -u
poll=${POLL_SECS:-120}
since=${SINCE_MS:-$(($(date +%s) * 1000))}
seen=" "
while :; do
  if json=$(orca agent list --json 2>/dev/null); then
    for id in "$@"; do
      read -r state updated < <(jq -r --arg id "$id" '[.result.agents[] | select(.orcaSessionId == $id)][0] // {state: "missing", updatedAt: 0} | "\(.state) \(.updatedAt)"' <<<"$json")
      if [[ $state == working ]]; then
        seen+="$id "
      elif [[ $state == missing || $seen == *" $id "* ]] || ((updated > since)); then
        echo "$id $state"
        exit 0
      fi
    done
  fi
  sleep "$poll"
done
