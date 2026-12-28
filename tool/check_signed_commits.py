"""Every commit of a pull request must carry a signature GitHub verifies.

`main` refuses unsigned commits, but GitHub only says so at the merge, once
the reviews are done. The `PR / Signed commits` check says it as soon as the
PR opens; the session also runs this script itself before the first review
pass (docs/pr-validation.md, "Signed commits").

Usage: python3 tool/check_signed_commits.py <PR number> [--head <full SHA>]

With --head (CI), the answer is only for that commit: the script fails if the
PR has moved to another head.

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
            'the others are not checked, split the PR.'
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
    parser.add_argument('--head', help='full SHA the PR head must still be on')
    args = parser.parse_args(argv)

    pull = f'repos/{{owner}}/{{repo}}/pulls/{args.pr}'
    answer = gh_json(pull)
    expected, head = answer['commits'], answer['head']['sha']
    if args.head and args.head != head:
        print(
            f'The PR is now on {head}, not on {args.head}: this answer would be '
            'for another commit. Read the run of the new head.',
            file=sys.stderr,
        )
        return 1
    pages = gh_json('--paginate', '--slurp', f'{pull}/commits?per_page=100')
    commits = [item for page in pages for item in page]
    found = problems(commits, expected)
    # A push between the two calls: the list is no longer the one of this head.
    if head not in [item['sha'] for item in commits]:
        found.append(f'GitHub does not list the head {head}: run the check again.')
    if found:
        print('Not every commit of this PR is confirmed as signed:', file=sys.stderr)
        for line in found:
            print(f'- {line}', file=sys.stderr)
        reasons = {item['commit']['verification']['reason'] for item in commits}
        if 'unsigned' in reasons:
            print(
                'unsigned: replace these commits before the first review pass, '
                'since a new commit restarts the reviews (docs/pr-validation.md, '
                '"Signed commits").',
                file=sys.stderr,
            )
        if reasons - {'unsigned', 'valid'}:
            print(
                'Another reason than unsigned: do not replace the commits yet. Run '
                'the check again, or fix the signing key on GitHub '
                '(docs/pr-validation.md, "Signed commits").',
                file=sys.stderr,
            )
        return 1
    print(f'{expected} commit(s), all with a verified signature.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
