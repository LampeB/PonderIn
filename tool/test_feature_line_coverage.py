"""Tests of tool/feature_line_coverage.py, on small lcov reports and maps,
and on the repository's own map."""
import importlib.util
import tempfile
import tomllib
import unittest
from pathlib import Path

TOOL = Path(__file__).resolve().parent / 'feature_line_coverage.py'
spec = importlib.util.spec_from_file_location('feature_line_coverage', TOOL)
tool = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tool)

LCOV = '\n'.join([
    'SF:/runner/work/app/lib/core/a.dart', 'DA:1,1', 'DA:2,0', 'end_of_record',
    'SF:lib/presentation/s.dart', 'DA:1,3', 'DA:2,1', 'DA:3,0', 'DA:4,1', 'end_of_record',
    'SF:lib\\data\\d.dart', 'DA:1,0', 'end_of_record',
    'SF:lib/data/x.g.dart', 'DA:1,0', 'end_of_record',
])
LIB = ['lib/core/a.dart', 'lib/core/b.dart', 'lib/presentation/s.dart', 'lib/data/d.dart',
       'lib/data/x.g.dart', 'lib/data/datasources/local/tables/t.dart', 'lib/main.dart',
       'lib/services/other.dart']


class FeatureLineCoverageTest(unittest.TestCase):
    def test_groups(self):
        self.assertEqual(tool.group_of('lib/core/a.dart'), 'logic')
        self.assertEqual(tool.group_of('lib/domain/e.dart'), 'logic')
        self.assertEqual(tool.group_of('lib/services/s.dart'), 'services')
        self.assertEqual(tool.group_of('lib/presentation/w.dart'), 'screens')
        self.assertEqual(tool.group_of('lib/main.dart'), 'screens')
        self.assertEqual(tool.group_of('lib/data/d.dart'), 'data')
        self.assertIsNone(tool.group_of('lib/data/x.g.dart'))
        self.assertIsNone(tool.group_of('lib/core/y.freezed.dart'))
        self.assertIsNone(tool.group_of('lib/data/datasources/local/tables/t.dart'))

    def test_double_star_crosses_folders_and_star_does_not(self):
        self.assertTrue(tool.pattern_regex('lib/core/**').match('lib/core/x/y.dart'))
        self.assertFalse(tool.pattern_regex('lib/core/*').match('lib/core/x/y.dart'))
        self.assertTrue(tool.pattern_regex('lib/core/*').match('lib/core/y.dart'))
        self.assertFalse(tool.pattern_regex('lib/core/a.dart').match('lib/core/a.dart.bak'))

    def test_lcov_paths_are_cut_to_lib_and_counted(self):
        lcov = tool.read_lcov(LCOV)
        self.assertEqual(lcov['lib/core/a.dart'], (2, 1))
        self.assertEqual(lcov['lib/presentation/s.dart'], (4, 3))
        self.assertEqual(lcov['lib/data/d.dart'], (1, 0))

    def test_measure_by_group_with_never_loaded_files(self):
        rows, problems, outside = tool.measure(
            {'1': ['lib/core/*', 'lib/presentation/s.dart', 'lib/data/**'], '2': ['lib/gone.dart']},
            LIB, tool.read_lcov(LCOV))
        self.assertEqual(rows['1'], {'logic': [2, 1, 1], 'services': [0, 0, 0], 'screens': [4, 3, 0], 'data': [1, 0, 0]})
        self.assertEqual(problems, ['feature 2: "lib/gone.dart" names no file under lib/'])
        self.assertEqual(outside, ['lib/main.dart', 'lib/services/other.dart'])

    def test_cell_marks_a_share_under_the_target(self):
        self.assertEqual(tool.cell(219, 208, 0, 95), '94.9 % (208/219) below')
        self.assertEqual(tool.cell(20, 19, 0, 95), '95.0 % (19/20)')
        self.assertEqual(tool.cell(0, 0, 0, 90), '-')
        self.assertEqual(tool.cell(0, 0, 2, 90), 'incomplete: 2 files never loaded')

    def test_a_never_loaded_file_makes_the_share_incomplete(self):
        # One covered file and one that no test loads: never "100 %".
        self.assertEqual(tool.cell(10, 10, 1, 95), 'incomplete: 1 file never loaded; loaded files 100.0 % (10/10)')

    def test_numbers_never_fail_the_run(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / 'lib' / 'core').mkdir(parents=True)
            (root / 'lib' / 'core' / 'a.dart').write_text('')
            (root / 'map.toml').write_text('[features]\n1 = ["lib/core/a.dart"]\n')
            (root / 'cat.md').write_text('## 1. Alpha\n')
            (root / 'lcov.info').write_text('SF:lib/core/a.dart\nDA:1,0\nend_of_record\n')
            args = ['--lcov', str(root / 'lcov.info'), '--map', str(root / 'map.toml'),
                    '--catalogue', str(root / 'cat.md'), '--root', str(root)]
            self.assertEqual(tool.main(args), 0)
            (root / 'cat.md').write_text('## 1. Alpha\n## 2. Beta\n')
            self.assertEqual(tool.main(args), 1)
            self.assertEqual(tool.main(['--lcov', str(root / 'missing.info')]), 1)

    def test_the_repository_map_names_real_files_for_every_feature(self):
        features = tomllib.loads(tool.MAP.read_text(encoding='utf-8'))['features']
        titles = tool.read_titles(tool.CATALOGUE.read_text(encoding='utf-8'))
        self.assertEqual(set(features), set(titles))
        lib = sorted(p.relative_to(tool.ROOT).as_posix() for p in (tool.ROOT / 'lib').rglob('*.dart'))
        _, problems, _ = tool.measure(features, lib, {})
        self.assertEqual(problems, [])


if __name__ == '__main__':
    unittest.main()
