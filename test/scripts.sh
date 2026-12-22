#!/usr/bin/env bash
# Behaviour tests for the chain and watch scripts, against stub `rex`, `orca`, and `tern`.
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

# The stubs keep their records and switches in $STUB:
#   send.N, target.N  text and addressee of the Nth send attempt
#   sent_at.N         epoch ms at which the Nth send arrived
#   fail_send         N: the Nth send fails
#   auto              present: every turn ends as soon as it starts
#   gone              present: the chat no longer exists
#   down              present: Tern is not running
#   slow              one line per Enter that the chat drops because omp still starts
#   exited            present: the program in the block ended, the tab is still open
#   blip              present: the next `tern inspect` alone does not list the block
# The tern stub also keeps the pane's working flag and the omp session file $SESSION.
cat >"$TMP/stubs/common" <<'EOF'
now_ms() { perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000'; }
iso() {
  perl -MPOSIX=strftime -e 'printf "%s.%03dZ\n", strftime("%Y-%m-%dT%H:%M:%S", gmtime($ARGV[0] / 1000)), $ARGV[0] % 1000' "$1"
}
# entry <user|skill-prompt|stop|toolUse|aborted|crashed|error|session_exit|session_activation|subagent_reactivation> [epoch ms] [text]: add a session line.
# crashed: the aborted message that omp adds at its next start, after it was killed.
entry() {
  local at content='[]'
  at=$(iso "${2:-$(now_ms)}")
  [[ -n ${3:-} ]] && content="[{\"type\":\"text\",\"text\":\"$3\"}]"
  case $1 in
    skill-prompt | session_* | subagent_*) echo "{\"type\":\"custom\",\"customType\":\"$1\",\"timestamp\":\"$at\"}" ;;
    crashed) echo "{\"type\":\"message\",\"timestamp\":\"$at\",\"message\":{\"role\":\"assistant\",\"content\":[],\"stopReason\":\"aborted\",\"errorMessage\":\"Previous OMP process exited before completing the turn.\"}}" ;;
    user) echo "{\"type\":\"message\",\"timestamp\":\"$at\",\"message\":{\"role\":\"user\",\"content\":$content}}" ;;
    *) echo "{\"type\":\"message\",\"timestamp\":\"$at\",\"message\":{\"role\":\"assistant\",\"content\":$content,\"stopReason\":\"$1\"}}" ;;
  esac >>"$SESSION"
}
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
# tern inspect --json --window "" | send --window "" <block> paste <text> | send --window "" <block> keys enter
cat >"$TMP/stubs/tern" <<'EOF'
#!/usr/bin/env bash
. "$(dirname "$0")/common"
case $1 in
  inspect) [[ $# == 4 && $2 == --json && $3 == --window && -z $4 ]] || exit 64 ;;
  send) [[ $# == 6 && $2 == --window && -z $3 ]] || exit 64 ;;
  *) exit 64 ;;
esac
[[ $1 == inspect ]] && echo poll >>"$STUB/polls"
[[ -e $STUB/down ]] && { echo "no Tern is running" >&2; exit 1; }
if [[ $1 == inspect ]]; then
  if [[ -e $STUB/gone || -e $STUB/blip ]]; then
    rm -f "$STUB/blip"
    echo '{"panes":[]}'
    exit 0
  fi
  working=$(cat "$STUB/working" 2>/dev/null || echo false)
  file=null
  [[ -e $SESSION ]] && file="\"$SESSION\""
  exited=null
  [[ -e $STUB/exited ]] && exited=1
  echo "{\"panes\":[{\"pane\":7,\"exited\":$exited,\"working\":$working,\"omp_session_file\":$file}]}"
  exit 0
fi
case $5 in
  paste)
    record_send "$4" "$6" || { echo "no block is called $4" >&2; exit 1; }
    ;;
  keys)
    echo "$4 $6" >>"$STUB/keys"
    if [[ -s $STUB/slow ]]; then
      sed -i.bak 1d "$STUB/slow"
      exit 0
    fi
    echo true >"$STUB/working"
    entry user
    if [[ -e $STUB/auto ]]; then
      entry stop $(($(now_ms) + 1))
      echo false >"$STUB/working"
    fi
    ;;
  *) exit 64 ;;
esac
EOF
chmod +x "$TMP/stubs/orca" "$TMP/stubs/rex" "$TMP/stubs/tern"
export PATH="$TMP/stubs:$PATH" ENTER_SECS=0.05

. "$TMP/stubs/common"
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
    POLL_SECS=0.05 start "$BIN/$BACKEND-chain.sh" "$CHAT" "$STUB/msg1" "$STUB/msg2" "$STUB/msg3"
  fi
}

start_watch() { # since-ms
  if [[ $BACKEND == orca ]]; then
    SINCE_MS=$1 POLL_SECS=0.05 start "$BIN/watch.sh" chat-1
  else
    SINCE_MS=$1 POLL_SECS=0.05 start "$BIN/$BACKEND-watch.sh" "$CHAT"
  fi
}

# set_turn <working|idle> <epoch ms>: what the chat reports about its turn.
set_turn() {
  if [[ $BACKEND == orca ]]; then
    echo "{\"ok\":true,\"result\":{\"agents\":[{\"orcaSessionId\":\"chat-1\",\"state\":\"$1\",\"updatedAt\":$2}]}}" >"$STUB/agents.json"
  elif [[ $BACKEND == tern ]]; then
    : >"$SESSION"
    if [[ $1 == working ]]; then
      entry toolUse "$2"
      echo true >"$STUB/working"
    else
      entry stop "$2"
      echo false >"$STUB/working"
    fi
  else
    echo "$1 $2" >"$HOME/.local/state/rex-turns/chat-1.new"
    mv "$HOME/.local/state/rex-turns/chat-1.new" "$HOME/.local/state/rex-turns/chat-1"
  fi
}

# end_turn <n>: end the turn that message n started.
end_turn() {
  if [[ $BACKEND == orca ]]; then
    : >"$STUB/ended.req-$1"
  elif [[ $BACKEND == tern ]]; then
    turn_ends stop
  else
    sleep 0.01 # a turn cannot end in the same millisecond as its send
    set_turn idle "$(now_ms)"
  fi
}

# turn_ends <entry>...: the tern chat adds these entries to its session, then stops working.
turn_ends() {
  local kind
  sleep 0.01 # a turn cannot end in the same millisecond as its send
  echo true >"$STUB/working"
  for kind in "$@"; do entry "$kind"; done
  echo false >"$STUB/working"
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
  [[ $BACKEND != orca ]] && set_turn idle 1000 # left over from an earlier turn
  start_chain
  for n in 1 2; do
    hold_turn "$n" || return 1
    ended=$(now_ms)
    end_turn "$n"
  done
  finish || return 1
  ((RC == 0)) || { fail "exit $RC"; return 1; }
  (($(sends) == 3)) || { fail "expected 3 sends, got $(sends)"; return 1; }
  target=$CHAT
  [[ $BACKEND == orca ]] && target=orca_session_id:chat-1
  for n in 1 2 3; do
    [[ $(sed 's/ *$//' "$STUB/send.$n") == "message $n" ]] || { fail "send $n carried '$(cat "$STUB/send.$n")'"; return 1; }
    [[ $(cat "$STUB/target.$n") == "$target" ]] || { fail "send $n went to $(cat "$STUB/target.$n")"; return 1; }
  done
  if [[ $BACKEND != orca ]]; then
    [[ $(cat "$STUB/keys") == "$CHAT enter"$'\n'"$CHAT enter"$'\n'"$CHAT enter" ]] || { fail "expected one enter per message"; return 1; }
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
  [[ $(last_line) == "$CHAT idle" ]] || { fail "turn ended after SINCE_MS, printed '$(last_line)'"; return 1; }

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
  [[ $(last_line) == "$CHAT missing" ]] || fail "printed '$(last_line)'"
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

# chain_stops: the chain fails on the turn of message 1, names it, and sends nothing more.
chain_stops() {
  finish || return 1
  ((RC != 0)) || { fail "exit 0"; return 1; }
  (($(sends) == 1)) || { fail "expected 1 send, got $(sends)"; return 1; }
  [[ $(grep -c '' "$STUB/stderr") == 1 && $(cat "$STUB/stderr") == *"$STUB/msg1"* ]] ||
    fail "stderr is not one line that names the message"
}

# watch_prints <state>: the started watch exits 0 with that state.
watch_prints() {
  finish || return 1
  ((RC == 0)) || { fail "exit $RC"; return 1; }
  [[ $(last_line) == "$CHAT $1" ]] || fail "printed '$(last_line)', expected $1"
}

# keeps_waiting <why>: after several more checks the command still runs and has printed nothing.
keeps_waiting() {
  wait_until sent_or_polled 1000000 $(($(polls) + 4)) || { fail "$1: stopped checking"; return 1; }
  running || { fail "$1: exited, printed '$(last_line)'"; return 1; }
  [[ ! -s $STUB/stdout ]] || fail "$1: printed '$(last_line)'"
}

chain_finishes() {
  finish || return 1
  ((RC == 0)) || { fail "exit $RC"; return 1; }
  (($(sends) == 3)) || fail "expected 3 sends, got $(sends)"
}

case_tern_multiline() {
  printf 'alpha\nbeta\ngamma\n' >"$STUB/multi"
  POLL_SECS=0.05 start "$BIN/tern-chain.sh" "$CHAT" "$STUB/multi"
  finish || return 1
  ((RC == 0)) || { fail "exit $RC"; return 1; }
  (($(sends) == 1)) || { fail "expected 1 send, got $(sends)"; return 1; }
  [[ $(cat "$STUB/send.1") == $'alpha\nbeta\ngamma' ]] || { fail "sent '$(cat "$STUB/send.1")'"; return 1; }
  [[ $(cat "$STUB/keys") == "$CHAT enter" ]] || fail "expected one separate enter"
}

case_tern_esc_chain() {
  start_chain
  hold_turn 1 || return 1
  turn_ends aborted
  chain_stops
}

case_tern_restart_chain() {
  start_chain
  hold_turn 1 || return 1
  turn_ends toolUse session_exit aborted session_activation stop
  chain_stops
}

case_tern_error_chain() {
  start_chain
  hold_turn 1 || return 1
  turn_ends error
  chain_stops
}

case_tern_form() {
  start_chain
  hold_turn 1 || return 1
  entry toolUse
  hold_turn 1 || return 1
  entry error # omp retries it by itself, so the chat still works
  hold_turn 1 || return 1
  : >"$STUB/auto"
  turn_ends stop
  chain_finishes
}

case_tern_down() {
  local since
  start_chain
  hold_turn 1 || return 1
  : >"$STUB/down"
  : >"$STUB/auto"
  turn_ends stop
  keeps_waiting "chain, Tern down" || return 1
  (($(sends) == 1)) || { fail "sent while Tern was down"; return 1; }
  rm "$STUB/down"
  chain_finishes || return 1

  since=$(now_ms)
  set_turn idle $((since + 1))
  : >"$STUB/down"
  start_watch "$since"
  keeps_waiting "watch, Tern down" || return 1
  rm "$STUB/down"
  watch_prints idle
}

case_tern_blip() {
  local since
  since=$(now_ms)
  set_turn working $((since + 1))
  : >"$STUB/blip"
  start_watch "$since"
  keeps_waiting "block absent once" || return 1
  turn_ends stop
  watch_prints idle || return 1

  start_chain
  hold_turn 1 || return 1
  : >"$STUB/blip"
  hold_turn 1 || return 1
  : >"$STUB/auto"
  turn_ends stop
  chain_finishes
}

case_tern_resumed() {
  local since
  since=$(now_ms)
  set_turn working $((since + 1))
  start_watch "$since"
  turn_ends session_exit aborted
  keeps_waiting "interrupted, not yet resumed" || return 1
  echo true >"$STUB/working"
  entry session_activation
  keeps_waiting "resumed turn still open" || return 1
  turn_ends stop
  watch_prints resumed || return 1

  turn_ends user stop # the user went on after the restart
  start_watch "$since"
  watch_prints idle
}

case_tern_crash() {
  local since
  since=$(now_ms)
  set_turn working $((since + 1))
  start_watch "$since"
  turn_ends session_activation crashed
  keeps_waiting "crashed, not yet resumed" || return 1
  turn_ends stop
  watch_prints resumed
}

case_tern_new_message() {
  local since
  since=$(now_ms)
  set_turn idle $((since + 1))
  entry skill-prompt
  start_watch "$since"
  keeps_waiting "message not answered yet" || return 1
  turn_ends stop
  watch_prints idle
}

case_tern_lost_jobs() {
  local since
  set_turn idle "$(now_ms)"
  sleep 0.01
  since=$(now_ms)
  sleep 0.01
  turn_ends session_exit session_activation subagent_reactivation
  start_watch "$since"
  keeps_waiting "subagents came back" || return 1
  turn_ends stop
  watch_prints idle || return 1

  sleep 0.01
  since=$(now_ms)
  start_watch "$since"
  keeps_waiting "background job runs" || return 1
  turn_ends session_exit session_activation
  watch_prints stopped || return 1

  sleep 0.01
  start_watch "$(now_ms)" # the restart came before this watch
  watch_prints stopped
}

case_tern_send_after_restart() {
  turn_ends stop session_exit session_activation
  sleep 0.01
  printf '1\n2\n3\n' >"$STUB/slow"
  : >"$STUB/auto"
  start_chain
  chain_finishes || return 1
  [[ ! -s $STUB/slow ]] || fail "the chat never took the message"
}

case_tern_last_send_dropped() {
  turn_ends toolUse # omp was killed in this turn
  sleep 0.01
  printf '1\n2\n' >"$STUB/slow"
  echo "only message" >"$STUB/msg1"
  start "$BIN/tern-chain.sh" "$CHAT" "$STUB/msg1"
  finish || return 1
  ((RC == 0)) || { fail "exit $RC"; return 1; }
  [[ $(cat "$STUB/working") == true ]] || { fail "exited before the chat took the message"; return 1; }
  (($(sends) == 1)) || fail "expected 1 paste, got $(sends)"
}

case_tern_program_ended() {
  local since
  since=$(now_ms)
  set_turn working $((since + 1))
  : >"$STUB/exited"
  start_watch "$since"
  watch_prints missing
}

case_tern_esc_watch() {
  local since
  since=$(now_ms)
  set_turn working $((since + 1))
  turn_ends aborted
  start_watch "$since"
  watch_prints stopped || return 1

  turn_ends user stop # the user steered the chat
  start_watch "$since"
  watch_prints idle
}

case_tern_exit_after_stop() {
  start_chain
  hold_turn 1 || return 1
  : >"$STUB/auto"
  turn_ends stop session_exit
  chain_finishes || return 1
  start_watch 0
  watch_prints idle
}

case_tern_last_reply() {
  local out
  entry stop "" "older reply"
  entry stop "" "last reply"
  entry aborted
  entry toolUse "" " "
  printf '{"type":"message","message":{"role":"assistant","content":[{"type":"te' >>"$SESSION"
  : >"$STUB/down"
  out=$("$BIN/tern-last-reply.sh" sess-1 2>"$STUB/stderr") || { fail "exit $?"; return 1; }
  [[ $out == "last reply" ]] || { fail "printed '$out'"; return 1; }
  if "$BIN/tern-last-reply.sh" no-such-session >/dev/null 2>&1; then fail "exit 0 without a session file"; fi
}

case_tern_error_watch() {
  local since
  since=$(now_ms)
  set_turn working $((since + 1))
  turn_ends error
  start_watch "$since"
  watch_prints stopped
}

case_tern_partial_line() {
  local since
  since=$(now_ms)
  set_turn idle $((since + 1))
  printf '{"type":"message","message":{"role":"assistant","conte' >>"$SESSION"
  start_watch "$since"
  watch_prints idle
}

run() { # backend case-function title
  local name="$1: $3" log
  BACKEND=$1
  CHAT=chat-1
  [[ $1 == tern ]] && CHAT=7
  export STUB="$TMP/$1-$2"
  export HOME="$STUB/home"
  export SESSION="$HOME/.omp/agent/sessions/-proj-/2026-01-01T00-00-00-000Z_sess-1.jsonl"
  mkdir -p "$HOME/.local/state/rex-turns" "${SESSION%/*}"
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

for backend in orca rex tern; do
  run "$backend" case_order "1 sends in order, each after the previous turn ended"
  run "$backend" case_last_line "2 last output line"
  run "$backend" case_failed_send "3 failed send stops the chain"
  run "$backend" case_vanished "4 vanished chat stops the chain"
  run "$backend" case_watch_since "5 watch honours SINCE_MS"
  run "$backend" case_watch_missing "6 watch reports a missing chat"
  if [[ $backend == orca ]]; then
    run orca case_wait_timeout "7 wait timeout keeps waiting"
  elif [[ $backend == rex ]]; then
    run rex case_multiline "7 multi-line message is sent as one line"
  else
    run tern case_tern_multiline "7 multi-line message arrives with its line breaks"
    run tern case_tern_esc_chain "8 Esc stops the chain"
    run tern case_tern_restart_chain "9 restart mid turn stops the chain"
    run tern case_tern_error_chain "10 error stops the chain"
    run tern case_tern_form "11 a chat waiting in a form keeps the chain waiting"
    run tern case_tern_down "12 Tern not running keeps chain and watch waiting"
    run tern case_tern_blip "13 block absent once is not missing"
    run tern case_tern_resumed "14 watch prints resumed once the resumed turn ended"
    run tern case_tern_esc_watch "15 watch prints stopped after Esc"
    run tern case_tern_exit_after_stop "16 exit after a clean stop is no interruption"
    run tern case_tern_last_reply "17 last reply while Tern is not running"
    run tern case_tern_error_watch "18 watch prints stopped after an error"
    run tern case_tern_partial_line "19 half-written last line"
    run tern case_tern_crash "20 watch prints resumed after a crash without an exit entry"
    run tern case_tern_program_ended "21 a tab whose program ended is missing"
    run tern case_tern_new_message "22 an unanswered skill message keeps watch waiting"
    run tern case_tern_lost_jobs "23 watch prints stopped when a restart ended background jobs"
    run tern case_tern_send_after_restart "24 chain goes on in a chat that a restart brought back"
    run tern case_tern_last_send_dropped "25 presses Enter until the chat takes the last message"
  fi
done

echo "$PASSED passed, $FAILED failed"
((FAILED == 0))
