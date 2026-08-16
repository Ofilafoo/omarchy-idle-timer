#!/usr/bin/env bash
set -Eeuo pipefail

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
test_root="$(mktemp -d)"
trap 'rm -rf "$test_root"' EXIT

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
assert_file() { [[ -f $1 ]] || fail "missing file: $1"; }
assert_eq() { [[ $1 == "$2" ]] || fail "expected '$2', got '$1'"; }

setup_home() {
  local name=$1
  test_home="$test_root/$name"
  test_bin="$test_home/bin"
  mkdir -p "$test_home/.config/omarchy" "$test_home/.local/state/omarchy/toggles" "$test_bin"
  printf '%s\n' '{"version":1,"idle":{"screensaver":900,"lock":1800},"keep":"yes"}' > "$test_home/.config/omarchy/shell.json"

  ln -s "$(command -v jq)" "$test_bin/jq"
  ln -s "$(command -v flock)" "$test_bin/flock"
  ln -s "$(command -v date)" "$test_bin/date"
  ln -s "$(command -v systemctl)" "$test_bin/systemctl.real"

  printf '%s\n' '#!/usr/bin/env bash' 'printf "%s\n" "$*" >> "$HOME/systemctl.log"' > "$test_bin/systemctl"
  printf '%s\n' '#!/usr/bin/env bash' \
    'if [[ ${1:-} == screensaver-off ]]; then [[ -f "$HOME/.local/state/omarchy/toggles/screensaver-off" ]]; else exit 2; fi' \
    > "$test_bin/omarchy-toggle-enabled"
  printf '%s\n' '#!/usr/bin/env bash' \
    '[[ ${1:-} == screensaver-off ]] || exit 2' \
    'case ${2:-} in on) touch "$HOME/.local/state/omarchy/toggles/screensaver-off";; off) rm -f "$HOME/.local/state/omarchy/toggles/screensaver-off";; *) exit 2;; esac' \
    > "$test_bin/omarchy-toggle"
  printf '%s\n' '#!/usr/bin/env bash' \
    'printf "%s\n" "$*" > "$HOME/systemd-run.log"' > "$test_bin/systemd-run"
  chmod +x "$test_bin/systemctl" "$test_bin/omarchy-toggle" "$test_bin/omarchy-toggle-enabled" "$test_bin/systemd-run"
  export HOME="$test_home" PATH="$test_bin:/usr/bin"
}

test_cycle_timer() {
  setup_home cycle
  "$project_dir/cycle-timer" 7
  assert_eq "$(jq -r '.idle.screensaver' "$HOME/.config/omarchy/shell.json")" 420
  assert_eq "$(jq -r '.idle.lock' "$HOME/.config/omarchy/shell.json")" 840
  assert_eq "$(jq -r '.keep' "$HOME/.config/omarchy/shell.json")" yes
  assert_file "$HOME/.local/state/omarchy/io.github.ofilafoo.idle-timer/locks/shell-config.lock"
  if "$project_dir/cycle-timer" 0 >/dev/null 2>&1; then fail 'invalid minutes accepted'; fi
}

test_concurrent_config_updates() {
  setup_home cycle-race
  local pids=() minute
  for minute in $(seq 1 40); do
    "$project_dir/cycle-timer" "$minute" & pids+=("$!")
  done
  for minute in "${pids[@]}"; do wait "$minute"; done
  jq -e '.version == 1 and .keep == "yes" and (.idle.screensaver >= 60) and (.idle.screensaver <= 2400) and .idle.lock == (.idle.screensaver * 2)' \
    "$HOME/.config/omarchy/shell.json" >/dev/null
}

test_systemd_lifecycle() {
  setup_home lifecycle
  "$project_dir/stay-awake-for" 30
  assert_file "$HOME/.local/state/omarchy/indicators/stay-awake"
  assert_file "$HOME/.local/state/omarchy/io.github.ofilafoo.idle-timer/stay-awake-until"
  rg -q -- '--unit=omarchy-idle-timer-io-github-ofilafoo --on-active=30m .*stay-awake-for resume' "$HOME/systemd-run.log"
  "$project_dir/stay-awake-for" resume
  [[ ! -e $HOME/.local/state/omarchy/indicators/stay-awake ]] || fail 'indicator survived resume'
  [[ ! -e $HOME/.local/state/omarchy/toggles/screensaver-off ]] || fail 'screensaver state not restored'
}

test_cleanup_and_lock_inode() {
  setup_home cleanup
  "$project_dir/stay-awake-for" indefinite
  local lock="$HOME/.local/state/omarchy/io.github.ofilafoo.idle-timer/locks/operation.lock"
  local legacy_lock="$HOME/.local/state/omarchy/io.github.ofilafoo.idle-timer/operation.lock"
  local inode_before legacy_inode_before
  inode_before="$(stat -c %i "$lock")"
  legacy_inode_before="$(stat -c %i "$legacy_lock")"
  flock "$legacy_lock" bash -c 'touch "$HOME/legacy-lock-held"; sleep 0.3' & local holder_pid=$!
  while [[ ! -e $HOME/legacy-lock-held ]]; do sleep 0.01; done
  "$project_dir/cleanup" & local blocked_pid=$!
  sleep 0.05
  kill -0 "$blocked_pid" 2>/dev/null || fail 'new cleanup bypassed legacy lock'
  wait "$holder_pid" "$blocked_pid"
  "$project_dir/cleanup" & local cleanup_pid=$!
  "$project_dir/stay-awake-for" resume & local resume_pid=$!
  wait "$cleanup_pid" "$resume_pid"
  assert_eq "$(stat -c %i "$lock")" "$inode_before"
  assert_eq "$(stat -c %i "$legacy_lock")" "$legacy_inode_before"
  "$project_dir/cleanup"
  assert_eq "$(stat -c %i "$lock")" "$inode_before"
  assert_eq "$(stat -c %i "$legacy_lock")" "$legacy_inode_before"
  rg -q -- '--user stop omarchy-idle-timer-io-github-ofilafoo.timer omarchy-idle-timer-io-github-ofilafoo.service' "$HOME/systemctl.log"
}

test_cycle_timer
test_concurrent_config_updates
test_systemd_lifecycle
test_cleanup_and_lock_inode
printf 'All Idle Timer regression tests passed.\n'
