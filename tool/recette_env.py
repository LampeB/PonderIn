#!/usr/bin/env python3
"""Write .env.recette.json for the recette build from a local stack status.

    python3 tool/recette_env.py <workdir>/status.json [--out .env.recette.json]

The recette build talks to the local Supabase stack started by
tool/local-supabase.py, through `adb reverse tcp:54321 tcp:54321`. The API URL
must stay on the loopback interface: the debug/profile network security config
only allows cleartext to 127.0.0.1 and localhost. Keys of a local stack are not
secrets, but the file stays out of Git like every .env file.
See docs/runbooks/recette-locale.md.
"""
import argparse
import json
from pathlib import Path
from urllib.parse import urlsplit

LOOPBACK = {'127.0.0.1', 'localhost'}


def recette_env(status: dict) -> dict:
    url = status['API_URL'].rstrip('/')
    if urlsplit(url).hostname not in LOOPBACK:
        raise ValueError(f'the recette stack must listen on the loopback interface, not {url}')
    return {'SUPABASE_URL': url, 'SUPABASE_ANON_KEY': status['ANON_KEY']}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('status')
    parser.add_argument('--out', default='.env.recette.json')
    args = parser.parse_args()
    env = recette_env(json.loads(Path(args.status).read_text(encoding='utf-8')))
    Path(args.out).write_text(json.dumps(env, indent=2) + '\n', encoding='utf-8')
    print(f'Wrote {args.out} for {env["SUPABASE_URL"]}')


if __name__ == '__main__':
    main()
