#!/usr/bin/env bash
# Behaviour tests for the chain and watch scripts, against stub `rex` and `orca`.
# usage: test/scripts.sh        (BIN=<dir> tests another copy of bin/)
set -u

BIN=${BIN:-$(cd "$(dirname "$0")/../bin" && pwd)}
TMP=$(mktemp -d) || exit 1
PID=
PASSED=0
FAILED=0

cleanup() {
  [[ -n $PID ]] && kill "$PID" 2>/dev/null
  rm -rf "$TMP"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

mkdir "$TMP/stubs"

# Both stubs keep their records and switches in $STUB:
#   send.N, target.N  text and addressee of the Nth send attempt
#   sent_at.N         epoch ms at which the Nth send arrived
#   fail_send         N: the Nth send fails
#   auto              present: every turn ends as soon as it starts
#   gone              present: the chat no longer exists
cat >"$TMP/stubs/common" <<'EOF'
now_ms() { perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000'; }
record_send() { # target text
  n=1
  while [[ -e $STUB/send.$n ]]; do n=$((n + 1)); done
  printf '%s' "$1" >"$STUB/target.$n"
  now_ms >"$STUB/sent_at.$n"
  printf '%s' "$2" >"$STUB/send.$n"
  [[ ! -e $STUB/gone && $(cat "$STUB/fail_send" 2>/dev/null) != "$n" ]]
}
EOF

# orca agent send <target> --text <text> --json | wait <requestId> ... | list --json
cat >"$TMP/stubs/orca" <<'EOF'
#!/usr/bin/env bash
. "$(dirname "$0")/common"
case "$1 $2" in
  "agent send")
    target=$3
    [[ $4 == --text ]] || exit 64
    record_send "$target" "$5" || { echo '{"ok":false,"error":{"code":"send_failed"}}'; exit 1; }
    [[ -e $STUB/auto ]] && : >"$STUB/ended.req-$n"
    echo "{\"ok\":true,\"result\":{\"receipt\":{\"requestId\":\"req-$n\"}}}"
    ;;
  "agent wait")
    # One stub timeout lasts 0.1s, whatever --timeout says.
    for _ in 1 2 3 4 5; do
      [[ -e $STUB/gone ]] && { echo '{"ok":false,"error":{"code":"not_found"}}'; exit 1; }
      [[ -e $STUB/ended.$3 ]] && { echo '{"ok":true}'; exit 0; }
      sleep 0.02
    done
    echo "$3" >>"$STUB/polls"
    echo '{"ok":false,"error":{"code":"timeout"}}'
    exit 2
    ;;
  "agent list")
    cat "$STUB/agents.json"
    echo poll >>"$STUB/polls"
    ;;
  *) exit 64 ;;
esac
EOF

# rex send -s <s> -b <b> <text> | send-key -s <s> -b <b> <key> | block inspect -s <s> <b>
cat >"$TMP/stubs/rex" <<'EOF'
#!/usr/bin/env bash
. "$(dirname "$0")/common"
case $1 in
  send)
    record_send "$5" "$6" || { echo "send failed" >&2; exit 1; }
    ;;
  send-key)
    echo "$5 $6" >>"$STUB/keys"
    if [[ -e $STUB/auto ]]; then
      mkdir -p "$HOME/.local/state/rex-turns"
      echo "idle $(($(now_ms) + 1))" >"$HOME/.local/state/rex-turns/$5"
    fi
    ;;
  block)
    echo poll >>"$STUB/polls"
    [[ ! -e $STUB/gone ]]
    ;;
  *) exit 64 ;;
esac
EOF
chmod +x "$TMP/stubs/orca" "$TMP/stubs/rex"
export PATH="$TMP/stubs:$PATH"

now_ms() { perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000'; }
fail() { echo "  $*"; return 1; }
sends() { local n=0; while [[ -e $STUB/send.$((n + 1)) ]]; do n=$((n + 1)); done; echo "$n"; }
polls() { if [[ -e $STUB/polls ]]; then grep -c . "$STUB/polls"; else echo 0; fi; }
running() { kill -0 "$PID" 2>/dev/null; }
last_line() { tail -n 1 "$STUB/stdout"; }

# wait_until <command>...: poll for up to 3s.
wait_until() {
  local end=$((SECONDS + 4))
  until "$@"; do
    ((SECONDS < end)) || return 1
    sleep 0.02
  done
}

start() { # command...
  "$@" >"$STUB/stdout" 2>"$STUB/stderr" </dev/null &
  PID=$!
}

stopped() { ! running; }

# finish: set RC to the exit code of the started command; a hang is a failure.
finish() {
  wait_until stopped || { kill "$PID" 2>/dev/null; wait "$PID" 2>/dev/null; PID=; fail "still running after the deadline"; return 1; }
  RC=0
  wait "$PID" || RC=$?
  PID=
}

start_chain() {
  local i
  for i in 1 2 3; do echo "message $i" >"$STUB/msg$i"; done
  if [[ $BACKEND == orca ]]; then
    start "$BIN/chain.sh" chat-1 "$STUB/msg1" "$STUB/msg2" "$STUB/msg3"
  else
    POLL_SECS=0.05 start "$BIN/rex-chain.sh" chat-1 "$STUB/msg1" "$STUB/msg2" "$STUB/msg3"
  fi
}

start_watch() { # since-ms
  if [[ $BACKEND == orca ]]; then
    SINCE_MS=$1 POLL_SECS=0.05 start "$BIN/watch.sh" chat-1
  else
    SINCE_MS=$1 POLL_SECS=0.05 start "$BIN/rex-watch.sh" chat-1
  fi
}

# set_turn <working|idle> <epoch ms>: what the chat reports about its turn.
set_turn() {
  if [[ $BACKEND == orca ]]; then
    echo "{\"ok\":true,\"result\":{\"agents\":[{\"orcaSessionId\":\"chat-1\",\"state\":\"$1\",\"updatedAt\":$2}]}}" >"$STUB/agents.json"
  else
    echo "$1 $2" >"$HOME/.local/state/rex-turns/chat-1.new"
    mv "$HOME/.local/state/rex-turns/chat-1.new" "$HOME/.local/state/rex-turns/chat-1"
  fi
}

# end_turn <n>: end the turn that message n started.
end_turn() {
  if [[ $BACKEND == orca ]]; then
    : >"$STUB/ended.req-$1"
  else
    sleep 0.01 # a turn cannot end in the same millisecond as its send
    set_turn idle "$(now_ms)"
  fi
}

sent_or_polled() { (($(sends) > $1 || $(polls) >= $2)); }

# hold_turn <n>: message n was sent, its turn is open, and the chain has had time to overstep.
hold_turn() {
  wait_until sent_or_polled $(($1 - 1)) 1000000 || { fail "message $1 was never sent"; return 1; }
  [[ $BACKEND == rex ]] && set_turn working "$(now_ms)"
  wait_until sent_or_polled "$1" $(($(polls) + 3)) || { fail "turn $1 open: chain neither polls nor sends"; return 1; }
  (($(sends) == $1)) || { fail "turn $1 open: expected $1 sends, got $(sends)"; return 1; }
  running || { fail "chain exited while turn $1 was open"; return 1; }
}

case_order() {
  local n target ended
  [[ $BACKEND == rex ]] && set_turn idle 1000 # left over from an earlier turn
  start_chain
  for n in 1 2; do
    hold_turn "$n" || return 1
    ended=$(now_ms)
    end_turn "$n"
  done
  finish || return 1
  ((RC == 0)) || { fail "exit $RC"; return 1; }
  (($(sends) == 3)) || { fail "expected 3 sends, got $(sends)"; return 1; }
  target=chat-1
  [[ $BACKEND == orca ]] && target=orca_session_id:chat-1
  for n in 1 2 3; do
    [[ $(sed 's/ *$//' "$STUB/send.$n") == "message $n" ]] || { fail "send $n carried '$(cat "$STUB/send.$n")'"; return 1; }
    [[ $(cat "$STUB/target.$n") == "$target" ]] || { fail "send $n went to $(cat "$STUB/target.$n")"; return 1; }
  done
  if [[ $BACKEND == rex ]]; then
    [[ $(cat "$STUB/keys") == $'chat-1 enter\nchat-1 enter\nchat-1 enter' ]] || { fail "expected one enter per message"; return 1; }
  fi
  ENDED=$ended
}

case_last_line() {
  local out
  case_order || return 1
  out=$(last_line)
  if [[ $BACKEND == orca ]]; then
    [[ $out == req-3 ]] || fail "last line '$out', expected req-3"
  else
    [[ $out =~ ^[0-9]+$ ]] || { fail "last line '$out' is not epoch ms"; return 1; }
    # Taken for the third send: after turn 2 ended, no later than its arrival.
    ((out >= ENDED && out <= $(cat "$STUB/sent_at.3"))) || fail "last line $out is not the time of the last send"
  fi
}

case_failed_send() {
  : >"$STUB/auto"
  echo 2 >"$STUB/fail_send"
  start_chain
  finish || return 1
  ((RC != 0)) || { fail "exit 0 after a failed send"; return 1; }
  (($(sends) == 2)) || fail "expected 2 send attempts, got $(sends)"
}

case_vanished() {
  start_chain
  hold_turn 1 || return 1
  : >"$STUB/gone"
  finish || return 1
  ((RC != 0)) || { fail "exit 0 after the chat vanished"; return 1; }
  (($(sends) == 1)) || fail "expected 1 send, got $(sends)"
}

case_watch_since() {
  local since
  since=$(now_ms)
  set_turn idle $((since + 1))
  start_watch "$since"
  finish || return 1
  ((RC == 0)) || { fail "exit $RC"; return 1; }
  [[ $(last_line) == "chat-1 idle" ]] || { fail "turn ended after SINCE_MS, printed '$(last_line)'"; return 1; }

  rm -f "$STUB/polls"
  set_turn idle $((since - 1000))
  start_watch "$since"
  wait_until sent_or_polled 0 4 || { fail "watch stopped polling on an old turn"; return 1; }
  running || { fail "a turn that ended before SINCE_MS counted: '$(last_line)'"; return 1; }
  [[ ! -s $STUB/stdout ]] || fail "printed '$(last_line)' for an old turn"
}

case_watch_missing() {
  if [[ $BACKEND == orca ]]; then
    echo '{"ok":true,"result":{"agents":[]}}' >"$STUB/agents.json"
  else
    : >"$STUB/gone"
  fi
  start_watch "$(now_ms)"
  finish || return 1
  ((RC == 0)) || { fail "exit $RC"; return 1; }
  [[ $(last_line) == "chat-1 missing" ]] || fail "printed '$(last_line)'"
}

case_wait_timeout() {
  start_chain
  hold_turn 1 || return 1 # at least 3 waits have exited 2 by now
  : >"$STUB/auto"
  end_turn 1
  finish || return 1
  ((RC == 0)) || { fail "exit $RC"; return 1; }
  (($(sends) == 3)) || fail "expected 3 sends, got $(sends)"
}

case_multiline() {
  printf 'alpha\nbeta\ngamma\n' >"$STUB/multi"
  : >"$STUB/auto"
  POLL_SECS=0.05 start "$BIN/rex-chain.sh" chat-1 "$STUB/multi"
  finish || return 1
  ((RC == 0)) || { fail "exit $RC"; return 1; }
  (($(sends) == 1)) || { fail "expected 1 send, got $(sends)"; return 1; }
  [[ $(sed 's/ *$//' "$STUB/send.1") == "alpha beta gamma" && $(grep -c '' "$STUB/send.1") == 1 ]] ||
    fail "sent '$(cat "$STUB/send.1")'"
}

run() { # backend case-function title
  local name="$1: $3" log
  BACKEND=$1
  export STUB="$TMP/$1-$2"
  export HOME="$STUB/home"
  mkdir -p "$HOME/.local/state/rex-turns"
  log=$STUB/log
  if "$2" >"$log"; then
    echo "PASS $name"
    PASSED=$((PASSED + 1))
  else
    echo "FAIL $name"
    cat "$log"
    [[ -s $STUB/stderr ]] && sed 's/^/  stderr: /' "$STUB/stderr"
    FAILED=$((FAILED + 1))
  fi
  if [[ -n $PID ]]; then
    kill "$PID" 2>/dev/null
    wait "$PID" 2>/dev/null
    PID=
  fi
}

for backend in orca rex; do
  run "$backend" case_order "1 sends in order, each after the previous turn ended"
  run "$backend" case_last_line "2 last output line"
  run "$backend" case_failed_send "3 failed send stops the chain"
  run "$backend" case_vanished "4 vanished chat stops the chain"
  run "$backend" case_watch_since "5 watch honours SINCE_MS"
  run "$backend" case_watch_missing "6 watch reports a missing chat"
  if [[ $backend == orca ]]; then
    run orca case_wait_timeout "7 wait timeout keeps waiting"
  else
    run rex case_multiline "7 multi-line message is sent as one line"
  fi
done

echo "$PASSED passed, $FAILED failed"
((FAILED == 0))
