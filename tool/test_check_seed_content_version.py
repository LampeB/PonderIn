"""Tests of tool/check_seed_content_version.py (LIFE-14 publishing rule)."""

import json
import unittest

import check_seed_content_version as check

REGISTRY = check.REGISTRY
FR = check.LAYERS + 'fr.json'
KO = check.LAYERS + 'ko.json'


def tree(version=1, concepts=('bonjour',), fr='bonjour', ko=True,
         indent=None):
    files = {
        REGISTRY: json.dumps(
            {'version': version, 'concepts': list(concepts)}, indent=indent),
        FR: json.dumps({'entries': {'bonjour': fr}}, indent=indent),
    }
    if ko:
        files[KO] = json.dumps({'entries': {'bonjour': '안녕하세요'}})
    return files


class VerdictTest(unittest.TestCase):
    def test_unchanged_content_same_version_passes(self):
        self.assertIsNone(check.verdict(tree(), tree()))

    def test_whitespace_and_line_endings_do_not_count(self):
        head = {k: v.replace('\n', '\r\n') for k, v in tree(indent=2).items()}
        self.assertIsNone(check.verdict(tree(), head))

    def test_changed_layer_with_bump_passes(self):
        self.assertIsNone(check.verdict(tree(), tree(version=2, fr='salut')))

    def test_changed_layer_without_bump_fails(self):
        error = check.verdict(tree(), tree(fr='salut'))
        self.assertIn('to 2', error)

    def test_changed_registry_without_bump_fails(self):
        self.assertIsNotNone(
            check.verdict(tree(), tree(concepts=('bonjour', 'merci'))))

    def test_added_or_removed_layer_needs_a_bump(self):
        self.assertIsNotNone(check.verdict(tree(ko=False), tree()))
        self.assertIsNotNone(check.verdict(tree(), tree(ko=False)))
        self.assertIsNone(check.verdict(tree(ko=False), tree(version=2)))

    def test_bump_by_more_than_one_fails(self):
        self.assertIsNotNone(check.verdict(tree(), tree(version=3, fr='x')))

    def test_lower_version_fails(self):
        self.assertIsNotNone(check.verdict(tree(version=2), tree(fr='x')))
        self.assertIsNotNone(check.verdict(tree(version=2), tree()))

    def test_bump_without_change_fails(self):
        self.assertIn('keep "version" at 1',
                      check.verdict(tree(), tree(version=2)))

    def test_non_integer_version_is_refused(self):
        with self.assertRaises(ValueError):
            check.verdict(tree(), tree(version=2.0, fr='x'))


class RepositoryTest(unittest.TestCase):
    def test_current_tree_follows_the_rule_against_itself(self):
        files = check.files_in_tree()
        self.assertIn(REGISTRY, files)
        self.assertTrue(any(p.startswith(check.LAYERS) for p in files))
        self.assertIsNone(check.verdict(files, files))


if __name__ == '__main__':
    unittest.main()
