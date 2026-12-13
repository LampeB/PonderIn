"""Tests for tool/check_review_report.py, the review table gate of every PR."""

import dataclasses
import io
import itertools
import json
import os
import subprocess
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
import sys
import unittest
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))

import check_review_report as gate  # noqa: E402

HEAD = 'a' * 40
OLD = 'b' * 40


def setUpModule():
    # In CI these tests run inside a pull_request event: without this, a test
    # that gives no size would read the size of the real PR.
    patcher = mock.patch.dict(os.environ)
    patcher.start()
    unittest.addModuleCleanup(patcher.stop)
    os.environ.pop('GITHUB_EVENT_PATH', None)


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


LABELS = ['Product/contract', 'Code quality', 'Correctness/tests', 'Security/delivery',
          'AI instructions/configuration']


def claude_rows(last=('0,0,1', '0,0,0', '0,0,0', '0,0,0'), first=('1,2,0', '0,0,0', '0,1,3', '0,0,0'),
                before=('0,0,2', '0,0,0', '0,0,0', '0,0,0')):
    """Claude rows over three passes: P1, then the two passes before the merge.

    The cells are those of the four general profiles; the AI one is clean.
    """
    cells = [*zip(first, before, last), ('0,0,0',) * 3]
    return [(f'{label} (Claude)', list(row)) for label, row in zip(LABELS, cells, strict=True)]


def codex_rows(cells):
    return [(f'{label} (Codex)', list(cells)) for label in LABELS]


def both(*profiles):
    """These profiles on Claude and on Codex."""
    return frozenset((profile, engine) for profile in profiles for engine in gate.ENGINES)


def steps(*profiles):
    """A review that requires these profiles on both engines and never rises."""
    return (('N2', both(*profiles)),)


def required(paths, lines=None, **matrix):
    """The reviewers a PR needs before any Blocker."""
    return gate.review_steps(paths, lines, **matrix)[0][1]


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
        found = errors(table(claude_rows()[:3]))
        self.assertIn('missing row: Security/delivery (Claude)', found)
        self.assertIn('missing row: AI instructions/configuration (Claude)', found)

    def test_codex_rows_need_every_profile(self):
        rows = claude_rows() + [('Product/contract (Codex)', ['0,0,0'] * 3)]
        found = errors(table(rows))
        self.assertIn('missing row: Code quality (Codex)', found)
        self.assertIn('missing row: Correctness/tests (Codex)', found)

    def test_codex_and_claude_rows_pass_when_all_clean(self):
        codex = [(label.replace('Claude', 'Codex'), cells) for label, cells in claude_rows()]
        self.assertEqual(errors(table(claude_rows() + codex)), [])

    def test_claude_only_table_fails(self):
        # Claude rows only, as allowed before 8 December.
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
        self.assertTrue(any('(Codex), P3' in e and 'Codex did not run' in e for e in found))

    def test_codex_must_run_on_the_pass_before_the_last(self):
        found = errors(table(claude_rows() + codex_rows(['0,1,0', '-', '0,0,0'])))
        self.assertTrue(any('(Codex), P2' in e and 'Codex did not run' in e for e in found))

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
        self.assertTrue(any('(Codex), P3' in e and 'Codex did not run' in e for e in found))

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
            'lib/main.dart': OLD_ALL,
            'pubspec.yaml': OLD_ALL,
            'supabase/migrations/1.sql': OLD_ALL,
            'assets/seed/x.json': OLD_ALL,
        }
        for path, expected in cases.items():
            with self.subTest(path=path):
                self.assertEqual(gate.reviewers_for_path(path, 'N2') - gate.AI_REVIEWERS, both(*expected))

    def test_codex_always_needs_security(self):
        # Even if the matrix rule of its prefix changed, any path under
        # .codex/ (any case) keeps Security/delivery, and so does the PR.
        weak = gate.parse_matrix(matrix_data(tools=['quality']))
        weak = dataclasses.replace(weak, sensitive=NO_ZONE)
        for path in ('.codex/agents/x.toml', '.CODEX/config.toml', '.Codex/notes.md', '.codex'):
            with self.subTest(path=path):
                for level in gate.MATRIX_LEVELS:
                    self.assertLessEqual(both('security'), gate.reviewers_for_path(path, level, weak))
        self.assertLessEqual(both('security'), required(['docs/a.md', '.codex/agents/x.md'], 1, matrix=weak))
        self.assertNotIn(('security', 'codex'), gate.reviewers_for_path('tool/x.py', 'N1', weak))

    def test_union_of_the_files(self):
        self.assertEqual(required(['docs/a.md', 'test/a_test.dart']),
                         both('product', 'quality', 'correctness'))

    def test_no_list_or_empty_list_needs_all_five(self):
        self.assertEqual(gate.review_steps(None), gate.FULL_REVIEW)
        self.assertEqual(gate.review_steps(['', '  '], 1), gate.FULL_REVIEW)
        self.assertEqual(gate.FULL_REVIEW[0][1], both(*OLD_ALL, 'ai'))

    def test_docs_only_pr_needs_only_the_product_rows(self):
        body = table(only(claude_rows(), ['Product/contract'])
                     + only(codex_rows(['0,0,0'] * 3), ['Product/contract']))
        self.assertEqual(gate.check(body, HEAD, steps('product')).errors, [])
        # Without the list of files, all ten rows stay required.
        self.assertTrue(any('missing row' in e for e in errors(body)))

    def test_required_row_missing_fails(self):
        body = table(only(claude_rows(), ['Product/contract'])
                     + only(codex_rows(['0,0,0'] * 3), ['Product/contract']))
        found = gate.check(body, HEAD, steps('product', 'correctness')).errors
        self.assertIn('missing row: Correctness/tests (Claude)', found)
        self.assertIn('missing row: Correctness/tests (Codex)', found)

    def test_extra_rows_are_still_checked(self):
        rows = claude_rows(last=('0,1,0', '0,0,0', '0,0,0', '0,0,0'))
        body = table(rows)
        self.assertTrue(gate.check(body, HEAD, steps('security')).errors)

    def test_changed_files_option_and_environment(self):
        body = table(only(claude_rows(first=('0,2,0',) * 4), ['Product/contract'])
                     + only(codex_rows(['0,0,0'] * 3), ['Product/contract']))
        listing = files('docs/a.md', 'README.md')
        self.addCleanup(os.unlink, listing)
        os.environ['X_BODY'] = body
        self.addCleanup(os.environ.pop, 'X_BODY', None)
        out = io.StringIO()
        with redirect_stdout(out):
            code = gate.main(['--head-sha', HEAD, '--body-env', 'X_BODY', '--changed-files', listing])
        self.assertEqual(code, 0, out.getvalue())
        self.assertIn('(Product/contract (Claude), Product/contract (Codex))', out.getvalue())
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

    def test_missing_or_unreadable_list_file_needs_all_five(self):
        self.assertIsNone(gate.read_paths('/nonexistent/changed-files.txt'))
        self.assertIsNone(gate.read_paths(str(Path(__file__).parent)))  # a folder
        listing = files('docs/a.md')
        self.addCleanup(os.unlink, listing)
        Path(listing).write_bytes(b'docs/\xff.md\n')
        self.assertIsNone(gate.read_paths(listing))

    def test_profile_added_by_a_later_commit_is_not_applicable_before(self):
        # P1 read docs only; a later commit added the other profiles.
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


NO_ZONE = ('no-such-folder/',)


def at_every_level(profiles):
    return {level: list(profiles) for level in gate.MATRIX_LEVELS}


def matrix_data(tools=('quality', 'correctness', 'security')):
    """A valid parsed matrix, like tool/review-matrix.toml."""
    return {
        'version': 4,
        'size': {'very_small_up_to': 50, 'small_up_to': 300},
        'sensitive': {'prefixes': ['lib/main.dart', '.github/']},
        'ai': {'folders': ['.claude/'], 'files': ['docs/rules.md'], 'file_names': ['CLAUDE.md']},
        'kind': [
            {'name': 'tools', 'prefixes': list(OLD_PROCESS), 'profiles': at_every_level(tools)},
            {'name': 'tests', 'prefixes': list(OLD_TESTS), 'profiles': at_every_level(['quality', 'correctness'])},
            {'name': 'docs', 'prefixes': ['docs/'], 'suffixes': ['.md'],
             'profiles': at_every_level(['product'])},
        ],
        'default': {'name': 'app', 'profiles': at_every_level(sorted(OLD_ALL))},
    }


def matrix_file(text):
    import tempfile
    with tempfile.NamedTemporaryFile('w', suffix='.toml', delete=False, encoding='utf-8') as handle:
        handle.write(text)
    return handle.name


class ReviewMatrixTest(unittest.TestCase):
    """The file tool/review-matrix.toml: the rule of before at level N2, and its format."""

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

    def without_zones(self):
        """The matrix without its sensitive zones, AI paths included."""
        return dataclasses.replace(gate.default_matrix(), sensitive=NO_ZONE,
                                   ai_folders=NO_ZONE, ai_files=NO_ZONE, ai_file_names=NO_ZONE)

    def test_each_kind_needs_the_same_profiles_as_before_at_n2(self):
        expected = {
            'docs': {'product'},
            'tests': {'quality', 'correctness'},
            'tools': {'quality', 'correctness', 'security'},
            'app': set(OLD_ALL),
        }
        for kind, paths in SAMPLE_PATHS.items():
            for path in paths:
                with self.subTest(kind=kind, path=path):
                    found = gate.reviewers_for_path(path, 'N2') - gate.AI_REVIEWERS
                    self.assertEqual(found, both(*old_profiles_for_path(path)))
                    if path.strip().casefold().startswith('.codex'):
                        self.assertLessEqual(both(*expected[kind], 'security'), found)
                    else:
                        self.assertEqual(found, both(*expected[kind]))

    def test_every_mix_in_a_large_pr_without_zone_needs_the_same_profiles_as_before(self):
        matrix = self.without_zones()
        firsts = [paths[0] for paths in SAMPLE_PATHS.values()]
        for size in range(1, len(firsts) + 1):
            for mix in itertools.combinations(firsts, size):
                with self.subTest(mix=mix):
                    self.assertEqual(required(list(mix), 301, matrix=matrix) - gate.AI_REVIEWERS,
                                     both(*old_required_profiles(list(mix))))
        for left, right in itertools.product(ALL_SAMPLES, repeat=2):
            with self.subTest(mix=(left, right)):
                self.assertEqual(required([left, right], 301, matrix=matrix) - gate.AI_REVIEWERS,
                                 both(*old_required_profiles([left, right])))
        self.assertEqual(required(ALL_SAMPLES, 301, matrix=matrix) - gate.AI_REVIEWERS, both(*OLD_ALL))

    def test_a_large_or_sensitive_pr_never_needs_fewer_profiles_than_before(self):
        matrix = gate.default_matrix()
        for left, right in itertools.product(ALL_SAMPLES, repeat=2):
            for lines in (None, 1, 301):
                if lines == 1 and gate.review_level([left, right], lines, matrix)[0] == 'N0':
                    continue
                with self.subTest(mix=(left, right), lines=lines):
                    self.assertLessEqual(both(*old_required_profiles([left, right])),
                                         required([left, right], lines))

    def test_broken_matrices_need_all_five(self):
        good = matrix_data()
        broken = {
            'no version': {k: v for k, v in good.items() if k != 'version'},
            'version 3': {**good, 'version': 3},
            'version as text': {**good, 'version': '4'},
            'version true': {**good, 'version': True},
            'no kind': {k: v for k, v in good.items() if k != 'kind'},
            'empty kind list': {**good, 'kind': []},
            'kind not a list': {**good, 'kind': {'name': 'x'}},
            'no default': {k: v for k, v in good.items() if k != 'default'},
            'empty default': {**good, 'default': {'name': 'app', 'profiles': {}}},
            'unknown top key': {**good, 'levels': {}},
            'unknown kind key': {**good, 'kind': [{**good['kind'][0], 'prefix': ['x/']}]},
            'unknown profile': {**good, 'kind': [{**good['kind'][0], 'profiles': at_every_level(['qa'])}]},
            'no profile': {**good, 'kind': [{**good['kind'][0], 'profiles': at_every_level([])}]},
            'profile in capitals': {**good, 'kind': [{**good['kind'][0], 'profiles': at_every_level(['Quality'])}]},
            'profile with spaces': {**good, 'kind': [{**good['kind'][0], 'profiles': at_every_level([' security'])}]},
            'profiles as text': {**good, 'kind': [{**good['kind'][0], 'profiles': {**at_every_level(['quality']), 'N1': 'quality'}}]},
            'one list for every level': {**good, 'kind': [{**good['kind'][0], 'profiles': ['quality']}]},
            'no prefix nor suffix': {**good, 'kind': [{'name': 'x', 'profiles': at_every_level(['product'])}]},
            'empty prefix': {**good, 'kind': [{**good['kind'][0], 'prefixes': ['']}]},
            'slash prefix': {**good, 'kind': [{**good['kind'][0], 'prefixes': ['/']}]},
            'prefix not text': {**good, 'kind': [{**good['kind'][0], 'prefixes': [1]}]},
            'same name twice': {**good, 'kind': [good['kind'][0], good['kind'][0]]},
            'nameless kind': {**good, 'kind': [{k: v for k, v in good['kind'][0].items() if k != 'name'}]},
            'blank kind name': {**good, 'kind': [{**good['kind'][0], 'name': ' '}]},
            'nameless default': {**good, 'default': {'profiles': at_every_level(sorted(OLD_ALL))}},
            'empty default name': {**good, 'default': {'name': '', 'profiles': at_every_level(sorted(OLD_ALL))}},
            'default name not text': {**good, 'default': {'name': 7, 'profiles': at_every_level(sorted(OLD_ALL))}},
            'unknown default key': {**good, 'default': {**good['default'], 'kinds': []}},
            'not a table': [],
            'no size': {k: v for k, v in good.items() if k != 'size'},
            'size not a table': {**good, 'size': 300},
            'empty size': {**good, 'size': {}},
            'unknown size key': {**good, 'size': {**good['size'], 'large_from': 301}},
            'size as text': {**good, 'size': {**good['size'], 'small_up_to': '300'}},
            'size true': {**good, 'size': {**good['size'], 'very_small_up_to': True}},
            'size with decimals': {**good, 'size': {**good['size'], 'small_up_to': 300.0}},
            'size zero': {**good, 'size': {**good['size'], 'very_small_up_to': 0}},
            'no very small size': {**good, 'size': {'small_up_to': 300}},
            'very small not below small': {**good, 'size': {'very_small_up_to': 300, 'small_up_to': 300}},
            'no sensitive zone': {k: v for k, v in good.items() if k != 'sensitive'},
            'sensitive not a table': {**good, 'sensitive': ['lib/']},
            'empty sensitive list': {**good, 'sensitive': {'prefixes': []}},
            'blank sensitive prefix': {**good, 'sensitive': {'prefixes': [' ']}},
            'sensitive suffixes': {**good, 'sensitive': {'prefixes': ['lib/'], 'suffixes': ['.md']}},
            'no ai table': {k: v for k, v in good.items() if k != 'ai'},
            'ai not a table': {**good, 'ai': ['.claude/']},
            **{f'no ai {key}': {**good, 'ai': {k: v for k, v in good['ai'].items() if k != key}}
               for key in good['ai']},
            **{f'empty ai {key}': {**good, 'ai': {**good['ai'], key: []}} for key in good['ai']},
            'ai folder without a slash': {**good, 'ai': {**good['ai'], 'folders': ['.claude']}},
            'ai file name with a folder': {**good, 'ai': {**good['ai'], 'file_names': ['docs/CLAUDE.md']}},
            'unknown ai key': {**good, 'ai': {**good['ai'], 'suffixes': ['.toml']}},
            'ai profile in a kind': {**good, 'kind': [{**good['kind'][0], 'profiles': at_every_level(['quality', 'ai'])}]},
            'level missing': {**good, 'default': {'name': 'app', 'profiles': {
                level: sorted(OLD_ALL) for level in ('N0', 'N1', 'N2', 'N3')}}},
            'unknown level': {**good, 'default': {'name': 'app', 'profiles': {
                **at_every_level(sorted(OLD_ALL)), 'N6': ['product']}}},
            'N5 in the file': {**good, 'default': {'name': 'app', 'profiles': {
                **at_every_level(sorted(OLD_ALL)), 'N5': ['product']}}},
            'a level loses a profile': {**good, 'default': {'name': 'app', 'profiles': {
                **at_every_level(sorted(OLD_ALL)), 'N3': ['product']}}},
            'one engine at N1 as at N0': {**good, 'default': {**good['default'], 'engines': {
                'N0': ['codex'], 'N1': ['codex']}}},
            'one engine from N0 to N4': {**good, 'default': {**good['default'], 'engines': at_every_level(['codex'])}},
            'one engine at N1 for a kind': {**good, 'kind': [{**good['kind'][0], 'engines': {
                'N0': ['claude'], 'N1': ['claude']}}]},
            'a level loses an engine': {**good, 'default': {**good['default'], 'engines': {'N2': ['codex']}}},
            'a level swaps its engine': {**good, 'default': {**good['default'], 'engines': {
                'N0': ['claude'], 'N1': ['codex']}}},
            'unknown engine': {**good, 'default': {**good['default'], 'engines': {'N0': ['gemini']}}},
            'engine in capitals': {**good, 'default': {**good['default'], 'engines': {'N0': ['Codex']}}},
            'no engine': {**good, 'default': {**good['default'], 'engines': {'N0': []}}},
            'engine as text': {**good, 'default': {**good['default'], 'engines': {'N0': 'codex'}}},
            'one engine list for every level': {**good, 'default': {**good['default'], 'engines': ['codex']}},
            'engine at an unknown level': {**good, 'default': {**good['default'], 'engines': {'N5': ['codex']}}},
        }
        gate.parse_matrix(good)  # only the change of each case is wrong
        for name, data in broken.items():
            with self.subTest(name=name):
                with self.assertRaises(gate.MatrixError):
                    gate.parse_matrix(data)

    def test_missing_unreadable_or_wrong_matrix_file_needs_all_five(self):
        texts = {
            'not TOML': 'version = = 1\n',
            'wrong version': gate.MATRIX_PATH.read_text(encoding='utf-8').replace('version = 4', 'version = 9'),
            'docs only for everything': gate.MATRIX_PATH.read_text(encoding='utf-8').replace(
                'prefixes = ["docs/"]', 'prefixes = ["/"]'),
            'the matrix of before (version 1)': 'version = 1\n[[kind]]\nname = "docs"\nprefixes = ["docs/"]\n'
                                                'profiles = ["product"]\n[default]\nname = "app"\n'
                                                'profiles = ["product"]\n',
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
                    self.assertEqual(gate.reviewers_for_path(sample, 'N0'), gate.ALL_REVIEWERS)
                self.assertEqual(gate.review_steps(['docs/a.md'], 1), gate.FULL_REVIEW)
                listing = files('docs/a.md')
                self.addCleanup(os.unlink, listing)
                out, err = io.StringIO(), io.StringIO()
                with redirect_stdout(out), redirect_stderr(err):
                    self.assertEqual(gate.main(['--required-for', listing, '--short']), 0)
                self.assertEqual(out.getvalue().strip(), 'pc,cq,ct,sd,ai')
                self.assertIn('::warning title=Review matrix::', err.getvalue())

    def test_no_tomllib_or_unreadable_file_needs_all_five(self):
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
                self.assertEqual(gate.review_steps(['docs/a.md'], 1), gate.FULL_REVIEW)
                listing = files('test/a_test.dart')
                self.addCleanup(os.unlink, listing)
                out, err = io.StringIO(), io.StringIO()
                with redirect_stdout(out), redirect_stderr(err):
                    self.assertEqual(gate.main(['--required-for', listing, '--short']), 0)
                self.assertEqual(out.getvalue().strip(), 'pc,cq,ct,sd,ai')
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
            'profiles.N2 = ["product"]', 'profiles.N2 = ["product", "security"]')
        path = matrix_file(text)
        self.addCleanup(os.unlink, path)
        self.use_matrix_file(path)
        self.assertIsNone(gate.matrix_problem())
        self.assertEqual(required(['docs/a.md'], 301), both('product', 'security'))


class ReviewLevelHelpers(unittest.TestCase):
    # One path of each kind outside every sensitive zone.
    PLAIN = {'docs': 'docs/product/a.md', 'tests': 'test/a_test.dart', 'tools': 'tool/stt_lab/x.py',
             'app': 'lib/presentation/screens/a.dart'}

    @staticmethod
    def short(reviewers):
        """The profiles, then the engine if not both: "pc,sd" or "pc claude + ct codex"."""
        names = {engine: ','.join(gate.SHORT_NAMES[p] for p in gate.PROFILES if (p, engine) in reviewers)
                 for engine in gate.ENGINES}
        if names['claude'] == names['codex']:
            return names['claude']
        return ' + '.join(f'{found} {engine}' for engine, found in names.items() if found)

    def run_main(self, args):
        out, err = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(err):
            code = gate.main(args)
        return code, out.getvalue(), err.getvalue()


class ReviewLevelTest(ReviewLevelHelpers):
    """Thomas, 12 December 2026: the size and the sensitive zones count too."""

    # The table of docs/decisions/2026-12-13-review-escalation-single-engine.md,
    # cell by cell: the profiles, then the engine when there is only one.
    CELLS = {
        'docs': {'N0': 'pc claude', 'N1': 'pc', 'N2': 'pc', 'N3': 'pc,sd', 'N4': 'pc,ct,sd'},
        'tests': {'N0': 'ct codex', 'N1': 'ct', 'N2': 'cq,ct', 'N3': 'cq,ct,sd', 'N4': 'pc,cq,ct,sd'},
        'tools': {'N0': 'cq,ct codex', 'N1': 'cq,ct', 'N2': 'cq,ct,sd', 'N3': 'pc,cq,ct,sd',
                  'N4': 'pc,cq,ct,sd'},
        'app': {'N0': 'pc,cq,ct codex', 'N1': 'pc,cq,ct', 'N2': 'pc,cq,ct,sd', 'N3': 'pc,cq,ct,sd',
                'N4': 'pc,cq,ct,sd'},
    }
    # The zones Thomas listed on 12 December 2026, one path in each.
    ZONES = ['lib/main.dart', 'lib/app.dart', 'lib/presentation/navigation/router.dart',
             'lib/core/config/env.dart', 'lib/data/db.dart', 'lib/domain/card.dart',
             'supabase/migrations/1.sql', 'lib/services/quiz_orchestration/x.dart',
             'lib/services/speech/x.dart', 'lib/services/audio/x.dart', 'lib/core/stt/x.dart',
             'lib/services/purchases/x.dart', 'assets/translations/en.json', 'android/build.gradle',
             'ios/Runner/Info.plist', 'pubspec.yaml', 'pubspec.lock', 'packages/a/lib/a.dart',
             'tool/build_release.ps1', 'tool/deploy-edge-functions.py', '.github/workflows/x.yml',
             '.codex/config.toml', '.agents/skills/x/SKILL.md', '.claude/settings.json',
             'tool/check_review_report.py', 'tool/codex-review.sh', 'tool/check-pr-policy.ps1',
             'tool/test_check_review_report.py', 'tool/test_codex_review.py', 'tool/review-matrix.toml',
             'docs/pr-validation.md',
             'docs/decisions/x.md', 'AGENTS.md']

    def level(self, paths, lines):
        return gate.review_level(paths, lines, gate.default_matrix())[0]

    def test_every_cell(self):
        for kind, cells in self.CELLS.items():
            for level, expected in cells.items():
                with self.subTest(kind=kind, level=level):
                    self.assertEqual(self.short(gate.reviewers_for_path(self.PLAIN[kind], level)), expected)
            self.assertEqual(self.short(gate.reviewers_for_path(self.PLAIN[kind], 'N5')), 'pc,cq,ct,sd')

    def test_size_and_zone_give_the_level(self):
        for path in self.PLAIN.values():
            with self.subTest(path=path):
                self.assertEqual(self.level([path], 1), 'N0')
                self.assertEqual(self.level([path], 50), 'N0')
                self.assertEqual(self.level([path], 51), 'N1')
                self.assertEqual(self.level([path], 300), 'N1')
                self.assertEqual(self.level([path], 301), 'N2')
                self.assertEqual(self.level([path, 'AGENTS.md'], 1), 'N3')
                self.assertEqual(self.level([path, 'AGENTS.md'], 300), 'N3')
                self.assertEqual(self.level([path, 'AGENTS.md'], 301), 'N4')

    def test_an_unknown_size_counts_as_large(self):
        self.assertEqual(self.level(['docs/a.md'], None), 'N2')
        self.assertEqual(self.level(['docs/decisions/a.md'], None), 'N4')
        self.assertEqual(self.short(required(['test/a_test.dart'])), 'cq,ct')

    def test_no_changed_line_counts_as_large(self):
        # Only binary or renamed files: the number says nothing about the PR.
        self.assertEqual(self.level(['assets/sounds/a.mp3'], 0), 'N2')
        self.assertEqual(self.level(['ios/a.png'], 0), 'N4')
        self.assertIn('0 changed lines (binary or renamed files only), counted as large',
                      gate.describe_level(['assets/sounds/a.mp3'], 0))

    def test_every_sensitive_zone(self):
        for path in self.ZONES:
            for written in (path, '/' + path, path.upper(), path.replace('/', '\\'), f' {path} '):
                with self.subTest(path=written):
                    self.assertEqual(self.level([written], 1), 'N3')

    def test_each_prefix_of_the_matrix_is_one_of_the_zones(self):
        for prefix in gate.default_matrix().sensitive:
            with self.subTest(prefix=prefix):
                self.assertTrue(any(z.casefold().startswith(prefix) for z in self.ZONES))

    def test_neighbours_of_the_zones_are_not_sensitive(self):
        for path in ('lib/presentation/screens/a.dart', 'lib/services/notifications/x.dart',
                     'lib/core/theme/x.dart', 'assets/seed/x.json', 'docs/product/decisions/x.md',
                     'docs/AGENTS.md.txt', 'docs/about-claude.md', 'tool/test_check_pr_policy.py', 'test/lib/data/x_test.dart'):
            with self.subTest(path=path):
                self.assertEqual(self.level([path], 1), 'N0')

    def test_one_level_for_the_whole_pr(self):
        # A sensitive file raises every other file of the PR too.
        cases = [
            (['docs/a.md', 'test/a_test.dart'], 50, 'pc claude + ct codex'),
            (['docs/a.md', 'lib/presentation/screens/a.dart'], 50, 'pc claude + pc,cq,ct codex'),
            (['test/a_test.dart', 'tool/x.py'], 50, 'cq,ct codex'),
            (['docs/a.md', 'test/a_test.dart'], 51, 'pc,ct'),
            (['docs/a.md', 'test/a_test.dart'], 300, 'pc,ct'),
            (['docs/a.md', 'test/a_test.dart'], 301, 'pc,cq,ct'),
            (['test/a_test.dart', 'tool/x.py'], 300, 'cq,ct'),
            (['test/a_test.dart', 'docs/decisions/x.md'], 1, 'pc,cq,ct,sd'),
            (['docs/a.md', 'docs/decisions/x.md'], 300, 'pc,sd'),
            (['docs/a.md', 'docs/decisions/x.md'], 301, 'pc,ct,sd'),
            (['lib/presentation/screens/a.dart', 'docs/a.md'], 300, 'pc,cq,ct'),
        ]
        for paths, lines, expected in cases:
            with self.subTest(paths=paths, lines=lines):
                self.assertEqual(self.short(required(paths, lines)), expected)

    def test_growing_or_touching_a_zone_never_drops_a_profile(self):
        for paths in itertools.combinations(self.PLAIN.values(), 2):
            small = required(list(paths), 51)
            self.assertLessEqual(required(list(paths), 1), small)
            for more in (required(list(paths), 301), required([*paths, 'AGENTS.md'], 1)):
                self.assertLessEqual(small, more)
                self.assertLessEqual(more, required([*paths, 'AGENTS.md'], 301))

    def test_required_for_with_lines(self):
        listing = files('tool/stt_lab/x.py')
        self.addCleanup(os.unlink, listing)
        code, out, err = self.run_main(['--required-for', listing, '--lines', '300', '--short'])
        self.assertEqual((code, out.strip()), (0, 'cq,ct'))
        self.assertIn('Review level N1 (small, 300 changed lines; no sensitive zone)', err)
        _, out, err = self.run_main(['--required-for', listing, '--lines', '301', '--short'])
        self.assertEqual(out.strip(), 'cq,ct,sd')
        self.assertIn('Review level N2', err)
        # No size, or a size that is not a whole number: large.
        for args in ([], ['--lines', ''], ['--lines', '12 lines'], ['--lines=-5'], ['--lines', '1.5']):
            with self.subTest(args=args):
                _, out, err = self.run_main(['--required-for', listing, '--short', *args])
                self.assertEqual(out.strip(), 'cq,ct,sd')
                self.assertIn('unknown size, counted as large', err)

    def event(self, content):
        path = files(content if isinstance(content, str) else json.dumps(content))
        self.addCleanup(os.unlink, path)
        return path

    def test_the_check_reads_the_size_from_the_github_event(self):
        # As in review-report.yml: a small test PR needs one profile.
        body = table(only(claude_rows(), ['Correctness/tests'])
                     + only(codex_rows(['0,0,0'] * 3), ['Correctness/tests']))
        listing = files('test/a_test.dart')
        self.addCleanup(os.unlink, listing)
        args = ['--head-sha', HEAD, '--body-env', 'X_BODY', '--changed-files', listing]
        for additions, deletions, expected in ((200, 100, 0), (51, 0, 0), (0, 0, 1), (200, 101, 1), (0, 301, 1)):
            event = self.event({'pull_request': {'additions': additions, 'deletions': deletions}})
            with self.subTest(size=(additions, deletions)), mock.patch.dict(
                    os.environ, {'X_BODY': body, 'GITHUB_EVENT_PATH': event}):
                code, out, err = self.run_main(args)
                self.assertEqual(code, expected, out)
                self.assertIn(f'{additions + deletions} changed lines', err)
                if expected:
                    self.assertIn('missing row: Code quality (Claude)', out)
                # --lines wins over the event.
                self.assertEqual(self.run_main([*args, '--lines', '51'])[0], 0)
                self.assertEqual(self.run_main([*args, '--lines', ''])[0], 1)
        with mock.patch.dict(os.environ, {'X_BODY': body}):  # no event
            self.assertEqual(self.run_main(args)[0], 1)

    def test_an_event_without_both_counts_gives_no_size(self):
        good = {'additions': 1, 'deletions': 2}
        self.assertEqual(gate.event_lines(self.event({'pull_request': good})), 3)
        broken = ['', 'not json', [], {}, {'pull_request': None}, {'pull_request': {'additions': 1}},
                  {'pull_request': {**good, 'deletions': None}}, {'pull_request': {**good, 'additions': '1'}},
                  {'pull_request': {**good, 'additions': True}}, {'pull_request': {**good, 'deletions': -2}}]
        for content in broken:
            with self.subTest(content=content):
                self.assertIsNone(gate.event_lines(self.event(content)))
        for source in (None, '', '/nonexistent/event.json'):
            self.assertIsNone(gate.event_lines(source))

    def test_no_level_without_files_or_matrix(self):
        self.assertIn('no list of changed files: all five', gate.describe_level(None, 1))
        with mock.patch.object(gate, 'matrix_state', return_value=(None, 'broken')):
            self.assertIn('matrix is unusable: all five', gate.describe_level(['docs/a.md'], 1))
            self.assertEqual(gate.review_steps(['docs/a.md'], 1), gate.FULL_REVIEW)


class AiProfileTest(ReviewLevelHelpers):
    """Thomas, plan of 12 December 2026: a fifth profile for what AI agents read."""

    AI_PATHS = ['.codex/agents/x.toml', '.claude/settings.json', '.claude/skills/x/SKILL.md',
                '.agents/skills/x/SKILL.md', 'AGENTS.md', 'CLAUDE.md', 'packages/a/AGENTS.md',
                'lib/CLAUDE.md', 'AGENTS.override.md', 'CLAUDE.local.md', 'docs/pr-validation.md', 'tool/review-matrix.toml', 'tool/codex-review.sh',
                '.mcp.json', 'packages/a/.mcp.json']

    def test_an_ai_path_adds_the_profile_on_both_engines_at_every_level(self):
        for path in self.AI_PATHS:
            for written in (path, '/' + path, path.upper(), path.replace('/', '\\'), f' {path} '):
                for level in gate.LEVELS:
                    with self.subTest(path=written, level=level):
                        self.assertLessEqual(gate.AI_REVIEWERS, gate.reviewers_for_path(written, level))

    def test_an_ai_path_is_sensitive_even_if_the_zones_do_not_list_it(self):
        matrix = dataclasses.replace(gate.default_matrix(), sensitive=NO_ZONE)
        for path in self.AI_PATHS:
            with self.subTest(path=path):
                self.assertEqual(gate.review_level([path], 1, matrix)[0], 'N3')
                self.assertEqual(gate.review_level([path], 301, matrix)[0], 'N4')

    def test_codex_needs_it_whatever_the_matrix_says(self):
        matrix = dataclasses.replace(gate.default_matrix(), ai_folders=NO_ZONE, ai_files=NO_ZONE,
                                     ai_file_names=NO_ZONE)
        for level in gate.LEVELS:
            found = gate.reviewers_for_path('.codex/agents/x.toml', level, matrix)
            self.assertLessEqual(gate.AI_REVIEWERS | both('security'), found)
            self.assertFalse(gate.AI_REVIEWERS & gate.reviewers_for_path('CLAUDE.md', level, matrix))

    def test_every_ai_entry_of_the_matrix_is_tried(self):
        matrix = gate.default_matrix()
        folded = [path.casefold() for path in self.AI_PATHS]
        for folder in matrix.ai_folders:
            self.assertTrue(any(path.startswith(folder) for path in folded), folder)
        for file in matrix.ai_files:
            self.assertIn(file, folded)
        for name in matrix.ai_file_names:
            self.assertTrue(any(path.rsplit('/', 1)[-1] == name for path in folded), name)

    @staticmethod
    def ai_folders_below_the_root(paths):
        """The paths that hold or are a .codex, .claude or .agents entry (any
        Windows name of one) below the root of the repository. The last part
        counts too: git lists a submodule or a link as one path."""
        return [path for path in paths
                if any(gate.AI_FOLDER_ALIAS.fullmatch(part.casefold()) for part in path.split('/')[1:])]

    def test_the_nested_folder_check_can_fail(self):
        self.assertEqual(
            self.ai_folders_below_the_root(['lib/.claude/x', 'packages/a/.CODEX./b/c', 'tool/agents~1/x',
                                            'packages/.claude', '.claude/x', '.codex', 'docs/a.claude/x',
                                            'lib/claude/x', 'lib/x.codex']),
            ['lib/.claude/x', 'packages/a/.CODEX./b/c', 'tool/agents~1/x', 'packages/.claude'])

    def test_no_ai_folder_lies_below_the_root(self):
        # The matrix lists .codex/, .claude/ and .agents/ at the root only
        # (none lies deeper). A deeper one must first be added to the [ai]
        # table, or it would not need the AI profile. The whole repository is
        # listed, from its root, with paths from the root.
        root = Path(gate.__file__).resolve().parent.parent
        tracked = subprocess.run(['git', '-C', str(root), 'ls-files', '-z', '--full-name'],
                                 capture_output=True, text=True, check=True).stdout.split('\0')
        self.assertIn('tool/check_review_report.py', tracked)
        self.assertEqual(self.ai_folders_below_the_root(tracked), [],
                         'a deliberate tripwire: decide how the matrix covers these folders, '
                         'then change tool/review-matrix.toml, its script and this test together')

    def test_the_windows_names_of_an_ai_path_count_too(self):
        # As CODEX_NAME in the launcher, which refuses such a pass without ai.
        for path in ('.codex./config.toml', '.CODEX /x', 'CODEX~1/agents/x.toml', '.codex.', '.claude./settings.json',
                     'CLAUDE~2/x', '.agents /skills/x', 'agents~1\\x', 'AGENTS.md.', 'lib/CLAUDE.md .'):
            with self.subTest(path=path):
                self.assertEqual(gate.review_level([path], 1, gate.default_matrix())[0], 'N3')
                self.assertLessEqual(gate.AI_REVIEWERS, required([path], 1))
        for path in ('.codex./config.toml', 'codex~1/x', '.codex. '):
            self.assertLessEqual(both('security', 'ai'), required([path], 1))

    def test_the_other_paths_never_need_it(self):
        others = [*self.PLAIN.values(), 'docs/decisions/x.md', '.github/workflows/x.yml', 'lib/main.dart',
                  'tool/check_review_report.py', 'docs/about-claude.md', 'AGENTS.md.bak', '.codexrc', '.codex-x/a',
                  'docs/pr-validation.md.bak', 'tool/review-matrix.toml.old', 'tool/codex-review.sh.txt',
                  'docs/.claude.md', 'codex~x/a', 'x/codex~1/a']
        for path in others:
            for level in gate.LEVELS:
                with self.subTest(path=path, level=level):
                    self.assertFalse(gate.AI_REVIEWERS & gate.reviewers_for_path(path, level))

    def test_one_ai_path_is_enough_for_the_whole_pr(self):
        cases = [
            (['AGENTS.md'], 1, 'pc,sd,ai'),
            (['docs/a.md', 'lib/CLAUDE.md'], 301, 'pc,ct,sd,ai'),
            (['docs/pr-validation.md'], 1, 'pc,sd,ai'),
            (['tool/codex-review.sh'], 1, 'pc,cq,ct,sd,ai'),
            (['test/a_test.dart', '.claude/settings.json'], 1, 'pc,cq,ct,sd,ai'),
        ]
        for paths, lines, expected in cases:
            with self.subTest(paths=paths):
                self.assertEqual(self.short(required(paths, lines)), expected)

    def test_the_check_wants_both_rows(self):
        wanted = ['Product/contract', 'Security/delivery', 'AI instructions/configuration']
        body = table(only(claude_rows(first=('0,0,0',) * 4), wanted) + only(codex_rows(['0,0,0'] * 3), wanted))
        listing = files('AGENTS.md')
        self.addCleanup(os.unlink, listing)
        args = ['--head-sha', HEAD, '--body-env', 'X_BODY', '--changed-files', listing, '--lines', '4']
        with mock.patch.dict(os.environ, {'X_BODY': body}):
            self.assertEqual(self.run_main(args)[0], 0)
        body = '\n'.join(line for line in body.split('\n') if 'configuration (Codex)' not in line)
        with mock.patch.dict(os.environ, {'X_BODY': body}):
            code, out, _ = self.run_main(args)
        self.assertEqual(code, 1)
        self.assertIn('missing row: AI instructions/configuration (Codex)', out)

    def test_the_short_name_goes_to_the_launcher(self):
        listing = files('AGENTS.md')
        self.addCleanup(os.unlink, listing)
        self.assertEqual(self.run_main(['--required-for', listing, '--lines', '4', '--short'])[1].strip(), 'pc,sd,ai')
        launcher = Path(gate.__file__).with_name('codex-review.sh').read_text(encoding='utf-8')
        self.assertIn(f'SELECTED="{",".join(gate.SHORT_NAMES.values())}"', launcher)


class EscalationTest(ReviewLevelHelpers):
    """Thomas, 12 December 2026: each pass with a Blocker raises the PR."""

    def ladder(self, paths, lines):
        return [(level, self.short(needed)) for level, needed in gate.review_steps(paths, lines)]

    def test_each_step_adds_a_reviewer_up_to_the_four_profiles(self):
        plain = self.PLAIN
        expected = {
            'docs': [('N0', 'pc claude'), ('N1', 'pc'), ('N3', 'pc,sd'), ('N4', 'pc,ct,sd'), ('N5', 'pc,cq,ct,sd')],
            'tests': [('N0', 'ct codex'), ('N1', 'ct'), ('N2', 'cq,ct'), ('N3', 'cq,ct,sd'), ('N4', 'pc,cq,ct,sd')],
            'tools': [('N0', 'cq,ct codex'), ('N1', 'cq,ct'), ('N2', 'cq,ct,sd'), ('N3', 'pc,cq,ct,sd')],
            'app': [('N0', 'pc,cq,ct codex'), ('N1', 'pc,cq,ct'), ('N2', 'pc,cq,ct,sd')],
        }
        for kind, ladder in expected.items():
            with self.subTest(kind=kind):
                self.assertEqual(self.ladder([plain[kind]], 1), ladder)
        # From a higher start: docs go from N1 straight to N3, N2 adds nothing.
        self.assertEqual(self.ladder([plain['docs']], 51), expected['docs'][1:])
        self.assertEqual(self.ladder([plain['docs']], 301), [('N2', 'pc'), *expected['docs'][2:]])
        self.assertEqual(self.ladder(['docs/decisions/x.md'], 1), expected['docs'][2:])
        self.assertEqual(self.ladder(['lib/main.dart'], 301), [('N4', 'pc,cq,ct,sd')])

    def test_every_mix_climbs_to_the_top_without_losing_anyone(self):
        paths = [*self.PLAIN.values(), 'docs/decisions/x.md', '.codex/config.toml']
        for size in range(1, len(paths) + 1):
            for mix in itertools.combinations(paths, size):
                for lines in (None, 1, 51, 301):
                    with self.subTest(mix=mix, lines=lines):
                        found = [needed for _, needed in gate.review_steps(list(mix), lines)]
                        self.assertTrue(all(a < b for a, b in itertools.pairwise(found)))
                        self.assertEqual(found[-1], gate.ALL_REVIEWERS if '.codex/config.toml' in mix
                                         else gate.TOP_REVIEWERS)

    def test_steps_stop_at_the_top(self):
        ladder = gate.review_steps(['docs/a.md'], 1)
        self.assertEqual([gate.step_after(ladder, n)[0] for n in range(7)],
                         ['N0', 'N1', 'N3', 'N4', 'N5', 'N5', 'N5'])
        self.assertEqual(gate.step_after(gate.FULL_REVIEW, 3), gate.FULL_REVIEW[0])

    def check(self, rows, passes, paths=('docs/a.md',), lines=1):
        """Check a table of exactly these rows ({label: cells})."""
        header = '| Reviewer | ' + ' | '.join(f'P{n} ({sha})' for n, sha in enumerate(passes, 1)) + ' |'
        body = [header, '|---' * (len(passes) + 1) + '|']
        body += [f'| {label} | {" | ".join(cells)} |' for label, cells in rows.items()]
        return gate.check('\n'.join(body), HEAD, gate.review_steps(list(paths), lines))

    def test_one_engine_is_enough_for_a_very_small_pr(self):
        twice = [HEAD, HEAD]
        claude = {'Product/contract (Claude)': ['0,0,1', '0,0,0']}
        report = self.check(claude, twice)
        self.assertEqual((report.errors, report.level), ([], 'N0'))
        codex = {'Correctness/tests (Codex)': ['0,0,0', '0,0,0']}
        self.assertEqual(self.check(codex, twice, ['test/a_test.dart']).errors, [])
        self.assertEqual(self.check({**claude, **codex}, twice, ['docs/a.md', 'test/a_test.dart']).errors, [])
        # The other engine does not replace the one required.
        other = {'Product/contract (Codex)': ['0,0,0', '0,0,0']}
        self.assertEqual(self.check(other, twice).errors, ['missing row: Product/contract (Claude)'])
        # From 51 lines, or in a sensitive zone, both engines again.
        self.assertEqual(self.check(claude, twice, lines=51).errors, ['missing row: Product/contract (Codex)'])
        self.assertIn('missing row: Product/contract (Codex)',
                      self.check(claude, twice, ['docs/decisions/x.md']).errors)

    def test_a_single_engine_still_needs_two_clean_passes(self):
        rows = {'Correctness/tests (Codex)': ['0,0,0', '-']}
        self.assertTrue(any('Codex did not run' in e
                            for e in self.check(rows, [HEAD, HEAD], ['test/a_test.dart']).errors))
        rows = {'Correctness/tests (Codex)': ['0,0,0']}
        self.assertTrue(any('only one pass' in e for e in self.check(rows, [HEAD], ['test/a_test.dart']).errors))
        rows = {'Product/contract (Claude)': ['0,1,0', '0,0,0']}
        self.assertTrue(self.check(rows, [HEAD, HEAD]).errors)

    def test_a_blocker_requires_the_next_reviewers(self):
        passes = [OLD, HEAD, HEAD]
        rows = {'Product/contract (Claude)': ['1,0,0', '0,0,0', '0,0,0']}
        self.assertEqual(self.check(rows, passes).errors,
                         ['missing row: Product/contract (Codex) (level N1 after 1 pass(es) with a Blocker)'])
        rows['Product/contract (Codex)'] = ['n/a', '0,0,0', '0,0,0']
        report = self.check(rows, passes)
        self.assertEqual((report.errors, report.level), ([], 'N1'))
        # The reviewer added by the Blocker reads the last two passes.
        rows['Product/contract (Codex)'] = ['n/a', 'n/a', '0,0,0']
        self.assertTrue(any('"n/a"' in e for e in self.check(rows, passes).errors))

    def test_an_important_finding_does_not_raise(self):
        rows = {'Product/contract (Claude)': ['0,3,0', '0,0,0', '0,0,0']}
        self.assertEqual(self.check(rows, [OLD, HEAD, HEAD]).errors, [])

    def test_escalation_counts_passes_not_blockers(self):
        # Three Blockers on both engines in one pass: one step, N1 to N3 for docs.
        rows = {'Product/contract (Claude)': ['2,0,0', '0,0,0', '0,0,0'],
                'Product/contract (Codex)': ['1,0,0', '0,0,0', '0,0,0']}
        report = self.check(rows, [OLD, HEAD, HEAD], lines=51)
        self.assertEqual(report.level, 'N3')
        self.assertEqual(len(report.errors), 2)
        self.assertTrue(all('Security/delivery' in e for e in report.errors))

    def test_repeated_escalation(self):
        rows = {'Product/contract (Claude)': ['1,0,0', '0,0,0', '0,0,0', '0,0,0', '0,0,0'],
                'Product/contract (Codex)': ['n/a', '**1,0,0**', '0,1,0', '0,0,0', '0,0,0']}
        passes = [OLD, 'c' * 40, 'd' * 40, HEAD, HEAD]
        report = self.check(rows, passes)
        self.assertEqual(report.level, 'N3')
        self.assertTrue(any('after 2 pass(es)' in e for e in report.errors))
        for engine in ('Claude', 'Codex'):
            rows[f'Security/delivery ({engine})'] = ['n/a', 'n/a', '0,0,0', '0,0,0', '0,0,0']
        self.assertEqual(self.check(rows, passes).errors, [])

    def test_a_blocker_in_a_row_not_required_raises_too(self):
        rows = {'Product/contract (Claude)': ['0,0,0', '0,0,0', '0,0,0'],
                'Code quality (Claude)': ['1,0,0', '0,0,0', '0,0,0']}
        self.assertEqual(self.check(rows, [OLD, HEAD, HEAD]).level, 'N1')

    def test_a_blocker_on_the_last_pass_is_reported_as_such(self):
        rows = {'Product/contract (Claude)': ['0,0,0', '1,0,0']}
        found = self.check(rows, [HEAD, HEAD]).errors
        self.assertEqual(len(found), 1)
        self.assertIn('1 Blocker(s)', found[0])

    def test_required_for_after_blockers(self):
        listing = files('docs/a.md')
        self.addCleanup(os.unlink, listing)
        args = ['--required-for', listing, '--lines', '50']
        code, out, err = self.run_main(args)
        self.assertEqual((code, out.splitlines()), (0, ['Product/contract (Claude)']))
        self.assertIn('Review level N0 (very small, 50 changed lines; no sensitive zone)', err)
        # No Codex profile: nothing for the launcher on stdout.
        code, out, err = self.run_main([*args, '--short'])
        self.assertEqual((code, out), (0, ''))
        self.assertIn('Codex is not required', err)
        for passes, expected in (('0', ''), ('1', 'pc'), ('2', 'pc,sd'), ('4', 'pc,cq,ct,sd'), ('10', 'pc,cq,ct,sd')):
            with self.subTest(passes=passes):
                _, out, err = self.run_main([*args, '--blocker-passes', passes, '--short'])
                self.assertEqual(out.strip(), expected)
                self.assertEqual('Raised by escalation' in err, passes != '0')

    def test_blocker_passes_is_a_number_for_required_for(self):
        listing = files('docs/a.md')
        self.addCleanup(os.unlink, listing)
        wrong = [['--required-for', listing, '--blocker-passes', value] for value in ('', 'one', '1.5')]
        wrong.append(['--head-sha', HEAD, '--body-env', 'X_BODY', '--blocker-passes', '1'])
        for args in wrong:
            with self.subTest(args=args):
                with self.assertRaises(SystemExit) as stop:
                    self.run_main(args)
                self.assertEqual(stop.exception.code, 2)

    def test_the_check_counts_the_blockers_of_the_table(self):
        # As in review-report.yml, on a very small docs PR.
        listing = files('docs/a.md')
        self.addCleanup(os.unlink, listing)
        event = files(json.dumps({'pull_request': {'additions': 30, 'deletions': 20}}))
        self.addCleanup(os.unlink, event)
        header = f'| Reviewer | P1 ({OLD}) | P2 ({HEAD}) | P3 ({HEAD}) |\n|---|---|---|---|\n'
        args = ['--head-sha', HEAD, '--body-env', 'X_BODY', '--changed-files', listing]
        for first, expected, level in (('0,1,0', 0, 'N0'), ('1,0,0', 1, 'N1')):
            body = header + f'| Product/contract (Claude) | {first} | 0,0,0 | 0,0,0 |'
            with self.subTest(first=first), mock.patch.dict(
                    os.environ, {'X_BODY': body, 'GITHUB_EVENT_PATH': event}):
                code, out, _ = self.run_main(args)
                self.assertEqual(code, expected, out)
                self.assertIn(f'level {level}', out)


if __name__ == '__main__':
    unittest.main()
