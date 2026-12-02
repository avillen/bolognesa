#!/usr/bin/env bash
set -euo pipefail

repo_dir=$(cd "$(dirname "$0")/../.." && pwd)
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT
mkdir -p "$test_dir/bin" "$test_dir/git"

sha=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
old=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
state=$test_dir/git/bolognesa-deployed-sha

cat > "$test_dir/bin/gh" <<'EOF2'
#!/usr/bin/env bash
printf '%s 456\n' "$MOCK_SHA"
EOF2
cat > "$test_dir/bin/git" <<'EOF2'
#!/usr/bin/env bash
case "$1" in
  rev-parse) echo "$MOCK_GIT_DIR" ;;
  status) printf '%s' "${MOCK_DIRTY:-}" ;;
  *) printf 'git %s\n' "$*" >> "$MOCK_LOG" ;;
esac
EOF2
cat > "$test_dir/bin/make" <<'EOF2'
#!/usr/bin/env bash
printf 'make %s\n' "$*" >> "$MOCK_LOG"
[[ ${MOCK_DEPLOY_FAILS:-0} == 0 ]]
EOF2
chmod +x "$test_dir/bin/"*

export PATH="$test_dir/bin:$PATH" MOCK_SHA="$sha" MOCK_GIT_DIR="$test_dir/git" MOCK_LOG="$test_dir/log"
script=$repo_dir/deploy/compose/scripts/scheduled-release.sh

# Same SHA: nothing to deploy.
echo "$sha" > "$state"; : > "$MOCK_LOG"
bash "$script"
test ! -s "$MOCK_LOG"

# Deploy failure: non-zero, state untouched.
echo "$old" > "$state"
if MOCK_DEPLOY_FAILS=1 bash "$script" > /dev/null 2>&1; then echo 'Failed deploy returned success' >&2; exit 1; fi
test "$(cat "$state")" = "$old"

# Dirty tree: refuses before any checkout or deploy.
: > "$MOCK_LOG"
if MOCK_DIRTY=' M file' bash "$script" > /dev/null 2>&1; then echo 'Dirty tree was accepted' >&2; exit 1; fi
test ! -s "$MOCK_LOG"

# New SHA: checkout, deploy with run id, state updated.
bash "$script"
grep -qx "git checkout --quiet --detach $sha" "$MOCK_LOG"
grep -qx "make deploy-release COMMIT_SHA=$sha DEPLOY_RUN_ID=456" "$MOCK_LOG"
test "$(cat "$state")" = "$sha"
echo 'Scheduled release validation passed'
