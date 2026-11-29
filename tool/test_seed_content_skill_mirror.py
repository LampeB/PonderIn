"""Keep the Claude Code copy of the seed-content skill identical to its source.

`.agents/skills/seed-content/SKILL.md` is the single editable source (Codex and
Claude Code both read it). `.claude/skills/seed-content/SKILL.md` is a mirror
kept as a real file, not a symlink: checkouts on Windows do not follow Git
symlinks unless they are enabled (`core.symlinks=false` is the default there).
"""

from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / '.agents' / 'skills' / 'seed-content' / 'SKILL.md'
MIRROR = ROOT / '.claude' / 'skills' / 'seed-content' / 'SKILL.md'


def normalized(path):
    """Read a file with line endings normalised, so autocrlf cannot matter."""
    return path.read_bytes().replace(b'\r\n', b'\n')


class SeedContentSkillMirrorTest(unittest.TestCase):
    def test_both_copies_exist(self):
        for path in (SOURCE, MIRROR):
            with self.subTest(path=path.relative_to(ROOT).as_posix()):
                self.assertTrue(path.is_file(), f'{path} is missing')

    def test_mirror_is_identical_to_source(self):
        self.assertEqual(
            normalized(SOURCE),
            normalized(MIRROR),
            'The seed-content skill copies diverged. Edit '
            '.agents/skills/seed-content/SKILL.md only, then copy it over '
            '.claude/skills/seed-content/SKILL.md.',
        )


if __name__ == '__main__':
    unittest.main()
