#!/usr/bin/env bash
set -euo pipefail
# Everything lives in a function so `git checkout` cannot rewrite this file mid-run.
main() {
  cd "$(dirname "$0")/../../.."
  workflow=${DEPLOY_WORKFLOW:-container-image.yml}
  git_dir=$(git rev-parse --absolute-git-dir)
  state_file=$git_dir/bolognesa-deployed-sha
  if command -v flock > /dev/null; then
    exec 9> "$git_dir/bolognesa-scheduled-release.lock"
    flock -n 9 || { echo 'Another scheduled release is running' >&2; return 1; }
  fi
  run=$(gh run list --workflow "$workflow" --branch main --event push --status success --limit 1 \
    --json headSha,databaseId --jq '.[0] | select(.) | "\(.headSha) \(.databaseId)"')
  [[ -n $run ]] || { echo 'No successful main image run found' >&2; return 1; }
  read -r sha run_id <<< "$run"
  [[ $sha =~ ^[0-9a-f]{40}$ && $run_id =~ ^[0-9]+$ ]] || { echo 'Unexpected run data from GitHub' >&2; return 1; }
  if [[ $(cat "$state_file" 2> /dev/null || true) == "$sha" ]]; then
    echo "Already deployed $sha"
    return 0
  fi
  [[ -z $(git status --porcelain --untracked-files=no) ]] || { echo 'Working tree is dirty; refusing to deploy' >&2; return 1; }
  git fetch --quiet origin main
  git checkout --quiet --detach "$sha"
  make deploy-release "COMMIT_SHA=$sha" "DEPLOY_RUN_ID=$run_id"
  printf '%s\n' "$sha" > "$state_file"
  echo "Scheduled release deployed $sha"
}
main "$@"; exit
