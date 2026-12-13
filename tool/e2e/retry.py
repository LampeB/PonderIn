"""Decide whether a failed Patrol attempt is retried once (tool/e2e/run.sh).

A suite is retried once only when its first attempt failed without any Dart
scenario failing: the Gradle build failed (Maven Central answering 429), the
last scenario never started (Patrol counts one test fewer and says
`Failed: 0`), or the attempt hung until its timeout. A scenario that fails on
an assertion is never retried, even when the attempt then hangs: that
failure is the result. Any other failure without a failed scenario (a Dart
compile error, say) is retried too: it costs one attempt and hides nothing.

  python3 tool/e2e/retry.py <attempt log> <exit status>

prints the reason and exits 0 when the attempt is retried, prints why not and
exits 1 otherwise. Standard library only.
"""
import re
import sys
from pathlib import Path

ANSI = re.compile(r'\x1b\[[0-9;]*[A-Za-z]')
DART_FAILED = re.compile(r'Failed:\s*([0-9]+)')
# Patrol prints `❌ <scenario> (/<suite>_test.dart) (<time>)` as soon as a
# scenario fails, before its final summary: an attempt that then hangs or
# crashes has this line and no summary. Anchored on that format, so that a
# `❌` printed by the app itself never counts.
SCENARIO_FAILED = re.compile(r'^\s*❌ .+ \(/[\w/.-]+_test\.dart\)', re.M)
TIMED_OUT = (124, 137)  # `timeout`, then its --kill-after SIGKILL


def reason(log: str, status: int) -> str | None:
    """Why the attempt is retried, or None when it must not be."""
    if status == 0:
        return None
    text = ANSI.sub('', log)
    failed = [int(n) for n in DART_FAILED.findall(text)]
    if any(failed) or SCENARIO_FAILED.search(text):
        return None
    if status in TIMED_OUT:
        return 'attempt stopped by its timeout'
    if 'Status code 429' in text or 'status code 429' in text:
        return 'Gradle build failed (Maven Central answered 429)'
    if 'Gradle build failed' in text:
        return 'Gradle build failed'
    if failed:
        return 'Patrol reported no failed scenario but the run failed'
    return 'the run failed before any scenario result'


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print(__doc__.strip().splitlines()[0], file=sys.stderr)
        return 2
    log = Path(argv[0]).read_text(encoding='utf-8', errors='replace') if Path(argv[0]).is_file() else ''
    why = reason(log, int(argv[1]))
    if why is None:
        print('no retry: a scenario failed or the attempt passed')
        return 1
    print(why)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
