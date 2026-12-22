# Sourced by rex-chain.sh and rex-watch.sh. Turn state comes from bin/rex-turn-hook.ts.

# turn_done <block-id> <since epoch ms>: 0 = a turn ended after <since>, 1 = not yet, 2 = block gone.
turn_done() {
  local state='' at=0
  read -r state at 2>/dev/null <"$HOME/.local/state/rex-turns/$1" || true
  if [[ $state == idle ]] && ((at > $2)); then return 0; fi
  rex block inspect -s "$1" "$1" >/dev/null 2>&1 || return 2
  return 1
}

now_ms() { perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000'; }
