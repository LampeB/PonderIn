"""Every commit of a pull request must carry a signature GitHub verifies.

`main` refuses unsigned commits, but GitHub only says so at the merge, once
the reviews are done. The `PR / Signed commits` check says it as soon as the
PR opens; the session also runs this script itself before the first review
pass (docs/pr-validation.md, "Signed commits").

Usage: python3 tool/check_signed_commits.py <PR number>

Reads GitHub through `gh`: the repository is the one of the current folder,
or GH_REPO.
"""

import argparse
import json
import subprocess
import sys


def gh_json(*args):
    result = subprocess.run(
        ['gh', 'api', *args], check=True, stdout=subprocess.PIPE, encoding='utf-8'
    )
    return json.loads(result.stdout)


def problems(commits, expected):
    """Error messages for the commits GitHub lists, [] when all are signed."""
    found = []
    # GitHub lists 250 commits of a PR at most.
    if len(commits) != expected:
        found.append(
            f'GitHub lists {len(commits)} of the {expected} commits of the PR: '
            'the others are not checked.'
        )
    for item in commits:
        verification = item['commit']['verification']
        if not verification['verified']:
            # ascii(): a Korean title must not break a Windows console.
            title = ascii(item['commit']['message'].split('\n', 1)[0])
            found.append(f'{item["sha"]} {title}: {verification["reason"]}')
    return found


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split('\n', 1)[0])
    parser.add_argument('pr', type=int, help='pull request number')
    number = parser.parse_args(argv).pr

    pull = f'repos/{{owner}}/{{repo}}/pulls/{number}'
    expected = gh_json(pull)['commits']
    pages = gh_json('--paginate', '--slurp', f'{pull}/commits?per_page=100')
    found = problems([item for page in pages for item in page], expected)
    if found:
        print('main refuses this PR, commits without a verified signature:', file=sys.stderr)
        for line in found:
            print(f'- {line}', file=sys.stderr)
        print(
            'Sign them before the first review pass: a new commit restarts the '
            'reviews (docs/pr-validation.md, "Signed commits").',
            file=sys.stderr,
        )
        return 1
    print(f'{expected} commit(s), all with a verified signature.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
