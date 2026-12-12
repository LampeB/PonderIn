"""Tests for tool/check_review_report.py, the review table gate of every PR."""

import io
import itertools
import os
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
import sys
import unittest
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))

import check_review_report as gate  # noqa: E402

HEAD = 'a' * 40
OLD = 'b' * 40


def table(rows, passes=None):
    """A review table; clean Codex rows are added when the rows name none."""
    passes = passes or [('P1', OLD), ('P2', HEAD), ('P3', HEAD)]
    if not any('(Codex)' in label for label, _ in rows):
        rows = list(rows) + codex_rows(['0,0,0'] * len(passes))
    header = '| Reviewer | ' + ' | '.join(f'{p} ({sha})' for p, sha in passes) + ' |'
    separator = '|---' * (len(passes) + 1) + '|'
    lines = [header, separator]
    for label, cells in rows:
        lines.append(f'| {label} | ' + ' | '.join(cells) + ' |')
    return '\n'.join(lines)


LABELS = ['Product/contract', 'Code quality', 'Correctness/tests', 'Security/delivery']


def claude_rows(last=('0,0,1', '0,0,0', '0,0,0', '0,0,0'), first=('1,2,0', '0,0,0', '0,1,3', '0,0,0'),
                before=('0,0,2', '0,0,0', '0,0,0', '0,0,0')):
    """Claude rows over three passes: P1, then the two passes before the merge."""
    return [(f'{label} (Claude)', [a, b, c]) for label, a, b, c in zip(LABELS, first, before, last)]


def codex_rows(cells):
    return [(f'{label} (Codex)', list(cells)) for label in LABELS]


def errors(body, head=HEAD):
    return gate.check(body, head).errors


class ReviewTableTest(unittest.TestCase):
    def test_clean_last_pass_on_head_passes(self):
        body = '<!-- attribution -->\n\n' + table(claude_rows()) + '\n\n## Review\n\nRest of the text.'
        self.assertEqual(errors(body), [])

    def test_missing_table_fails(self):
        self.assertIn('no review table', errors('## Summary\n\nNothing.')[0])

    def test_table_without_pass_column_fails(self):
        body = '| Reviewer |\n|---|\n| Product/contract (Claude) |'
        self.assertEqual(errors(body), ['the review table has no pass column'])

    def test_empty_body_fails(self):
        self.assertIn('no review table', errors('')[0])

    def test_last_pass_on_older_commit_fails(self):
        body = table(claude_rows(), passes=[('P1', OLD), ('P2', HEAD), ('P3', OLD)])
        self.assertTrue(any('run a new pass on the head commit' in e for e in errors(body)))

    def test_full_sha_in_header_is_accepted(self):
        body = table(claude_rows(), passes=[('P1', OLD), ('P2', HEAD), ('P3', HEAD)])
        self.assertEqual(errors(body), [])

    def test_short_sha_in_any_header_fails(self):
        for passes in ([('P1', OLD[:7]), ('P2', HEAD), ('P3', HEAD)],
                       [('P1', OLD), ('P2', HEAD[:7]), ('P3', HEAD)],
                       [('P1', OLD), ('P2', HEAD), ('P3', HEAD[:39])]):
            with self.subTest(passes=passes):
                self.assertTrue(any('full commit id' in e
                                    for e in errors(table(claude_rows(), passes=passes))))

    def test_backquoted_sha_is_accepted(self):
        body = table(claude_rows(), passes=[('P1', f'`{OLD}`'), ('P2', f'`{HEAD}`'), ('P3', f'`{HEAD}`')])
        self.assertEqual(errors(body), [])

    def test_blocking_left_on_last_pass_fails(self):
        body = table(claude_rows(last=('1,0,0', '0,0,0', '0,0,0', '0,0,0')))
        self.assertTrue(any('1 Blocker(s) and 0 Important finding(s)' in e for e in errors(body)))

    def test_important_left_on_last_pass_fails(self):
        body = table(claude_rows(last=('0,0,0', '0,2,0', '0,0,0', '0,0,0')))
        self.assertTrue(any('0 Blocker(s) and 2 Important finding(s)' in e for e in errors(body)))

    def test_comments_alone_on_last_pass_pass(self):
        body = table(claude_rows(last=('0,0,4', '0,0,2', '0,0,0', '0,0,9')))
        self.assertEqual(errors(body), [])

    def test_missing_profile_row_fails(self):
        body = table(claude_rows()[:3])
        self.assertIn('missing row: Security/delivery (Claude)', errors(body))

    def test_codex_rows_need_all_four_profiles(self):
        rows = claude_rows() + [('Product/contract (Codex)', ['0,0,0'] * 3)]
        found = errors(table(rows))
        self.assertIn('missing row: Code quality (Codex)', found)
        self.assertIn('missing row: Correctness/tests (Codex)', found)

    def test_codex_and_claude_rows_pass_when_all_clean(self):
        codex = [(label.replace('Claude', 'Codex'), cells) for label, cells in claude_rows()]
        self.assertEqual(errors(table(claude_rows() + codex)), [])

    def test_claude_only_table_fails(self):
        # The table allowed before 8 December: four Claude rows, no Codex row.
        header = '| Reviewer | P1 (' + OLD + ') | P2 (' + HEAD + ') | P3 (' + HEAD + ') |'
        lines = [header, '|---|---|---|---|'] + [f'| {label} | {" | ".join(cells)} |' for label, cells in claude_rows()]
        found = errors('\n'.join(lines))
        for label in LABELS:
            self.assertIn(f'missing row: {label} (Codex)', found)

    def test_claude_rows_are_always_required(self):
        codex = [(label.replace('Claude', 'Codex'), cells) for label, cells in claude_rows()]
        self.assertIn('missing row: Product/contract (Claude)', errors(table(codex)))

    def test_row_without_engine_fails(self):
        rows = claude_rows()
        rows[0] = ('Product/contract', rows[0][1])
        self.assertTrue(any('must name a profile and its engine' in e for e in errors(table(rows))))

    def test_unknown_row_fails(self):
        rows = claude_rows() + [('Performance (Claude)', ['0,0,0'] * 3)]
        self.assertTrue(any('row "Performance (Claude)"' in e for e in errors(table(rows))))

    def test_duplicate_row_fails(self):
        rows = claude_rows() + [claude_rows()[0]]
        self.assertTrue(any('appears twice' in e for e in errors(table(rows))))

    def test_bad_cell_fails(self):
        body = table(claude_rows(last=('CLEAN', '0,0,0', '0,0,0', '0,0,0')))
        self.assertTrue(any('"CLEAN" must read X,Y,Z' in e for e in errors(body)))

    def test_cell_with_spaces_is_accepted(self):
        body = table(claude_rows(last=('0, 0, 1', '0,0,0', '0,0,0', '0,0,0')))
        self.assertEqual(errors(body), [])

    def test_claude_rows_never_take_a_dash(self):
        first = table(claude_rows(first=('-', '0,0,0', '0,0,0', '0,0,0')))
        self.assertTrue(any('Product/contract (Claude), P1' in e and 'must read X,Y,Z' in e for e in errors(first)))
        last = table(claude_rows(last=('-', '0,0,0', '0,0,0', '0,0,0')))
        self.assertTrue(any('"-" must read X,Y,Z' in e for e in errors(last)))

    def test_codex_may_skip_an_early_pass(self):
        passes = [('P1', OLD), ('P2', OLD), ('P3', HEAD), ('P4', HEAD)]
        claude = [(label, ['0,1,0', '0,0,0', '0,0,0', '0,0,0']) for label, _ in claude_rows()]
        codex = codex_rows(['1,0,0', '—', '0,0,0', '0,0,0'])
        self.assertEqual(errors(table(claude + codex, passes)), [])

    def test_a_pass_runs_all_codex_profiles_or_none(self):
        passes = [('P1', OLD), ('P2', OLD), ('P3', HEAD), ('P4', HEAD)]
        claude = [(label, ['0,0,0'] * 4) for label, _ in claude_rows()]
        codex = codex_rows(['0,0,0', '-', '0,0,0', '0,0,0'])
        codex[0] = (codex[0][0], ['0,0,0'] * 4)
        self.assertTrue(any('all be filled or all be "-"' in e for e in errors(table(claude + codex, passes))))

    def test_a_pass_runs_all_codex_profiles_or_none_on_the_last_pass(self):
        codex = codex_rows(['0,0,0', '0,0,0', '-'])
        codex[0] = (codex[0][0], ['0,0,0'] * 3)
        self.assertTrue(any('all be filled or all be "-"' in e for e in errors(table(claude_rows() + codex))))

    def test_missing_cell_fails(self):
        rows = claude_rows()
        rows[1] = (rows[1][0], ['0,0,0'])
        self.assertTrue(any('has 1 cells for 3 passes' in e for e in errors(table(rows))))

    def test_bad_pass_header_fails(self):
        body = table(claude_rows(), passes=[('Passe 1', OLD), ('P2', HEAD), ('P3', HEAD)])
        self.assertTrue(any('must read "P<n> (<commit>)"' in e for e in errors(body)))

    def test_pass_numbers_must_follow(self):
        body = table(claude_rows(), passes=[('P1', OLD), ('P3', HEAD), ('P4', HEAD)])
        self.assertTrue(any('pass P3 in column 2' in e for e in errors(body)))

    def test_ten_passes_with_the_last_two_clean_pass(self):
        passes = [(f'P{n}', OLD) for n in range(1, 9)] + [('P9', HEAD), ('P10', HEAD)]
        rows = [(label, ['0,0,0'] * 10) for label, _ in claude_rows()]
        self.assertEqual(errors(table(rows, passes)), [])

    def test_eleven_passes_in_one_cycle_fail(self):
        passes = [(f'P{n}', OLD) for n in range(1, 11)] + [('P11', HEAD)]
        rows = [(label, ['0,0,0'] * 11) for label, _ in claude_rows()]
        self.assertTrue(any('more than 10 passes' in e for e in errors(table(rows, passes))))

    def test_second_cycle_is_refused(self):
        # One cycle per PR: restarting at P1 never resets the count.
        passes = [(f'P{n}', OLD) for n in range(1, 11)] + [('P1', HEAD), ('P2', HEAD)]
        rows = [(label, ['0,0,0'] * 12) for label, _ in claude_rows()]
        self.assertTrue(any('a second P1' in e for e in errors(table(rows, passes))))

    def test_table_starts_at_p1(self):
        body = table(claude_rows(), passes=[('P2', OLD), ('P3', HEAD), ('P4', HEAD)])
        self.assertTrue(any('pass P2 in column 1' in e for e in errors(body)))

    def test_bold_cells_and_crlf_are_read(self):
        body = table(claude_rows(last=('**0,0,0**', '0,0,0', '0,0,0', '0,0,0'))).replace('\n', '\r\n')
        self.assertEqual(errors(body), [])

    def test_codex_must_run_on_the_last_pass(self):
        found = errors(table(claude_rows() + codex_rows(['0,1,0', '0,0,0', '-'])))
        self.assertTrue(any('(Codex), P3' in e and 'on Claude and on Codex' in e for e in found))

    def test_codex_must_run_on_the_pass_before_the_last(self):
        found = errors(table(claude_rows() + codex_rows(['0,1,0', '-', '0,0,0'])))
        self.assertTrue(any('(Codex), P2' in e and 'on Claude and on Codex' in e for e in found))

    def test_codex_counts_on_the_last_pass_must_be_clean(self):
        codex = codex_rows(['0,0,0', '0,0,0', '0,1,0'])
        self.assertTrue(any('(Codex)' in e and '1 Important finding(s)' in e for e in errors(table(claude_rows() + codex))))

    def test_one_clean_pass_after_an_unclean_one_fails(self):
        # Pass 7 unclean, pass 8 clean: not two clean passes in a row.
        body = table(claude_rows(before=('0,0,0', '0,1,0', '0,0,0', '0,0,0')))
        found = errors(body)
        self.assertTrue(any('Code quality (Claude), P2' in e and '1 Important finding(s)' in e for e in found))

    def test_codex_blocking_on_the_pass_before_the_last_fails(self):
        found = errors(table(claude_rows() + codex_rows(['0,0,0', '1,0,0', '0,0,0'])))
        self.assertTrue(any('(Codex), P2' in e and '1 Blocker(s) and' in e for e in found))

    def test_codex_important_on_the_pass_before_the_last_fails(self):
        found = errors(table(claude_rows() + codex_rows(['0,0,0', '0,1,0', '0,0,0'])))
        self.assertTrue(any('(Codex), P2' in e and '1 Important finding(s)' in e for e in found))

    def test_row_without_reviewer_fails_even_empty(self):
        for row in ('| | | | |', '|  |  |  |  |', '| | 1,0,0 | | |'):
            with self.subTest(row=row):
                body = table(claude_rows()) + '\n' + row + '\n\nSuite.'
                self.assertTrue(any('without a reviewer name' in e for e in errors(body)))

    def test_only_balanced_bold_is_read(self):
        for cell in ('__0,0,0__', '**0,0,0**'):
            with self.subTest(cell=cell):
                self.assertEqual(errors(table(claude_rows(last=(cell, '0,0,0', '0,0,0', '0,0,0')))), [])
        for cell in ('*0,0,0', '0,0,0*', '***0,0,0***', '**0,0,0', '**0,0,0__', '*0,0,0*'):
            with self.subTest(cell=cell):
                self.assertTrue(errors(table(claude_rows(last=(cell, '0,0,0', '0,0,0', '0,0,0')))))

    def test_bold_dash_on_the_last_pass_fails(self):
        found = errors(table(claude_rows() + codex_rows(['0,0,0', '0,0,0', '**-**'])))
        self.assertTrue(any('(Codex), P3' in e and 'on Claude and on Codex' in e for e in found))

    def test_claude_dash_on_the_pass_before_the_last_fails(self):
        found = errors(table(claude_rows(before=('-', '0,0,0', '0,0,0', '0,0,0'))))
        self.assertTrue(any('Product/contract (Claude), P2' in e and 'must read X,Y,Z' in e for e in found))

    def test_reviewers_run_again_on_the_head_fails(self):
        # P2 finds an Important on the head; P3 and P4 re-run on the same commit.
        passes = [('P1', OLD), ('P2', HEAD), ('P3', HEAD), ('P4', HEAD)]
        claude = [(label, ['0,1,0', '0,1,0', '0,0,0', '0,0,0']) for label, _ in claude_rows()]
        found = errors(table(claude, passes))
        self.assertTrue(any('P2' in e and 'do not run the reviewers again' in e for e in found))

    def test_last_two_passes_from_p10_to_p1_fail(self):
        passes = [(f'P{n}', OLD) for n in range(1, 10)] + [('P10', HEAD), ('P1', HEAD)]
        rows = [(label, ['0,0,0'] * 11) for label, _ in claude_rows()]
        self.assertTrue(any('a second P1' in e for e in errors(table(rows, passes))))

    def test_a_single_pass_fails(self):
        rows = [(label, ['0,0,0']) for label, _ in claude_rows()]
        found = errors(table(rows, passes=[('P1', HEAD)]))
        self.assertTrue(any('only one pass' in e for e in found))

    def test_pass_before_the_last_on_another_commit_fails(self):
        body = table(claude_rows(), passes=[('P1', OLD), ('P2', OLD), ('P3', HEAD)])
        self.assertTrue(any('the pass before the last read' in e for e in errors(body)))

    def test_last_two_passes_across_two_cycles_fail(self):
        body = table(claude_rows(), passes=[('P1', OLD), ('P2', HEAD), ('P1', HEAD)])
        self.assertTrue(any('a second P1' in e for e in errors(body)))

    def test_tag_in_inline_code_after_the_table_is_allowed(self):
        body = table(claude_rows()) + '\n\nRule: `<details>`, `P<n>`.'
        self.assertEqual(errors(body), [])

    def test_html_after_the_table_is_allowed(self):
        body = table(claude_rows()) + '\n\n<details><summary>Notes</summary>\n\nx\n\n</details>'
        self.assertEqual(errors(body), [])

    def test_row_without_leading_pipe_right_after_the_table_fails(self):
        body = table(claude_rows()) + '\nCode quality (Codex) | 1,0,0 | 1,0,0 | 1,0,0'
        self.assertIn('shows as a row on GitHub', errors(body)[0])

    # Placement: the table opens the description (fails closed).

    def test_table_must_open_the_description(self):
        lines = table(claude_rows()).split('\n')
        prefixes = {
            'heading': '## Review\n\n',
            'text': 'Texte.\n\n',
            'details': '<details><summary>Review</summary>\n\n',
            'tag split over lines': '<details\n>\n\n',
            'multi-line comment': '<!--\nnote\n-->\n\n',
            'comment glued to the header': '<!-- x -->',
            'comment indented as code': '    <!-- x -->\n\n',
            'comment closing glued': '<!--\nx\n-->',
            'invalid comment': '<!-- a -- b -->\n\n',
            'fence': '```\n<details>\n```\n\n',
            'tab fence': '\t```\n<details>\n\n\t```\n\n',
            'list fence': '- item\n  ```\n<details>\n\n- item2\n  ```\n\n',
            'inline code': 'Voir `<details>`.\n\n',
            'escaped': 'Texte \\<details>\n\n',
            'pi': '<?php\n\n',
            'cdata': '<![CDATA[\n\n',
        }
        for name, prefix in prefixes.items():
            with self.subTest(prefix=name):
                self.assertIn('must open the description', errors(prefix + '\n'.join(lines))[0])
        bodies = {
            'no outer pipes': '\n'.join(line.strip('|') for line in lines),
            'quoted': '\n'.join('> ' + line for line in lines),
            'list': '- ' + '\n  '.join(lines),
            'indented': '\n'.join('    ' + line for line in lines),
            'in a comment': '<!--\n' + '\n'.join(lines) + '\n-->',
        }
        for name, body in bodies.items():
            with self.subTest(body=name):
                self.assertIn('no review table', errors(body)[0])

    def test_blank_lines_and_line_comments_may_precede_the_table(self):
        body = ('\n<!-- claude-projects-attribution: {"github_login":"x"} -->\n'
                '   <!-- autre, en retrait de trois espaces -->\n\n' + table(claude_rows()))
        self.assertEqual(errors(body), [])

    def test_anything_after_the_table_is_allowed(self):
        after = ('\n\n<details><summary>Notes</summary>\n\n`<x>` P<n> <!-- c -->\n\n'
                 '```\ncode\n```\n</details>')
        self.assertEqual(errors(table(claude_rows()) + after), [])

    def test_second_reviewer_line_anywhere_fails(self):
        dirty = table(claude_rows(last=('1,0,0', '0,0,0', '0,0,0', '0,0,0'))).split('\n')
        seconds = {
            'second table': '\n'.join(dirty),
            'quoted': '\n'.join('> ' + line for line in dirty),
            'list': '- Review:\n\n' + '\n'.join('  ' + line for line in dirty),
            'no leading pipe': '\n'.join(line.lstrip('|') for line in dirty),
            'inline html': '| <strong>Reviewer</strong> | P1 (abc1234) |\n|---|---|',
            'in code': '```\n' + '\n'.join(dirty) + '\n```',
            'after a fence': '<div>\n```\n</div>\n\n' + '\n'.join(dirty),
        }
        for name, second in seconds.items():
            with self.subTest(second=name):
                found = errors(table(claude_rows()) + '\n\n' + second)
                self.assertTrue(any('another line holds "Reviewer"' in e for e in found), found)

    def test_unicode_space_is_not_a_blank_line(self):
        for space in ('\u00a0', '\u3000', '\x0b', '\x0c'):
            with self.subTest(space=repr(space)):
                after = table(claude_rows()) + '\n' + space + '\nCode quality (Codex) | 1,0,0'
                self.assertTrue(any('glued to the review table' in e for e in errors(after)))
                before = space + '\n' + table(claude_rows())
                self.assertIn('must open the description', errors(before)[0])

    def test_pass_numbers_and_counts_are_plain_ascii(self):
        passes = [('P1', HEAD), ('P01', HEAD), ('P2', HEAD)]
        self.assertIn('must read "P<n> (<commit>)"', errors(table(claude_rows(), passes))[0])
        wide = table(claude_rows(last=('\uff10,\uff10,\uff10', '0,0,0', '0,0,0', '0,0,0')))
        self.assertTrue(any('must read X,Y,Z' in e for e in errors(wide)))

    def test_any_line_glued_to_the_table_fails(self):
        body = table(claude_rows()) + '\nProduct/contract (Codex) 1,0,0'
        self.assertIn('shows as a row on GitHub', errors(body)[0])

    def test_html_or_comment_inside_the_table_fails(self):
        lines = table(claude_rows()).split('\n')
        for extra in ('<!-- x -->', '<br>'):
            with self.subTest(extra=extra):
                changed = lines[:3] + [lines[3] + ' ' + extra] + lines[4:]
                self.assertIn('holds HTML or a comment', errors('\n'.join(changed))[0])

    def test_text_after_a_blank_line_is_not_a_row(self):
        body = table(claude_rows()) + '\n\nNote: a | b.'
        self.assertEqual(errors(body), [])

    def test_row_without_name_but_results_fails(self):
        rows = claude_rows() + [('', ['0,0,0', '0,0,0', '5,5,5'])]
        self.assertTrue(any('without a reviewer name' in e for e in errors(table(rows))))

    def test_decomposed_accents_are_read(self):
        import unicodedata
        body = unicodedata.normalize('NFD', table(claude_rows()))
        self.assertEqual(errors(body), [])

    def test_cycle_overflow_is_reported_once(self):
        passes = [(f'P{n}', OLD) for n in range(1, 13)] + [('P13', HEAD)]
        rows = [(label, ['0,0,0'] * 13) for label, _ in claude_rows()]
        found = [e for e in errors(table(rows, passes)) if 'more than 10 passes' in e]
        self.assertEqual(len(found), 1)

    def test_separator_must_match_the_header(self):
        lines = table(claude_rows()).split('\n')
        lines[1] = '|---|---|'
        self.assertIn('no review table', errors('\n'.join(lines))[0])

    def test_aliases_are_exact_names(self):
        rows = claude_rows()
        rows[1] = ('Code whatever (Claude)', rows[1][1])
        self.assertTrue(any('row "Code whatever (Claude)"' in e for e in errors(table(rows))))
        rows[1] = ('code  QUALITY (claude)', claude_rows()[1][1])
        self.assertEqual(errors(table(rows)), [])

    def test_short_separator_is_a_table(self):
        lines = table(claude_rows()).split('\n')
        lines[1] = '|-|-|-|-|'
        self.assertEqual(errors('\n'.join(lines)), [])

    def test_short_profile_names_are_refused(self):
        rows = claude_rows()
        rows[1] = ('Quality (Claude)', rows[1][1])
        self.assertTrue(any('row "Quality (Claude)"' in e for e in errors(table(rows))))

    def test_french_labels_of_before_batch_6b_are_refused(self):
        # The French labels were read only by the script of main before the
        # merge of batch 6b; the script now reads English only.
        for label in ('Produit/contrat', 'Qualité code', 'Qualite code',
                      'Correction/tests', 'Sécurité/livraison'):
            with self.subTest(label=label):
                rows = claude_rows()
                rows[0] = (f'{label} (Claude)', rows[0][1])
                self.assertTrue(any(f'row "{label} (Claude)"' in e for e in errors(table(rows))))
        header = table(claude_rows()).replace('| Reviewer |', '| Relecteur |', 1)
        self.assertIn('no review table', errors(header)[0])

    def test_short_head_sha_is_refused(self):
        self.assertIn('not a full commit id', errors(table(claude_rows()), head=HEAD[:7])[0])


class CommandLineTest(unittest.TestCase):
    def run_main(self, body, head=HEAD):
        os.environ['REVIEW_TEST_BODY'] = body
        self.addCleanup(os.environ.pop, 'REVIEW_TEST_BODY', None)
        output = io.StringIO()
        with redirect_stdout(output):
            code = gate.main(['--head-sha', head, '--body-env', 'REVIEW_TEST_BODY'])
        return code, output.getvalue()

    def test_exit_zero_when_mergeable(self):
        code, output = self.run_main(table(claude_rows()))
        self.assertEqual(code, 0)
        self.assertIn('Review table OK', output)

    def test_exit_one_with_annotations(self):
        code, output = self.run_main('no table')
        self.assertEqual(code, 1)
        self.assertTrue(output.startswith('::error title=Review table::'))

    def test_body_file(self):
        import tempfile
        with tempfile.NamedTemporaryFile('w', suffix='.md', delete=False, encoding='utf-8') as handle:
            handle.write(table(claude_rows()))
        self.addCleanup(os.unlink, handle.name)
        output = io.StringIO()
        with redirect_stdout(output):
            code = gate.main(['--head-sha', HEAD, '--body-file', handle.name])
        self.assertEqual(code, 0)

    def test_annotation_data_is_escaped(self):
        rows = claude_rows()
        rows[0] = ('x%0A::warning::y (Claude)', rows[0][1])
        _, output = self.run_main(table(rows))
        self.assertNotIn('%0A::warning', output)
        self.assertIn('%250A', output)


def only(rows, labels):
    """Keep the rows of the given profiles, on both engines."""
    return [(label, cells) for label, cells in rows if label.split(' (')[0] in labels]


def files(*paths):
    import tempfile
    with tempfile.NamedTemporaryFile('w', suffix='.txt', delete=False, encoding='utf-8') as handle:
        handle.write('\n'.join(paths) + '\n')
    return handle.name


class RequiredProfilesTest(unittest.TestCase):
    """Thomas, 9 December 2026: the reviewers follow what the PR changes."""

    def test_rules_by_path(self):
        cases = {
            'docs/pr-validation.md': {'product'},
            'README.md': {'product'},
            'TESTS.md': {'product'},
            'tool/check_review_report.py': {'quality', 'correctness', 'security'},
            '.github/workflows/test.yml': {'quality', 'correctness', 'security'},
            '.agents/skills/pr-validation/SKILL.md': {'quality', 'correctness', 'security'},
            '.codex/agents/x.toml': {'quality', 'correctness', 'security'},
            'test/widget/a_test.dart': {'quality', 'correctness'},
            'patrol_test/a_test.dart': {'quality', 'correctness'},
            'lib/main.dart': set(gate.PROFILES),
            'pubspec.yaml': set(gate.PROFILES),
            'supabase/migrations/1.sql': set(gate.PROFILES),
            'assets/seed/x.json': set(gate.PROFILES),
        }
        for path, expected in cases.items():
            with self.subTest(path=path):
                self.assertEqual(set(gate.profiles_for_path(path)), expected)

    def test_codex_always_needs_security(self):
        # Even if the matrix rule of its prefix changed, any path under
        # .codex/ (any case) keeps Security/delivery, and so does the PR.
        weak = gate.parse_matrix(matrix_data(tools=['quality']))
        for path in ('.codex/agents/x.toml', '.CODEX/config.toml', '.Codex/notes.md', '.codex'):
            with self.subTest(path=path):
                self.assertIn('security', gate.profiles_for_path(path, weak))
        self.assertIn('security', gate.required_profiles(['docs/a.md', '.codex/agents/x.md'], weak))
        self.assertNotIn('security', gate.profiles_for_path('tool/x.py', weak))

    def test_union_of_the_files(self):
        self.assertEqual(set(gate.required_profiles(['docs/a.md', 'test/a_test.dart'])),
                         {'product', 'quality', 'correctness'})

    def test_no_list_or_empty_list_needs_all_four(self):
        self.assertEqual(gate.required_profiles(None), gate.ALL_PROFILES)
        self.assertEqual(gate.required_profiles(['', '  ']), gate.ALL_PROFILES)

    def test_docs_only_pr_needs_only_the_product_rows(self):
        body = table(only(claude_rows(), ['Product/contract'])
                     + only(codex_rows(['0,0,0'] * 3), ['Product/contract']))
        self.assertEqual(gate.check(body, HEAD, frozenset({'product'})).errors, [])
        # Without the list of files, all eight rows stay required.
        self.assertTrue(any('missing row' in e for e in errors(body)))

    def test_required_row_missing_fails(self):
        body = table(only(claude_rows(), ['Product/contract'])
                     + only(codex_rows(['0,0,0'] * 3), ['Product/contract']))
        found = gate.check(body, HEAD, frozenset({'product', 'correctness'})).errors
        self.assertIn('missing row: Correctness/tests (Claude)', found)
        self.assertIn('missing row: Correctness/tests (Codex)', found)

    def test_extra_rows_are_still_checked(self):
        rows = claude_rows(last=('0,1,0', '0,0,0', '0,0,0', '0,0,0'))
        body = table(rows)
        self.assertTrue(gate.check(body, HEAD, frozenset({'security'})).errors)

    def test_changed_files_option_and_environment(self):
        body = table(only(claude_rows(), ['Product/contract'])
                     + only(codex_rows(['0,0,0'] * 3), ['Product/contract']))
        listing = files('docs/a.md', 'README.md')
        self.addCleanup(os.unlink, listing)
        os.environ['X_BODY'] = body
        self.addCleanup(os.environ.pop, 'X_BODY', None)
        out = io.StringIO()
        with redirect_stdout(out):
            code = gate.main(['--head-sha', HEAD, '--body-env', 'X_BODY', '--changed-files', listing])
        self.assertEqual(code, 0, out.getvalue())
        self.assertIn('Product/contract', out.getvalue())
        # The workflow passes the list through REVIEW_CHANGED_FILES.
        os.environ['REVIEW_CHANGED_FILES'] = listing
        self.addCleanup(os.environ.pop, 'REVIEW_CHANGED_FILES', None)
        with redirect_stdout(io.StringIO()):
            self.assertEqual(gate.main(['--head-sha', HEAD, '--body-env', 'X_BODY']), 0)

    def test_required_for_prints_the_rows(self):
        listing = files('test/a_test.dart')
        self.addCleanup(os.unlink, listing)
        out = io.StringIO()
        with redirect_stdout(out):
            self.assertEqual(gate.main(['--required-for', listing]), 0)
        self.assertEqual(out.getvalue().splitlines(), [
            'Code quality (Claude)', 'Correctness/tests (Claude)',
            'Code quality (Codex)', 'Correctness/tests (Codex)'])

    def test_required_for_short_names_for_the_codex_launcher(self):
        listing = files('docs/a.md', 'tool/x.py')
        self.addCleanup(os.unlink, listing)
        out = io.StringIO()
        with redirect_stdout(out):
            self.assertEqual(gate.main(['--required-for', listing, '--short']), 0)
        self.assertEqual(out.getvalue().strip(), 'pc,cq,ct,sd')
        docs = files('docs/a.md')
        self.addCleanup(os.unlink, docs)
        out = io.StringIO()
        with redirect_stdout(out):
            gate.main(['--required-for', docs, '--short'])
        self.assertEqual(out.getvalue().strip(), 'pc')

    def test_missing_list_file_needs_all_four(self):
        self.assertIsNone(gate.read_paths('/nonexistent/changed-files.txt'))

    def test_profile_added_by_a_later_commit_is_not_applicable_before(self):
        # P1 read docs only; a later commit touched tool/, adding three profiles.
        rows = [(f'{label} (Claude)', ['0,0,0' if label == 'Product/contract' else 'n/a', '0,0,1', '0,0,0'])
                for label in LABELS]
        rows += [(f'{label} (Codex)', ['0,0,0' if label == 'Product/contract' else 'N/A', '0,0,0', '0,0,0'])
                 for label in LABELS]
        self.assertEqual(gate.check(table(rows), HEAD).errors, [])

    def test_not_applicable_is_refused_in_the_last_two_passes(self):
        rows = [(f'{label} (Claude)', ['0,0,0', 'n/a' if label == 'Code quality' else '0,0,0', '0,0,0'])
                for label in LABELS]
        found = gate.check(table(rows), HEAD).errors
        self.assertTrue(any('Code quality (Claude), P2' in e and 'n/a' in e for e in found), found)


# The rule of main before the matrix (PR 129, da80c67), copied as it was: the
# matrix must give exactly the same profiles for every path and every mix.
OLD_PROCESS = ('.github/', 'tool/', '.codex/', '.agents/', '.claude/')
OLD_TESTS = ('test/', 'patrol_test/', 'test_data/', 'integration_test/')
OLD_ALL = frozenset({'product', 'quality', 'correctness', 'security'})


def old_profiles_for_path(path):
    path = path.strip().replace('\\', '/').lstrip('/')
    folded = path.casefold()
    if folded.startswith(OLD_PROCESS):
        found = frozenset({'quality', 'correctness', 'security'})
    elif folded.startswith(OLD_TESTS):
        found = frozenset({'quality', 'correctness'})
    elif folded.startswith(('docs/',)) or folded.endswith('.md'):
        found = frozenset({'product'})
    else:
        found = OLD_ALL
    if folded.split('/', 1)[0] in ('.codex',):
        found |= {'security'}
    return found


def old_required_profiles(paths):
    paths = [p for p in (paths or []) if p.strip()]
    if not paths:
        return OLD_ALL
    return frozenset().union(*(old_profiles_for_path(p) for p in paths))


# One path or more of every kind, with the edges of each rule.
SAMPLE_PATHS = {
    'docs': ['docs/pr-validation.md', 'docs/decisions/x.md', 'docs/a.png', 'DOCS/A.TXT',
             'README.md', 'TESTS.md', 'PROJECT_STATUS.md', 'lib/notes.MD', '/docs/x',
             'docs\\windows\\x.txt', 'assets/x.md'],
    'tests': ['test/widget/a_test.dart', 'patrol_test/a_test.dart', 'test_data/x.json',
              'integration_test/app_test.dart', 'TEST/A.dart', 'test\\a_test.dart'],
    'tools': ['tool/check_review_report.py', 'tool/review-matrix.toml', '.github/workflows/test.yml',
              '.agents/skills/pr-validation/SKILL.md', '.codex/agents/x.toml', '.claude/settings.json',
              'tool/README.md', '.GitHub/x.yml', ' tool/x.py ', '.codex', '.CODEX/notes.md'],
    'app': ['lib/main.dart', 'pubspec.yaml', 'pubspec.lock', 'supabase/migrations/1.sql',
            'assets/seed/x.json', 'android/app/build.gradle', 'ios/Runner/Info.plist',
            'packages/ponderin_whisper/lib/a.dart', 'AGENTS.md.bak', 'docs', 'tool', 'tests/a.dart',
            'testing/a.dart', '.codexrc', '.github', 'CLAUDE.md~', 'x.mdx', 'analysis_options.yaml'],
}
ALL_SAMPLES = [p for paths in SAMPLE_PATHS.values() for p in paths]


def matrix_data(tools=('quality', 'correctness', 'security')):
    """A valid parsed matrix, like tool/review-matrix.toml."""
    return {
        'version': 1,
        'kind': [
            {'name': 'tools', 'prefixes': list(OLD_PROCESS), 'profiles': list(tools)},
            {'name': 'tests', 'prefixes': list(OLD_TESTS), 'profiles': ['quality', 'correctness']},
            {'name': 'docs', 'prefixes': ['docs/'], 'suffixes': ['.md'], 'profiles': ['product']},
        ],
        'default': {'name': 'app', 'profiles': sorted(OLD_ALL)},
    }


def matrix_file(text):
    import tempfile
    with tempfile.NamedTemporaryFile('w', suffix='.toml', delete=False, encoding='utf-8') as handle:
        handle.write(text)
    return handle.name


class ReviewMatrixTest(unittest.TestCase):
    """The rule moved to tool/review-matrix.toml without changing anything."""

    def setUp(self):
        gate._matrix_cache.clear()
        self.addCleanup(gate._matrix_cache.clear)

    def use_matrix_file(self, path):
        patcher = mock.patch.object(gate, 'MATRIX_PATH', Path(path))
        patcher.start()
        self.addCleanup(patcher.stop)
        gate._matrix_cache.clear()

    def test_the_matrix_of_the_repository_is_valid(self):
        self.assertIsNotNone(gate.default_matrix(), gate.matrix_problem())
        self.assertIsNone(gate.matrix_problem())
        self.assertEqual(gate.MATRIX_PATH.name, 'review-matrix.toml')
        self.assertEqual(gate.MATRIX_PATH.parent, Path(gate.__file__).resolve().parent)

    def test_each_kind_needs_the_same_profiles_as_before(self):
        expected = {
            'docs': {'product'},
            'tests': {'quality', 'correctness'},
            'tools': {'quality', 'correctness', 'security'},
            'app': set(OLD_ALL),
        }
        for kind, paths in SAMPLE_PATHS.items():
            for path in paths:
                with self.subTest(kind=kind, path=path):
                    self.assertEqual(set(gate.profiles_for_path(path)), set(old_profiles_for_path(path)))
                    found = set(gate.profiles_for_path(path))
                    if path.strip().casefold().startswith('.codex'):
                        self.assertLessEqual(expected[kind] | {'security'}, found)
                    else:
                        self.assertEqual(found, expected[kind])

    def test_every_mix_of_kinds_needs_the_same_profiles_as_before(self):
        firsts = [paths[0] for paths in SAMPLE_PATHS.values()]
        for size in range(1, len(firsts) + 1):
            for mix in itertools.combinations(firsts, size):
                with self.subTest(mix=mix):
                    self.assertEqual(gate.required_profiles(list(mix)), old_required_profiles(list(mix)))
        for left, right in itertools.product(ALL_SAMPLES, repeat=2):
            with self.subTest(mix=(left, right)):
                self.assertEqual(gate.required_profiles([left, right]),
                                 old_required_profiles([left, right]))
        self.assertEqual(gate.required_profiles(ALL_SAMPLES), OLD_ALL)

    def test_the_four_mixes_of_the_project_rules(self):
        cases = [
            (['docs/a.md'], 'pc'),
            (['test/a_test.dart'], 'cq,ct'),
            (['tool/x.py'], 'cq,ct,sd'),
            (['lib/main.dart'], 'pc,cq,ct,sd'),
            (['docs/a.md', 'test/a_test.dart'], 'pc,cq,ct'),
            (['test/a_test.dart', 'tool/x.py'], 'cq,ct,sd'),
            (['docs/a.md', '.github/x.yml'], 'pc,cq,ct,sd'),
        ]
        for paths, short in cases:
            listing = files(*paths)
            self.addCleanup(os.unlink, listing)
            out = io.StringIO()
            with redirect_stdout(out):
                self.assertEqual(gate.main(['--required-for', listing, '--short']), 0)
            with self.subTest(paths=paths):
                self.assertEqual(out.getvalue().strip(), short)

    def test_broken_matrices_need_all_four(self):
        good = matrix_data()
        broken = {
            'no version': {k: v for k, v in good.items() if k != 'version'},
            'version 2': {**good, 'version': 2},
            'version as text': {**good, 'version': '1'},
            'version true': {**good, 'version': True},
            'no kind': {k: v for k, v in good.items() if k != 'kind'},
            'empty kind list': {**good, 'kind': []},
            'kind not a list': {**good, 'kind': {'name': 'x'}},
            'no default': {k: v for k, v in good.items() if k != 'default'},
            'empty default': {**good, 'default': {'profiles': []}},
            'unknown top key': {**good, 'levels': {}},
            'unknown kind key': {**good, 'kind': [{**good['kind'][0], 'prefix': ['x/']}]},
            'unknown profile': {**good, 'kind': [{**good['kind'][0], 'profiles': ['qa']}]},
            'no profile': {**good, 'kind': [{**good['kind'][0], 'profiles': []}]},
            'profile in capitals': {**good, 'kind': [{**good['kind'][0], 'profiles': ['Quality']}]},
            'profile with spaces': {**good, 'kind': [{**good['kind'][0], 'profiles': [' security']}]},
            'profiles as text': {**good, 'kind': [{**good['kind'][0], 'profiles': 'quality'}]},
            'no prefix nor suffix': {**good, 'kind': [{'name': 'x', 'profiles': ['product']}]},
            'empty prefix': {**good, 'kind': [{**good['kind'][0], 'prefixes': ['']}]},
            'slash prefix': {**good, 'kind': [{**good['kind'][0], 'prefixes': ['/']}]},
            'prefix not text': {**good, 'kind': [{**good['kind'][0], 'prefixes': [1]}]},
            'same name twice': {**good, 'kind': [good['kind'][0], good['kind'][0]]},
            'nameless kind': {**good, 'kind': [{k: v for k, v in good['kind'][0].items() if k != 'name'}]},
            'blank kind name': {**good, 'kind': [{**good['kind'][0], 'name': ' '}]},
            'nameless default': {**good, 'default': {'profiles': sorted(OLD_ALL)}},
            'empty default name': {**good, 'default': {'name': '', 'profiles': sorted(OLD_ALL)}},
            'default name not text': {**good, 'default': {'name': 7, 'profiles': sorted(OLD_ALL)}},
            'unknown default key': {**good, 'default': {**good['default'], 'kinds': []}},
            'not a table': [],
        }
        for name, data in broken.items():
            with self.subTest(name=name):
                with self.assertRaises(gate.MatrixError):
                    gate.parse_matrix(data)

    def test_missing_unreadable_or_wrong_matrix_file_needs_all_four(self):
        texts = {
            'not TOML': 'version = = 1\n',
            'wrong version': gate.MATRIX_PATH.read_text(encoding='utf-8').replace('version = 1', 'version = 9'),
            'docs only for everything': 'version = 1\n[[kind]]\nname = "x"\nprefixes = ["/"]\n'
                                        'profiles = ["product"]\n[default]\nprofiles = ["product"]\n',
            'empty file': '',
        }
        paths = {name: matrix_file(text) for name, text in texts.items()}
        paths['missing'] = '/nonexistent/review-matrix.toml'
        for name, path in paths.items():
            if name != 'missing':
                self.addCleanup(os.unlink, path)
            with self.subTest(name=name):
                self.use_matrix_file(path)
                self.assertIsNone(gate.default_matrix())
                self.assertTrue(gate.matrix_problem())
                for sample in ('docs/a.md', 'test/a_test.dart', 'tool/x.py', 'lib/main.dart'):
                    self.assertEqual(gate.profiles_for_path(sample), gate.ALL_PROFILES)
                self.assertEqual(gate.required_profiles(['docs/a.md']), gate.ALL_PROFILES)
                listing = files('docs/a.md')
                self.addCleanup(os.unlink, listing)
                out, err = io.StringIO(), io.StringIO()
                with redirect_stdout(out), redirect_stderr(err):
                    self.assertEqual(gate.main(['--required-for', listing, '--short']), 0)
                self.assertEqual(out.getvalue().strip(), 'pc,cq,ct,sd')
                self.assertIn('::warning title=Review matrix::', err.getvalue())

    def test_no_tomllib_or_unreadable_file_needs_all_four(self):
        real_import = __import__

        def no_tomllib(name, *args, **kwargs):
            if name == 'tomllib':
                raise ImportError('No module named tomllib')
            return real_import(name, *args, **kwargs)

        failures = {
            'no tomllib': mock.patch('builtins.__import__', no_tomllib),
            'OSError': mock.patch('builtins.open', side_effect=PermissionError('denied')),
        }
        for name, patcher in failures.items():
            with self.subTest(name=name):
                gate._matrix_cache.clear()
                with patcher:
                    self.assertIsNone(gate.default_matrix())
                self.assertIn('cannot read', gate.matrix_problem())
                self.assertEqual(gate.required_profiles(['docs/a.md']), gate.ALL_PROFILES)
                listing = files('test/a_test.dart')
                self.addCleanup(os.unlink, listing)
                out, err = io.StringIO(), io.StringIO()
                with redirect_stdout(out), redirect_stderr(err):
                    self.assertEqual(gate.main(['--required-for', listing, '--short']), 0)
                self.assertEqual(out.getvalue().strip(), 'pc,cq,ct,sd')
                self.assertIn('::warning title=Review matrix::', err.getvalue())

    def test_a_docs_only_table_fails_when_the_matrix_is_broken(self):
        self.use_matrix_file('/nonexistent/review-matrix.toml')
        body = table(only(claude_rows(), ['Product/contract'])
                     + only(codex_rows(['0,0,0'] * 3), ['Product/contract']))
        os.environ['X_BODY'] = body
        self.addCleanup(os.environ.pop, 'X_BODY', None)
        listing = files('docs/a.md')
        self.addCleanup(os.unlink, listing)
        out, err = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(err):
            code = gate.main(['--head-sha', HEAD, '--body-env', 'X_BODY', '--changed-files', listing])
        self.assertEqual(code, 1)
        self.assertIn('missing row: Code quality (Claude)', out.getvalue())
        self.assertIn('Review matrix', err.getvalue())

    def test_a_valid_matrix_file_is_followed(self):
        # The script reads the file, not a copy of the rule: a matrix that
        # asks more is obeyed (the stricter way, so no PR loses a reviewer).
        text = gate.MATRIX_PATH.read_text(encoding='utf-8').replace(
            'profiles = ["product"]', 'profiles = ["product", "security"]')
        path = matrix_file(text)
        self.addCleanup(os.unlink, path)
        self.use_matrix_file(path)
        self.assertIsNone(gate.matrix_problem())
        self.assertEqual(set(gate.profiles_for_path('docs/a.md')), {'product', 'security'})


if __name__ == '__main__':
    unittest.main()
