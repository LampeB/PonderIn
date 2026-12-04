#!/usr/bin/env python3
"""Start or stop the local Supabase stack that layer B4 tests run against.

The repository keeps no `supabase/config.toml` (deployments stage their own,
see tool/deploy-edge-functions.py). This tool stages a disposable work folder
with a generated configuration, every migration of `supabase/migrations/` and
the frozen bundle of each deployable Edge function (manifest checks, bundles,
per-function settings and Deno version from tool/deploy-edge-functions.py), then runs the Supabase CLI
there:

    python3 tool/local-supabase.py install <folder>  # pinned CLI, prints its path
    python3 tool/local-supabase.py start <workdir>
    python3 tool/local-supabase.py stop <workdir>

<workdir> is a disposable folder outside the repository; the tool refuses
the repository, a folder inside it or one of its parents, and replaces only a
`supabase/` folder that it staged itself.

`start` writes `<workdir>/status.json` (API URL, keys, JWT secret, database
URL) for supabase/tests/local_stack.py. The CLI applies the migrations in name
order; a file without a numeric prefix (today `add_subscription_type.sql`,
applied last everywhere) is staged after the numbered ones, as CI does.

The CLI is taken from $SUPABASE_CLI, else `supabase` on the PATH. Studio and
the services that no test uses are not started (Mailpit stays: the password
reset journey reads its mailbox).
"""
import hashlib
import importlib.util
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tarfile
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
_SPEC = importlib.util.spec_from_file_location('deploy_edge_functions', ROOT / 'tool' / 'deploy-edge-functions.py')
deploy = importlib.util.module_from_spec(_SPEC)
_SPEC.loader.exec_module(deploy)
# The release archive is pinned by the SHA-256 that Supabase publishes in the
# checksums.txt of the release.
CLI_VERSION = '3.2.0'
CLI_SHA256 = 'fb88b175a817563505be02c60872060bcb8d5c869a1aa5656eaeb085d4a2f1e4'
CLI_URL = f'https://github.com/supabase/cli/releases/download/v{CLI_VERSION}/supabase_linux_amd64.tar.gz'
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
'''


def cli(*args: str, **kwargs) -> subprocess.CompletedProcess:
    return subprocess.run([os.environ.get('SUPABASE_CLI', 'supabase'), *args],
                          check=True, **kwargs)


def install(folder: Path) -> Path:
    """Download the pinned Linux CLI into <folder> and return its path."""
    with urllib.request.urlopen(CLI_URL, timeout=120) as response:
        archive = response.read()
    if hashlib.sha256(archive).hexdigest() != CLI_SHA256:
        raise ValueError(f'the Supabase CLI {CLI_VERSION} archive does not match its pinned SHA-256')
    folder.mkdir(parents=True, exist_ok=True)
    with tarfile.open(fileobj=io.BytesIO(archive)) as bundle:
        member = bundle.getmember('supabase')
        binary = folder / 'supabase'
        binary.write_bytes(bundle.extractfile(member).read())
    binary.chmod(0o755)
    return binary


def stage(workdir: Path) -> None:
    project = workdir / 'supabase'
    config = project / 'config.toml'
    if project.exists():
        # Only a folder this tool staged is replaced.
        if not config.is_file() or not config.read_text(encoding='utf-8').startswith(CONFIG):
            raise ValueError(f'{project} was not staged by this tool')
        shutil.rmtree(project)
    functions = ROOT / 'supabase' / 'functions'
    manifest, entries = deploy.load_manifest(functions)
    (project / 'migrations').mkdir(parents=True)
    # The per-function settings come from the deployment, as in production.
    config.write_text(CONFIG + deploy.function_config(manifest), encoding='utf-8')
    migrations = sorted((ROOT / 'supabase' / 'migrations').glob('*.sql'))
    numbered = [m for m in migrations if re.match(r'\d+_', m.name)]
    last = int(numbered[-1].name.split('_', 1)[0]) if numbered else 0
    for migration in numbered:
        shutil.copyfile(migration, project / 'migrations' / migration.name)
    for offset, migration in enumerate(m for m in migrations if m not in numbered):
        name = f'{last + 1 + offset:03d}_{migration.name}'
        shutil.copyfile(migration, project / 'migrations' / name)
    # The same frozen bundles as a deployment: no npm resolution of our code.
    # The Edge runtime still fetches the Node type definitions from npm when a
    # bundle imports node: modules.
    deploy.bundle_functions(functions, entries, project)
    # seed-audio-publish checks that its provider key exists before it
    # authenticates the caller. A placeholder lets B4 reach that check; no test
    # request goes past authentication to the provider.
    (project / 'functions' / '.env').write_text('ELEVENLABS_API_KEY=local-placeholder\n', encoding='utf-8')


def main(argv: list[str]) -> int:
    if len(argv) != 3 or argv[1] not in ('install', 'start', 'stop'):
        print(__doc__)
        return 2
    if argv[1] == 'install':
        try:
            print(install(Path(argv[2]).resolve()))
        except (ValueError, OSError) as error:  # URLError is an OSError
            print(f'Supabase CLI install failed: {error}', file=sys.stderr)
            return 1
        return 0
    workdir = Path(argv[2]).resolve()
    if workdir == ROOT or ROOT in workdir.parents or workdir in ROOT.parents:
        print(f'Choose a disposable folder outside the repository, not {workdir}')
        return 2
    workdir.mkdir(parents=True, exist_ok=True)
    if argv[1] == 'stop':
        cli('stop', '--no-backup', '--workdir', str(workdir))
        return 0
    if (error := deploy.deno_version_error()) is not None:
        print(error)
        return 2
    try:
        stage(workdir)
    except ValueError as error:
        print(error)
        return 2
    cli('start', '--exclude', EXCLUDED, '--workdir', str(workdir))
    status = cli('status', '--output', 'json', '--workdir', str(workdir),
                 capture_output=True, text=True).stdout
    (workdir / 'status.json').write_text(
        json.dumps(json.loads(status[status.index('{'):]), indent=2), encoding='utf-8')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
