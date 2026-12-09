# Sourced by the scripts in this directory from the repository root. Owns the
# per-worktree names and port; every helper must derive them from here.
worktree=$(git rev-parse --show-toplevel)
checksum=$(printf '%s' "$worktree" | cksum | awk '{print $1}')
project="bolognesa-dev-$checksum"
dev_port=$((20000 + checksum % 30000))
lock="${TMPDIR:-/tmp}/bolognesa-dev-$checksum.lock"

# Serializes Docker startup and teardown for this worktree; released on exit.
acquire_dev_lock() {
  i=0
  until mkdir "$lock" 2>/dev/null; do
    i=$((i + 1))
    if [ "$i" -ge 300 ]; then
      echo "Timed out waiting for development startup: $lock" >&2
      exit 1
    fi
    sleep 2
  done
  trap 'rmdir "$lock"' EXIT
  trap 'exit 1' HUP INT TERM
}
