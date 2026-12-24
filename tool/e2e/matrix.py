"""Select the V1 Patrol suites, which need no account; user input is never evaluated as code."""
import json
import os

SUITES = [
    'navigation', 'user_flows', 'daily_path', 'lesson_prerequisites',
    'language_pairs', 'quiz', 'quiz_ecrire', 'script_course',
]

# Imports some of these suites for a local run; also accepted as one manual target.
UMBRELLA = 'patrol_test/quiz_all_test.dart'


def targets(target):
    suites = [f'patrol_test/{suite}_test.dart' for suite in SUITES]
    if target == 'all':
        return suites
    if target not in [*suites, UMBRELLA]:
        raise ValueError('Unknown Patrol target')
    return [target]


if __name__ == '__main__':
    matrix = json.dumps({'target': targets(os.environ.get('E2E_TARGET') or 'all')})
    with open(os.environ['GITHUB_OUTPUT'], 'a') as output:
        output.write(f'matrix={matrix}\n')
