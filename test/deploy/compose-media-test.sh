#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
python3 - <<'PY'
import json, os, subprocess, tempfile
from pathlib import Path

root = Path('deploy/compose')
env = dict(os.environ, SECRET_KEY_BASE='synthetic', POSTGRES_PASSWORD='synthetic',
           MEDIA_AUTOMATION_DATA_PATH='/srv/shared media', MEDIA_AUTOMATION_CONFIG_PATH='/srv/arr config',
           MEDIA_AUTOMATION_PUID='1234', MEDIA_AUTOMATION_PGID='2345',
           SONARR_IMAGE='lscr.io/linuxserver/sonarr:test', RADARR_IMAGE='lscr.io/linuxserver/radarr:test',
           PROWLARR_IMAGE='lscr.io/linuxserver/prowlarr:test', LIDARR_IMAGE='lscr.io/linuxserver/lidarr:test',
           SLSKD_IMAGE='slskd/slskd:test', SLSKD_USERNAME='web', SLSKD_PASSWORD='web-secret',
           SLSKD_SLSK_USERNAME='soul', SLSKD_SLSK_PASSWORD='soul-secret')
required = ('MEDIA_AUTOMATION_DATA_PATH', 'MEDIA_AUTOMATION_CONFIG_PATH',
            'MEDIA_AUTOMATION_PUID', 'MEDIA_AUTOMATION_PGID', 'SONARR_IMAGE', 'RADARR_IMAGE', 'PROWLARR_IMAGE',
            'LIDARR_IMAGE', 'SLSKD_IMAGE', 'SLSKD_USERNAME', 'SLSKD_PASSWORD',
            'SLSKD_SLSK_USERNAME', 'SLSKD_SLSK_PASSWORD')
def config(files, variables):
    command = ['docker', 'compose', '--env-file', str(root/'.env.example')]
    for name in files:
        command += ['-f', str(root/name)]
    return subprocess.run(command+['config', '--format', 'json'], env=variables, capture_output=True, text=True)

for host in (False, True):
    base_files = ['compose.yaml'] + (['network.host.yaml'] if host else [])
    base = config(base_files, env)
    assert base.returncode == 0, base.stderr
    base = json.loads(base.stdout)
    files = base_files + ['media-automation.yaml']
    result = config(files, env)
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert set(data['services']) == {'app', 'db', 'sonarr', 'radarr', 'prowlarr', 'lidarr', 'slskd'}
    for name in ('app', 'db'):
        assert data['services'][name] == base['services'][name], name
    for name, port in (('sonarr', 8989), ('radarr', 7878), ('prowlarr', 9696), ('lidarr', 8686)):
        service = data['services'][name]
        assert service.get('network_mode') != 'host'
        assert service['ports'][0]['host_ip'] == '127.0.0.1'
        assert service['ports'][0]['target'] == port
        assert service['environment']['PUID'] == '1234'
        assert service['environment']['PGID'] == '2345'
        assert service['environment']['UMASK'] == '002'
        mounts = {m['target']: m for m in service['volumes']}
        assert mounts['/config']['source'] == '/srv/arr config/' + name
        assert all(m['bind']['create_host_path'] is False for m in mounts.values())
        if name == 'prowlarr':
            assert set(mounts) == {'/config'}
        else:
            assert mounts['/data']['source'] == '/srv/shared media'
            assert not mounts['/data'].get('read_only', False)
    slskd = data['services']['slskd']
    assert slskd['user'] == '1234:2345'
    assert slskd['environment']['SLSKD_UMASK'] == '002'
    assert slskd['environment']['SLSKD_SLSK_USERNAME'] == 'soul'
    assert slskd['environment']['SLSKD_DOWNLOADS_DIR'] == '/data/downloads/soulseek'
    assert slskd['environment']['SLSKD_SHARED_DIR'] == '/data/music'
    assert slskd.get('network_mode') != 'host'
    web, peer = sorted(slskd['ports'], key=lambda p: p['target'])
    assert (web['host_ip'], web['target'], str(web['published'])) == ('127.0.0.1', 5030, '5030')
    assert 'host_ip' not in peer and (peer['target'], str(peer['published']), peer['protocol']) == (50300, '50300', 'tcp')
    slskd_mounts = {m['target']: m for m in slskd['volumes']}
    assert slskd_mounts['/app']['source'] == '/srv/arr config/slskd'
    assert slskd_mounts['/data']['source'] == '/srv/shared media'
    assert all(m['bind']['create_host_path'] is False for m in slskd_mounts.values())
    for key in required:
        missing = dict(env); missing[key] = ''
        failed = config(files, missing)
        assert failed.returncode != 0 and key in failed.stderr, (key, failed.stderr)
custom = dict(env, MEDIA_AUTOMATION_BIND_IP='192.0.2.20', SONARR_PORT='18989', RADARR_PORT='17878', PROWLARR_PORT='19696',
              LIDARR_PORT='18686', SLSKD_PORT='15030', SLSKD_LISTEN_PORT='51300')
result = config(['compose.yaml', 'media-automation.yaml'], custom)
assert result.returncode == 0, result.stderr
services = json.loads(result.stdout)['services']
for name, port in (('sonarr', '18989'), ('radarr', '17878'), ('prowlarr', '19696'),
                   ('lidarr', '18686'), ('slskd', '15030')):
    web = next(p for p in services[name]['ports'] if p['target'] != 51300)
    assert web['host_ip'] == '192.0.2.20' and str(web['published']) == port
peer = next(p for p in services['slskd']['ports'] if p['target'] == 51300)
assert 'host_ip' not in peer and str(peer['published']) == '51300'
assert services['slskd']['environment']['SLSKD_SLSK_LISTEN_PORT'] == '51300'
print('Optional media configuration passed: bridge, host app, preserved mounts, required settings and private ports')

transmission_env = dict(env, TRANSMISSION_IMAGE='lscr.io/linuxserver/transmission:test',
                        TRANSMISSION_CONFIG_PATH='/srv/transmission config', TRANSMISSION_RPC_USERNAME='rpc',
                        TRANSMISSION_RPC_PASSWORD='rpc-secret', MOVIES_PATH='/srv/movies', SERIES_PATH='/srv/series')
result = config(['compose.yaml', 'media-automation.yaml', 'transmission.yaml'], transmission_env)
assert result.returncode == 0, result.stderr
data = json.loads(result.stdout)
service = data['services']['transmission']
assert {m['target']: m['source'] for m in service['volumes']} == {
    '/config': '/srv/transmission config', '/media': '/srv/shared media',
    '/media/Peliculas': '/srv/movies', '/media/Series': '/srv/series'}
assert all(m['bind']['create_host_path'] is False for m in service['volumes'])
ports = {(p.get('host_ip'), p['target'], str(p['published']), p['protocol']) for p in service['ports']}
assert ports == {('127.0.0.1', 9091, '9091', 'tcp'), (None, 51413, '51413', 'tcp'), (None, 51413, '51413', 'udp')}
assert set(service['networks']) == {'default', 'transmission-clients'}
assert data['networks']['transmission-clients']['name'] == 'bolognesa_transmission'
mounted, = service['configs']
assert mounted['target'] == '/custom-cont-init.d/10-disable-incomplete-dir'
assert mounted['mode'] in (0o555, '0555')
for key in ('TRANSMISSION_IMAGE', 'TRANSMISSION_CONFIG_PATH', 'TRANSMISSION_RPC_USERNAME', 'TRANSMISSION_RPC_PASSWORD',
            'MEDIA_AUTOMATION_DATA_PATH', 'MEDIA_AUTOMATION_PUID', 'MEDIA_AUTOMATION_PGID', 'MOVIES_PATH', 'SERIES_PATH'):
    failed = config(['compose.yaml', 'transmission.yaml'], dict(transmission_env, **{key: ''}))
    assert failed.returncode != 0 and key in failed.stderr, (key, failed.stderr)

# Run the resolved init script; `compose config` prints literal dollars doubled.
script = data['configs'][mounted['source']]['content'].replace('$$', '$')
with tempfile.TemporaryDirectory() as directory:
    settings = Path(directory)/'settings.json'
    init = dict(os.environ, TRANSMISSION_SETTINGS_FILE=str(settings))
    def run_init():
        return subprocess.run(['sh', '-c', script], env=init, capture_output=True, text=True)
    assert run_init().returncode != 0
    settings.write_text('{\n    "incomplete-dir-enabled": true,\n    "other": true\n}\n')
    for _ in range(2):
        result = run_init()
        assert result.returncode == 0, result.stderr
        assert json.loads(settings.read_text()) == {'incomplete-dir-enabled': False, 'other': True}
print('Optional Transmission configuration passed: container paths, loopback RPC, published peer port, shared network and init script')

# Exercise real operation dispatch at the Docker boundary without starting services.
with tempfile.TemporaryDirectory() as directory:
    target = Path(directory)
    (target/'.env').write_text('')
    (target/'compose.yaml').write_text('')
    docker = target/'docker'
    docker.write_text('''#!/bin/sh
set -eu
shift
while [ "$#" -gt 0 ]; do
  case "$1" in -f|--env-file|--project-directory) shift 2 ;; *) break ;; esac
done
printf '%s\\n' "$*" >> "$TRACE"
case "$*" in pull*) [ "${FAIL_PULL:-no}" != yes ] ;; esac
''')
    docker.chmod(0o700)
    trace = target/'trace'
    runtime = dict(os.environ, DEPLOY_DIR=directory, DOCKER_BIN=str(docker),
                   COMPOSE_FILE='compose.yaml', TRACE=str(trace))
    expected = {
        'media-up': ['config --quiet', 'pull sonarr radarr prowlarr lidarr slskd',
                     'up -d --no-deps sonarr radarr prowlarr lidarr slskd', 'ps sonarr radarr prowlarr lidarr slskd'],
        'media-status': ['config --quiet', 'ps sonarr radarr prowlarr lidarr slskd'],
        'media-stop': ['config --quiet', 'stop sonarr radarr prowlarr lidarr slskd'],
        'media-logs': ['config --quiet', 'logs --tail 100 --follow sonarr radarr prowlarr lidarr slskd'],
    }
    for operation, commands in expected.items():
        trace.write_text('')
        result = subprocess.run(['sh', str(root/'scripts/operate.sh'), operation],
                                env=runtime, capture_output=True, text=True)
        assert result.returncode == 0, result.stderr
        assert trace.read_text().splitlines() == commands
    trace.write_text('')
    result = subprocess.run(['sh', str(root/'scripts/operate.sh'), 'media-up'],
                            env=dict(runtime, MEDIA_SERVICES='transmission'), capture_output=True, text=True)
    assert result.returncode == 0, result.stderr
    assert trace.read_text().splitlines() == ['config --quiet', 'pull transmission',
                                              'up -d --no-deps transmission', 'ps transmission']
    trace.write_text('')
    result = subprocess.run(['sh', str(root/'scripts/operate.sh'), 'media-up'],
                            env=dict(runtime, FAIL_PULL='yes'), capture_output=True, text=True)
    assert result.returncode != 0
    assert trace.read_text().splitlines() == ['config --quiet', 'pull sonarr radarr prowlarr lidarr slskd']
print('Media operations passed: scoped lifecycle and failed-pull protection')
PY
