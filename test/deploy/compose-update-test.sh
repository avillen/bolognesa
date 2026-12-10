#!/usr/bin/env bash
set -euo pipefail
repo_dir=$(cd "$(dirname "$0")/../.." && pwd)
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT
mkdir -p "$test_dir/bin"
cat > "$test_dir/bin/docker" <<'MOCK'
#!/bin/sh
set -eu
if [ "${1:-}" = compose ]; then
 shift
 while [ "${1:-}" = --env-file ] || [ "${1:-}" = -f ] || [ "${1:-}" = --project-directory ]; do shift 2; done
 set -- compose "$@"
fi
case "$*" in
  pull*) echo pull >> "$MOCK_TRACE" ;;
  'image inspect'*) echo arm64 ;;
  'inspect --format'*)
    case "$*" in *Health*) echo healthy ;; *Running*) test -d "$DEPLOY_DIR/backups/.bolognesa-backup.lock"; if [ "$MOCK_FAIL" = stopped-backup ]; then echo false; else echo true; fi ;; *Image*) test -d "$DEPLOY_DIR/backups/.bolognesa-backup.lock"; echo "$MOCK_OLD_IMAGE" ;; *'.Destination "/var/lib/postgresql"'*) echo /existing/database ;; *) echo /unexpected/mount ;; esac ;;
  'compose ps -a -q db') test "$MOCK_FAIL" != missing-db && echo db-id ;;
  'compose ps -a -q app') echo app-id ;;
  'compose config --hash db') echo 'db stable-hash' ;;
  'compose exec -T db pg_restore --list'*) : ;;
  'compose stop app') echo stop >> "$MOCK_TRACE" ;;
  'compose exec -T db'*)
    echo backup >> "$MOCK_TRACE"
    test "$MOCK_FAIL" != backup && test "$MOCK_FAIL" != stopped-backup && test "$MOCK_FAIL" != hot-backup || exit 1
    echo 'synthetic nonempty dump'
    ;;
  'compose run --rm --no-deps app /app/bin/pending_migrations')
    echo pending >> "$MOCK_TRACE"
    case "$MOCK_FAIL" in hot*) exit 0 ;; check-fail) exit 1 ;; *) exit 10 ;; esac
    ;;
  'compose run --rm --no-deps app /app/bin/migrate')
    echo migrate >> "$MOCK_TRACE"
    test -d "$DEPLOY_DIR/backups/.bolognesa-backup.lock"
    if DEPLOY_BACKUP_LOCK_TOKEN= DEPLOY_BACKUP_PRUNE=yes sh "$MOCK_REPO_DIR/deploy/compose/scripts/backup.sh" >/dev/null 2>&1; then
      echo 'Concurrent backup bypassed the update lock' >&2; exit 1
    fi
    if DEPLOY_BACKUP_LOCK_TOKEN= sh "$MOCK_REPO_DIR/deploy/compose/scripts/prune-backups.sh" "$DEPLOY_DIR/backups" >/dev/null 2>&1; then
      echo 'Concurrent pruning bypassed the update lock' >&2; exit 1
    fi
    test "$MOCK_FAIL" != migration || exit 1
    ;;
  'compose up -d --force-recreate app') echo "activate:${BOLOGNESA_IMAGE:-unset}" >> "$MOCK_TRACE" ;;
  *) : ;;
esac
MOCK
cat > "$test_dir/bin/curl" <<'MOCK'
#!/bin/sh
set -eu
echo http >> "$MOCK_TRACE"
test "$MOCK_FAIL" != http && test "$MOCK_FAIL" != hot-http || exit 22
printf '200'
MOCK
chmod +x "$test_dir/bin/docker" "$test_dir/bin/curl"
export PATH="$test_dir/bin:$PATH" DEPLOY_HTTP_RETRIES=0 MOCK_REPO_DIR="$repo_dir"
image=ghcr.io/avillen/bolognesa-lan@sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
old=ghcr.io/avillen/bolognesa-lan@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
for phase in success backup migration http missing-db config-change config-adopted stopped-backup hot hot-backup hot-http check-fail; do
  dir="$test_dir/$phase"
  mkdir -p "$dir/backups"
  python3 - "$dir/backups" "$old" <<'PYSEED'
import os,pathlib,sys
for number in range(5):
    p=pathlib.Path(sys.argv[1],f'pre-migration-20000101-12000{number}-1.dump')
    p.write_text('synthetic old dump')
    pathlib.Path(str(p)+'.image-ref').write_text(sys.argv[2]+'\n')
    os.utime(p,(number+1,number+1))
PYSEED
  printf 'BOLOGNESA_IMAGE=%s\n' "$old" > "$dir/.env"
  touch "$dir/compose.yaml"
  printf "db stable-hash\n" > "$dir/.database-config"
  if [ "$phase" = config-change ] || [ "$phase" = config-adopted ]; then printf "db previous-hash\n" > "$dir/.database-config"; fi
  if [ "$phase" = config-adopted ]; then export ALLOW_DATABASE_CONFIG_CHANGE=yes EXPECTED_DATABASE_SOURCE=/existing/database; else unset ALLOW_DATABASE_CONFIG_CHANGE EXPECTED_DATABASE_SOURCE; fi
  export MOCK_TRACE="$dir/trace" MOCK_FAIL="$phase" MOCK_OLD_IMAGE="$old"
  touch "$MOCK_TRACE"
  if DEPLOY_DIR="$dir" DOCKER_BIN="$test_dir/bin/docker" DEPLOY_HEALTH_URL=http://localhost:4000 sh "$repo_dir/deploy/compose/scripts/operate.sh" update "$image" > "$dir/result" 2>&1; then
    [[ $phase =~ ^(success|config-adopted|hot|check-fail)$ ]] || { echo "Expected failure: $phase"; exit 1; }
  else
    [[ ! $phase =~ ^(success|config-adopted|hot|check-fail)$ ]] || { cat "$dir/result"; exit 1; }
  fi
  python3 - "$MOCK_TRACE" "$phase" "$image" "$old" "$dir" <<'PY'
import pathlib,sys
trace,phase,image,old,directory=sys.argv[1:]
steps=pathlib.Path(trace).read_text().splitlines()
assert not pathlib.Path(directory,'backups/.bolognesa-backup.lock').exists()
expected_count=3 if phase in ('success','config-adopted','hot','check-fail') else (6 if phase in ('migration','http','hot-http') else 5)
assert len(list(pathlib.Path(directory,'backups').glob('*.dump')))==expected_count
if phase in ('missing-db', 'config-change'):
    assert 'stop' not in steps and 'migrate' not in steps, steps
    assert pathlib.Path(directory,'.env').read_text() == 'BOLOGNESA_IMAGE='+old+'\n'
    sys.exit(0)
if phase.startswith('hot'):
    # No pending migrations: the old app keeps serving until the final recreate.
    assert 'stop' not in steps and 'migrate' not in steps, steps
    if phase == 'hot':
        assert steps.index('pending') < steps.index('backup') < steps.index('activate:'+image) < steps.index('http'), steps
        assert pathlib.Path(directory,'.env').read_text() == 'BOLOGNESA_IMAGE='+image+'\n'
        assert all(pathlib.Path(str(p)+'.image-ref').read_text() == old+'\n' for p in pathlib.Path(directory,'backups').glob('*.dump') if p.stat().st_size>0)
    elif phase == 'hot-backup':
        # The old app was never touched, so nothing is restored.
        assert steps == ['pending', 'backup'], steps
    else:
        assert steps[-1] == 'activate:'+old, steps
        assert pathlib.Path(directory,'.env').read_text() == 'BOLOGNESA_IMAGE='+old+'\n'
    sys.exit(0)
assert steps.index('stop') < steps.index('backup'), steps
# A stopped app has no downtime to save, so it skips the check.
assert ('pending' in steps) == (phase != 'stopped-backup') and steps[0] == ('stop' if phase == 'stopped-backup' else 'pending'), steps
if phase == 'config-adopted':
    # The storage check reads the data mount at the PostgreSQL 18+ image's volume path.
    assert pathlib.Path(directory,'.database-config').read_text() == 'db stable-hash\n'
if phase in ('success', 'config-adopted', 'check-fail'):
    assert steps.index('backup') < steps.index('migrate') < steps.index('activate:'+image) < steps.index('http'), steps
    assert pathlib.Path(directory,'.env').read_text() == 'BOLOGNESA_IMAGE='+image+'\n'
    backups=list(pathlib.Path(directory,'backups').glob('*.dump'))
    assert len(backups)==3 and all(p.stat().st_size>0 for p in backups)
    assert all(pathlib.Path(str(p)+'.image-ref').read_text() == old+'\n' for p in backups)
elif phase == 'stopped-backup':
    assert 'migrate' not in steps and 'activate:'+old not in steps, steps
    assert steps[-1] == 'stop', steps
elif phase == 'backup':
    assert 'migrate' not in steps and steps[-1] == 'activate:'+old, steps
else:
    assert 'activate:'+old not in steps and steps[-1] == 'stop', steps
    assert pathlib.Path(directory,'.env').read_text() == 'BOLOGNESA_IMAGE='+old+'\n'
    assert any(p.stat().st_size>0 for p in pathlib.Path(directory,'backups').glob('*.dump'))
PY
done
echo 'Compose update failure and recovery tests passed'
