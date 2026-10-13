#!/usr/bin/env bash
# Source from a build/verification script. This helper owns EXIT/INT/TERM traps;
# register relay children through SEQRA_CLEANUP_RELAY_PID instead of another trap.
_SEQRA_CLEANUP_SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/cleanup-mac-artifacts.py"
SEQRA_CLEANUP_TARGETS=()
SEQRA_CLEANUP_ROOT=""
SEQRA_CLEANUP_RELAY_PID="${SEQRA_CLEANUP_RELAY_PID:-}"

seqra_register_cleanup() {
  if [[ $# -lt 2 || -z "$1" ]]; then
    echo "Usage: seqra_register_cleanup <owned-work-root> <build-target...>" >&2
    return 2
  fi
  if [[ -n "$SEQRA_CLEANUP_ROOT" && "$SEQRA_CLEANUP_ROOT" != "$1" ]]; then
    echo "Refusing to replace an already registered cleanup root" >&2
    return 2
  fi
  SEQRA_CLEANUP_ROOT="$1"
  shift
  SEQRA_CLEANUP_TARGETS+=("$@")
  trap '_seqra_cleanup_exit "$?"' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
}

_seqra_cleanup_relay() {
  local relay_pid="${SEQRA_CLEANUP_RELAY_PID:-}" parent attempt
  [[ -n "$relay_pid" ]] || return 0
  if [[ ! "$relay_pid" =~ ^[1-9][0-9]*$ ]]; then
    echo "Refusing invalid cleanup relay PID: $relay_pid" >&2
    return 1
  fi
  # An ended relay needs only reaping. Never signal a PID without confirming
  # that it is still our own immediate child (open -W is not the app's PID).
  if ! kill -0 "$relay_pid" 2>/dev/null; then
    wait "$relay_pid" 2>/dev/null || true
    SEQRA_CLEANUP_RELAY_PID=""
    return 0
  fi
  if ! parent="$(/bin/ps -p "$relay_pid" -o ppid=)"; then
    echo "Cannot verify ownership of cleanup relay $relay_pid" >&2
    return 1
  fi
  parent="${parent//[[:space:]]/}"
  if [[ "$parent" != "$$" ]]; then
    echo "Refusing cleanup relay $relay_pid: not this shell's child" >&2
    return 1
  fi
  kill -TERM "$relay_pid" || return 1
  for ((attempt=0; attempt<50; attempt++)); do
    kill -0 "$relay_pid" 2>/dev/null || break
    sleep 0.1
  done
  if kill -0 "$relay_pid" 2>/dev/null; then
    kill -KILL "$relay_pid" || return 1
  fi
  wait "$relay_pid" 2>/dev/null || true
  SEQRA_CLEANUP_RELAY_PID=""
}

seqra_cleanup_registered() {
  [[ -n "$SEQRA_CLEANUP_ROOT" ]] || return 0
  _seqra_cleanup_relay || return "$?"
  # -I ignores PYTHONPATH and user-site imports. Neither ps nor lsregister can
  # be replaced via environment variables; tests inject dependencies in Python.
  /usr/bin/python3 -I "$_SEQRA_CLEANUP_SCRIPT" --root "$SEQRA_CLEANUP_ROOT" "${SEQRA_CLEANUP_TARGETS[@]}"
}

_seqra_cleanup_exit() {
  local original_status="$1" cleanup_status=0
  trap - EXIT INT TERM
  seqra_cleanup_registered || cleanup_status=$?
  if [[ "$original_status" == 0 && "$cleanup_status" != 0 ]]; then
    original_status="$cleanup_status"
  fi
  exit "$original_status"
}
