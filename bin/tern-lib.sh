# Sourced by tern-chain.sh, tern-watch.sh, and tern-last-reply.sh. All reading of `tern inspect`
# and of omp session files lives here.

now_ms() { perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000'; }

# chat_state <block-id> <since epoch ms>: print one state.
#   unknown  Tern did not answer
#   gone     Tern does not list the block, or its program ended
#   untouched  the chat is idle and has taken no message after <since>
#   open     a turn is running or about to start
#   clean    the turn ended with stop
#   steered  as clean, after an interruption and a new message from the user
#   resumed  as clean, after a Tern restart or crash interrupted it
#   exited   a Tern restart or crash interrupted the turn; omp may still continue it
#   stalled  a restart ended the background jobs the idle chat waited for; only subagents come back
#   stopped  Esc, an error, or any other stop reason
chat_state() {
  local panes pane working file
  panes=$(tern inspect --json --window "" 2>/dev/null) || { echo unknown; return; }
  pane=$(jq -r --arg id "$1" '.panes | map(select((.pane | tostring) == $id))
    | if length == 0 or .[0].exited != null then "gone" else .[0] | "\(.working) \(.omp_session_file // "")" end' 2>/dev/null <<<"$panes") || pane=
  case $pane in
    '') echo unknown; return ;;
    gone) echo gone; return ;;
  esac
  # `working` was read before the session file, so a turn that ends in between stays open until the next check.
  working=${pane%% *}
  file=${pane#* }
  [[ $working == false ]] || { echo open; return; }
  [[ -f $file ]] || { echo untouched; return; }
  # `fromjson?` skips a half-written last line.
  { LC_ALL=C grep -E '"role":"(assistant|user)"|"customType":"(session_exit|session_activation|subagent_reactivation|skill-prompt)"' "$file" || true; } |
    jq -Rrn --argjson since "$2" '
      # Session timestamps are fixed-width ISO 8601, so they compare as strings.
      (($since / 1000 | floor | todate)[0:19] + "." + ($since % 1000 + 1000 | tostring)[1:] + "Z") as $from
      | reduce (inputs | fromjson?) as $e ({};
          if $e.customType == "session_exit" then
            .exit = true | if .open and $e.timestamp > $from then .restarted = true else . end
          elif $e.customType == "session_activation" then
            .stalled = (.open == false)
          elif $e.customType == "subagent_reactivation" then .stalled = false
          elif $e.customType == "skill-prompt" or $e.message.role == "user" then
            .open = true | .unanswered = true | .exit = false | .stalled = false
            | if .restarted then .restarted = false | .escaped = true else . end
          elif $e.message.role == "assistant" then
            $e.message.stopReason as $reason
            # After a crash there is no session_exit, only the error message that omp adds at its next start.
            | ($reason == "aborted" and (.exit or ($e.message.errorMessage // "" | startswith("Previous OMP process exited")))) as $by_exit
            | if $e.timestamp > $from then
                .last = {reason: $reason, by_exit: $by_exit}
                | if $by_exit then .restarted = true elif $reason == "aborted" then .escaped = true else . end
              else . end
            | .open = ($reason == "toolUse") | .unanswered = false | .exit = false | .stalled = false
          else . end)
      | if .unanswered then "open"
        elif .last == null then (if .stalled then "stalled" elif .open then "open" else "untouched" end)
        elif .last.reason == "toolUse" then "open"
        elif .last.by_exit then "exited"
        elif .last.reason != "stop" then "stopped"
        elif .restarted then "resumed"
        elif .escaped then "steered"
        else "clean" end'
}

# last_reply <omp session id>: print the last assistant text of the session; fails when there is none.
last_reply() {
  local f file='' text
  for f in "$HOME"/.omp/agent/sessions/*/*_"$1".jsonl; do
    [[ -f $f ]] && file=$f
  done
  [[ -n $file ]] || { echo "no session file for $1" >&2; return 1; }
  text=$({ LC_ALL=C grep '"role":"assistant"' "$file" || true; } |
    jq -Rrn 'last(inputs | fromjson? | select(.message.role == "assistant")
      | [.message.content[]? | select(.type == "text") | .text] | join("\n")
      | select(test("\\S"))) // empty')
  [[ -n $text ]] || { echo "no reply in $file" >&2; return 1; }
  printf '%s\n' "$text"
}
