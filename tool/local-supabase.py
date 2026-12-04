#!/usr/bin/env python3
"""Start or stop the local Supabase stack that layer B4 tests run against.

The repository keeps no `supabase/config.toml` (deployments stage their own,
see tool/deploy-edge-functions.py). This tool stages a disposable work folder
with a generated configuration, every migration of `supabase/migrations/` and
the frozen bundle of each deployable Edge function, then runs the Supabase CLI
there:

    python3 tool/local-supabase.py start <workdir>
    python3 tool/local-supabase.py stop <workdir>

`start` writes `<workdir>/status.json` (API URL, keys, JWT secret, database
URL) for supabase/tests/local_stack.py. The CLI applies the migrations in name
order; a file without a numeric prefix (today `add_subscription_type.sql`,
applied last everywhere) is staged after the numbered ones, as CI does.

The CLI is taken from $SUPABASE_CLI, else `supabase` on the PATH. Studio and
the services that no test uses are not started (Mailpit stays: the password
reset journey reads its mailbox).
"""
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EXCLUDED = 'studio,imgproxy,vector,logflare,realtime,supavisor,postgres-meta'
CONFIG = '''project_id = "ponderin-local"

[db]
major_version = 17

[auth]
site_url = "http://127.0.0.1:3000"
enable_signup = true

[auth.email]
enable_signup = true
enable_confirmations = false

[functions.seed-audio-publish]
# This endpoint authenticates server keys with Supabase Auth itself, as in
# tool/deploy-edge-functions.py.
verify_jwt = false
'''


def cli(*args: str, **kwargs) -> subprocess.CompletedProcess:
    return subprocess.run([os.environ.get('SUPABASE_CLI', 'supabase'), *args],
                          check=True, **kwargs)


def stage(workdir: Path) -> None:
    project = workdir / 'supabase'
    if project.exists():
        shutil.rmtree(project)
    (project / 'migrations').mkdir(parents=True)
    (project / 'config.toml').write_text(CONFIG, encoding='utf-8')
    migrations = sorted((ROOT / 'supabase' / 'migrations').glob('*.sql'))
    numbered = [m for m in migrations if re.match(r'\d+_', m.name)]
    last = int(numbered[-1].name.split('_', 1)[0]) if numbered else 0
    for migration in numbered:
        shutil.copyfile(migration, project / 'migrations' / migration.name)
    for offset, migration in enumerate(m for m in migrations if m not in numbered):
        name = f'{last + 1 + offset:03d}_{migration.name}'
        shutil.copyfile(migration, project / 'migrations' / name)
    # The same frozen bundles as a deployment (tool/deploy-edge-functions.py):
    # the Edge runtime then needs no npm or network access.
    functions = ROOT / 'supabase' / 'functions'
    (project / 'functions').mkdir()
    # seed-audio-publish checks that its provider key exists before it
    # authenticates the caller. A placeholder lets B4 reach that check; no test
    # request goes past authentication to the provider.
    (project / 'functions' / '.env').write_text('ELEVENLABS_API_KEY=local-placeholder\n', encoding='utf-8')
    manifest = json.loads((functions / 'deployable-functions.json').read_text(encoding='utf-8'))
    for name in manifest:
        bundle = project / 'functions' / name / 'index.ts'
        bundle.parent.mkdir(parents=True)
        subprocess.run(['deno', 'bundle', '--config', str(functions / 'deno.json'), '--frozen',
                        '--output', str(bundle), str(functions / name / 'index.ts')],
                       cwd=functions, check=True)


def main(argv: list[str]) -> int:
    if len(argv) != 3 or argv[1] not in ('start', 'stop'):
        print(__doc__)
        return 2
    workdir = Path(argv[2]).resolve()
    workdir.mkdir(parents=True, exist_ok=True)
    if argv[1] == 'stop':
        cli('stop', '--no-backup', '--workdir', str(workdir))
        return 0
    stage(workdir)
    cli('start', '--exclude', EXCLUDED, '--workdir', str(workdir))
    status = cli('status', '--output', 'json', '--workdir', str(workdir),
                 capture_output=True, text=True).stdout
    (workdir / 'status.json').write_text(
        json.dumps(json.loads(status[status.index('{'):]), indent=2), encoding='utf-8')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
