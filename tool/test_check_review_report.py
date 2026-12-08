"""Tests for tool/check_review_report.py, the review table gate of every PR."""

import io
import os
from contextlib import redirect_stdout
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))

import check_review_report as gate  # noqa: E402

HEAD = 'a' * 40
OLD = 'b' * 40


def table(rows, passes=None):
    """A review table; clean Codex rows are added when the rows name none."""
    passes = passes or [('P1', OLD[:7]), ('P2', HEAD[:7]), ('P3', HEAD[:7])]
    if not any('(Codex)' in label for label, _ in rows):
        rows = list(rows) + codex_rows(['0,0,0'] * len(passes))
    header = '| Relecteur | ' + ' | '.join(f'{p} ({sha})' for p, sha in passes) + ' |'
    separator = '|---' * (len(passes) + 1) + '|'
    lines = [header, separator]
    for label, cells in rows:
        lines.append(f'| {label} | ' + ' | '.join(cells) + ' |')
    return '\n'.join(lines)


LABELS = ['Produit/contrat', 'Qualité code', 'Correction/tests', 'Sécurité/livraison']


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
        body = '## Revue\n\n' + table(claude_rows()) + '\n\nSuite du texte.'
        self.assertEqual(errors(body), [])

    def test_missing_table_fails(self):
        self.assertIn('no review table', errors('## Résumé\n\nRien.')[0])

    def test_empty_body_fails(self):
        self.assertIn('no review table', errors('')[0])

    def test_table_without_outer_pipes_is_not_found_and_says_why(self):
        rows = table(claude_rows()).splitlines()
        bare = '\n'.join(line.strip('|').strip() for line in rows)
        message = errors(bare)[0]
        self.assertIn('no review table', message)
        self.assertIn('starting with "|"', message)

    def test_two_tables_fail(self):
        body = table(claude_rows()) + '\n\n' + table(claude_rows())
        self.assertIn('several lines hold "Relecteur"', errors(body)[0])

    def test_last_pass_on_older_commit_fails(self):
        body = table(claude_rows(), passes=[('P1', OLD[:7]), ('P2', HEAD[:7]), ('P3', OLD[:7])])
        self.assertTrue(any('run a new pass on the head commit' in e for e in errors(body)))

    def test_full_sha_in_header_is_accepted(self):
        body = table(claude_rows(), passes=[('P1', OLD), ('P2', HEAD), ('P3', HEAD)])
        self.assertEqual(errors(body), [])

    def test_backquoted_sha_is_accepted(self):
        body = table(claude_rows(), passes=[('P1', f'`{OLD[:7]}`'), ('P2', f'`{HEAD[:7]}`'), ('P3', f'`{HEAD[:7]}`')])
        self.assertEqual(errors(body), [])

    def test_blocking_left_on_last_pass_fails(self):
        body = table(claude_rows(last=('1,0,0', '0,0,0', '0,0,0', '0,0,0')))
        self.assertTrue(any('1 Bloquant(s) and 0 Important(s)' in e for e in errors(body)))

    def test_important_left_on_last_pass_fails(self):
        body = table(claude_rows(last=('0,0,0', '0,2,0', '0,0,0', '0,0,0')))
        self.assertTrue(any('0 Bloquant(s) and 2 Important(s)' in e for e in errors(body)))

    def test_comments_alone_on_last_pass_pass(self):
        body = table(claude_rows(last=('0,0,4', '0,0,2', '0,0,0', '0,0,9')))
        self.assertEqual(errors(body), [])

    def test_missing_profile_row_fails(self):
        body = table(claude_rows()[:3])
        self.assertIn('missing row: Sécurité/livraison (Claude)', errors(body))

    def test_codex_rows_need_all_four_profiles(self):
        rows = claude_rows() + [('Produit/contrat (Codex)', ['0,0,0'] * 3)]
        found = errors(table(rows))
        self.assertIn('missing row: Qualité code (Codex)', found)
        self.assertIn('missing row: Correction/tests (Codex)', found)

    def test_codex_and_claude_rows_pass_when_all_clean(self):
        codex = [(label.replace('Claude', 'Codex'), cells) for label, cells in claude_rows()]
        self.assertEqual(errors(table(claude_rows() + codex)), [])

    def test_claude_only_table_fails(self):
        # The table allowed before 8 December: four Claude rows, no Codex row.
        header = '| Relecteur | P1 (' + OLD[:7] + ') | P2 (' + HEAD[:7] + ') | P3 (' + HEAD[:7] + ') |'
        lines = [header, '|---|---|---|---|'] + [f'| {label} | {" | ".join(cells)} |' for label, cells in claude_rows()]
        found = errors('\n'.join(lines))
        for label in LABELS:
            self.assertIn(f'missing row: {label} (Codex)', found)

    def test_claude_rows_are_always_required(self):
        codex = [(label.replace('Claude', 'Codex'), cells) for label, cells in claude_rows()]
        self.assertIn('missing row: Produit/contrat (Claude)', errors(table(codex)))

    def test_row_without_engine_fails(self):
        rows = claude_rows()
        rows[0] = ('Produit/contrat', rows[0][1])
        self.assertTrue(any('must name a profile and its engine' in e for e in errors(table(rows))))

    def test_unknown_row_fails(self):
        rows = claude_rows() + [('Performance (Claude)', ['0,0,0'] * 3)]
        self.assertTrue(any('row "Performance (Claude)"' in e for e in errors(table(rows))))

    def test_duplicate_row_fails(self):
        rows = claude_rows() + [claude_rows()[0]]
        self.assertTrue(any('appears twice' in e for e in errors(table(rows))))

    def test_bad_cell_fails(self):
        body = table(claude_rows(last=('PROPRE', '0,0,0', '0,0,0', '0,0,0')))
        self.assertTrue(any('"PROPRE" must read X,Y,Z' in e for e in errors(body)))

    def test_cell_with_spaces_is_accepted(self):
        body = table(claude_rows(last=('0, 0, 1', '0,0,0', '0,0,0', '0,0,0')))
        self.assertEqual(errors(body), [])

    def test_claude_rows_never_take_a_dash(self):
        first = table(claude_rows(first=('-', '0,0,0', '0,0,0', '0,0,0')))
        self.assertTrue(any('Produit/contrat (Claude), P1' in e and 'must read X,Y,Z' in e for e in errors(first)))
        last = table(claude_rows(last=('-', '0,0,0', '0,0,0', '0,0,0')))
        self.assertTrue(any('"-" must read X,Y,Z' in e for e in errors(last)))

    def test_codex_may_skip_an_early_pass(self):
        passes = [('P1', OLD[:7]), ('P2', OLD[:7]), ('P3', HEAD[:7]), ('P4', HEAD[:7])]
        claude = [(label, ['0,1,0', '0,0,0', '0,0,0', '0,0,0']) for label, _ in claude_rows()]
        codex = codex_rows(['1,0,0', '—', '0,0,0', '0,0,0'])
        self.assertEqual(errors(table(claude + codex, passes)), [])

    def test_a_pass_runs_all_codex_profiles_or_none(self):
        passes = [('P1', OLD[:7]), ('P2', OLD[:7]), ('P3', HEAD[:7]), ('P4', HEAD[:7])]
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
        body = table(claude_rows(), passes=[('Passe 1', OLD[:7]), ('P2', HEAD[:7]), ('P3', HEAD[:7])])
        self.assertTrue(any('must read "P<n> (<commit>)"' in e for e in errors(body)))

    def test_pass_numbers_must_follow(self):
        body = table(claude_rows(), passes=[('P1', OLD[:7]), ('P3', HEAD[:7]), ('P4', HEAD[:7])])
        self.assertTrue(any('P3 follows P1' in e for e in errors(body)))

    def test_eleven_passes_in_one_cycle_fail(self):
        passes = [(f'P{n}', OLD[:7]) for n in range(1, 11)] + [('P11', HEAD[:7])]
        rows = [(label, ['0,0,0'] * 11) for label, _ in claude_rows()]
        self.assertTrue(any('more than 10 passes' in e for e in errors(table(rows, passes))))

    def test_new_cycle_restarts_the_count(self):
        passes = [(f'P{n}', OLD[:7]) for n in range(1, 11)] + [('P1', HEAD[:7]), ('P2', HEAD[:7])]
        rows = [(label, ['0,0,0'] * 12) for label, _ in claude_rows()]
        self.assertEqual(errors(table(rows, passes)), [])

    def test_bold_cells_and_crlf_are_read(self):
        body = table(claude_rows(last=('**0,0,0**', '0,0,0', '0,0,0', '0,0,0'))).replace('\n', '\r\n')
        self.assertEqual(errors(body), [])

    def test_codex_must_run_on_the_last_pass(self):
        found = errors(table(claude_rows() + codex_rows(['0,1,0', '0,0,0', '-'])))
        self.assertTrue(any('(Codex), P3' in e and 'eight verdicts' in e for e in found))

    def test_codex_must_run_on_the_pass_before_the_last(self):
        found = errors(table(claude_rows() + codex_rows(['0,1,0', '-', '0,0,0'])))
        self.assertTrue(any('(Codex), P2' in e and 'eight verdicts' in e for e in found))

    def test_codex_counts_on_the_last_pass_must_be_clean(self):
        codex = codex_rows(['0,0,0', '0,0,0', '0,1,0'])
        self.assertTrue(any('(Codex)' in e and '1 Important(s)' in e for e in errors(table(claude_rows() + codex))))

    def test_one_clean_pass_after_an_unclean_one_fails(self):
        # Pass 7 unclean, pass 8 clean: not two clean passes in a row.
        body = table(claude_rows(before=('0,0,0', '0,1,0', '0,0,0', '0,0,0')))
        found = errors(body)
        self.assertTrue(any('Qualité code (Claude), P2' in e and '1 Important(s)' in e for e in found))

    def test_codex_blocking_on_the_pass_before_the_last_fails(self):
        found = errors(table(claude_rows() + codex_rows(['0,0,0', '1,0,0', '0,0,0'])))
        self.assertTrue(any('(Codex), P2' in e and '1 Bloquant(s)' in e for e in found))

    def test_codex_important_on_the_pass_before_the_last_fails(self):
        found = errors(table(claude_rows() + codex_rows(['0,0,0', '0,1,0', '0,0,0'])))
        self.assertTrue(any('(Codex), P2' in e and '1 Important(s)' in e for e in found))

    def test_bold_dash_on_the_last_pass_fails(self):
        found = errors(table(claude_rows() + codex_rows(['0,0,0', '0,0,0', '**-**'])))
        self.assertTrue(any('(Codex), P3' in e and 'eight verdicts' in e for e in found))

    def test_claude_dash_on_the_pass_before_the_last_fails(self):
        found = errors(table(claude_rows(before=('-', '0,0,0', '0,0,0', '0,0,0'))))
        self.assertTrue(any('Produit/contrat (Claude), P2' in e and 'must read X,Y,Z' in e for e in found))

    def test_reviewers_run_again_on_the_head_fails(self):
        # P2 finds an Important on the head; P3 and P4 re-run on the same commit.
        passes = [('P1', OLD[:7]), ('P2', HEAD[:7]), ('P3', HEAD[:7]), ('P4', HEAD[:7])]
        claude = [(label, ['0,1,0', '0,1,0', '0,0,0', '0,0,0']) for label, _ in claude_rows()]
        found = errors(table(claude, passes))
        self.assertTrue(any('P2' in e and 'do not run the reviewers again' in e for e in found))

    def test_finding_on_the_head_in_an_earlier_cycle_is_allowed(self):
        # A human opened cycle 2 on the same commit after a finding in cycle 1.
        passes = [('P1', HEAD[:7]), ('P1', HEAD[:7]), ('P2', HEAD[:7])]
        claude = [(label, ['0,1,0', '0,0,0', '0,0,0']) for label, _ in claude_rows()]
        self.assertEqual(errors(table(claude, passes)), [])

    def test_last_two_passes_from_p10_to_p1_fail(self):
        passes = [(f'P{n}', OLD[:7]) for n in range(1, 10)] + [('P10', HEAD[:7]), ('P1', HEAD[:7])]
        rows = [(label, ['0,0,0'] * 11) for label, _ in claude_rows()]
        self.assertTrue(any('not two passes in a row' in e for e in errors(table(rows, passes))))

    def test_a_single_pass_fails(self):
        rows = [(label, ['0,0,0']) for label, _ in claude_rows()]
        found = errors(table(rows, passes=[('P1', HEAD[:7])]))
        self.assertTrue(any('only one pass' in e for e in found))

    def test_pass_before_the_last_on_another_commit_fails(self):
        body = table(claude_rows(), passes=[('P1', OLD[:7]), ('P2', OLD[:7]), ('P3', HEAD[:7])])
        self.assertTrue(any('the pass before the last read' in e for e in errors(body)))

    def test_last_two_passes_across_two_cycles_fail(self):
        body = table(claude_rows(), passes=[('P1', OLD[:7]), ('P2', HEAD[:7]), ('P1', HEAD[:7])])
        self.assertTrue(any('not two passes in a row' in e for e in errors(body)))

    def test_example_in_a_code_fence_is_ignored(self):
        example = '```text\n' + table(claude_rows(last=('9,9,9',) * 4)) + '\n```'
        self.assertEqual(errors(example + '\n\n' + table(claude_rows())), [])
        tilde = '~~~\n' + table(claude_rows()) + '\n~~~'
        self.assertIn('no review table', errors(tilde)[0])

    def test_table_in_an_html_comment_is_ignored(self):
        self.assertIn('no review table', errors('<!--\n' + table(claude_rows()) + '\n-->')[0])

    def test_table_in_a_details_block_is_ignored(self):
        body = '<details><summary>Revue</summary>\n\n' + table(claude_rows()) + '\n\n</details>'
        self.assertIn('no review table', errors(body)[0])

    def test_table_after_any_html_tag_is_ignored(self):
        for opening, closing in (('<div>', '</div>'), ('<section>', '</section>'),
                                 ('<blockquote>', '</blockquote>'), ('<table>', '</table>'),
                                 ('<script>', '</script>'), ('<style>', '</style>'),
                                 ('<pre>', '</pre>'), ('<textarea>', '</textarea>'),
                                 ('<noscript>', '</noscript>'), ('<svg>', '</svg>'),
                                 ('Texte <x-y data-a="1">', '</x-y>')):
            with self.subTest(tag=opening):
                body = f'{opening}\n\n' + table(claude_rows()) + f'\n\n{closing}'
                message = errors(body)[0]
                self.assertIn('no review table', message)
                self.assertIn('after an HTML tag', message)

    def test_closing_another_tag_does_not_end_the_block(self):
        body = '<details><summary>x</summary>\n\n</div>\n\n' + table(claude_rows()) + '\n\n</details>'
        self.assertIn('after an HTML tag', errors(body)[0])

    def test_escaped_or_linked_closing_tag_does_not_end_the_block(self):
        for closing in ('Texte \\</details>', '[x](</details>)'):
            with self.subTest(closing=closing):
                body = ('<details><summary>Revue</summary>\n\n' + closing + '\n\n'
                        + table(claude_rows()) + '\n\n</details>')
                self.assertIn('after an HTML tag', errors(body)[0])

    def test_closing_tag_in_an_attribute_or_before_the_opening_hides_the_table(self):
        for opening in ('<details title="</details>">', '</details><details>'):
            with self.subTest(opening=opening):
                body = opening + '\n\n' + table(claude_rows()) + '\n\n</details>'
                self.assertIn('after an HTML tag', errors(body)[0])

    def test_tag_in_prose_hides_the_table(self):
        body = 'Colonnes P<n> puis P<n+1>.\n\n' + table(claude_rows())
        self.assertIn('after an HTML tag', errors(body)[0])

    def test_tag_in_inline_code_before_the_table_fails_closed(self):
        for prefix in ('Pas dans un bloc HTML (`<details>`, `P<n>`).', 'Texte \\`<details>\\`',
                       '`<details>``', 'a `x\n` <details> `y`', 'Voir <https://x.org/`> <details> `'):
            with self.subTest(prefix=prefix):
                self.assertIn('after an HTML tag', errors(prefix + '\n\n' + table(claude_rows()))[0])

    def test_tag_in_inline_code_after_the_table_is_allowed(self):
        body = table(claude_rows()) + '\n\nRègle : `<details>`, `P<n>`.'
        self.assertEqual(errors(body), [])

    def test_table_glued_to_a_quote_list_or_paragraph_fails(self):
        for prefix in ('> Revue', '- Revue', 'Revue :'):
            with self.subTest(prefix=prefix):
                self.assertIn('must follow a blank line', errors(prefix + '\n' + table(claude_rows()))[0])

    def test_autolink_before_the_table_is_not_a_tag(self):
        body = 'Voir <https://example.org/a>.\n\n' + table(claude_rows())
        self.assertEqual(errors(body), [])

    def test_html_after_the_table_is_allowed(self):
        body = table(claude_rows()) + '\n\n<details><summary>Notes</summary>\n\nx\n\n</details>'
        self.assertEqual(errors(body), [])

    def test_hidden_dirty_table_after_a_visible_clean_one_fails(self):
        dirty = table(claude_rows(last=('1,0,0', '0,0,0', '0,0,0', '0,0,0')))
        body = table(claude_rows()) + '\n\n<details>\n\n' + dirty + '\n\n</details>'
        found = errors(body)
        self.assertIn('several lines hold "Relecteur"', found[0])
        self.assertTrue(any('after an HTML tag' in e for e in found))

    def test_row_without_leading_pipe_right_after_the_table_fails(self):
        body = table(claude_rows()) + '\nQualité code (Codex) | 1,0,0 | 1,0,0 | 1,0,0'
        self.assertIn('shows as a row on GitHub', errors(body)[0])

    def test_any_line_glued_to_the_table_fails(self):
        body = table(claude_rows()) + '\nProduit/contrat (Codex) 1,0,0'
        self.assertIn('shows as a row on GitHub', errors(body)[0])

    def test_tag_split_over_lines_or_unusual_hides_the_table(self):
        for prefix in ('<details\n>\n\n', '<details\nclass="r">\n\n', '<div\n',
                       'Résumé <details\n  >\n\n', '<details title="a<b">\n\n',
                       'Notes de revue\n    <details>\n\n', 'Notes\n\t<details>\n\n',
                       '<?php\n\n', '<![CDATA[\n\n', '<!DOCTYPE x>\n\n',
                       'Texte \\<details>\n\n'):
            with self.subTest(prefix=prefix):
                self.assertIn('after an HTML tag', errors(prefix + table(claude_rows()))[0])

    def test_email_autolink_is_not_a_tag(self):
        body = 'Écrire à <a@example.org>.\n\n' + table(claude_rows())
        self.assertEqual(errors(body), [])

    def test_second_review_table_in_any_form_fails(self):
        dirty = table(claude_rows(last=('1,0,0', '0,0,0', '0,0,0', '0,0,0'))).split('\n')
        forms = {
            'quoted': '\n'.join('> ' + line for line in dirty),
            'list': '- Revue :\n\n' + '\n'.join('  ' + line for line in dirty),
            'no leading pipe': '\n'.join(line.lstrip('|') for line in dirty),
        }
        for name, second in forms.items():
            with self.subTest(form=name):
                found = errors(table(claude_rows()) + '\n\n' + second)
                self.assertIn('several lines hold "Relecteur"', found[0])

    def test_second_header_in_inline_html_fails(self):
        for header in ('<strong>Relecteur</strong>', '<b>Relecteur</b>', 'R<!-- -->electeur relecteur'):
            with self.subTest(header=header):
                second = '| ' + header + ' | P1 (abc1234) |\n|---|---|\n| Qualité code (Codex) | 1,0,0 |'
                found = errors(table(claude_rows()) + '\n\n' + second)
                self.assertTrue(any('several lines hold' in e for e in found), found)

    def test_comment_glued_before_the_header_is_not_a_table(self):
        lines = table(claude_rows()).split('\n')
        body = '<!-- ne compte pas -->' + lines[0] + '\n' + '\n'.join(lines[1:])
        self.assertIn('no review table', errors(body)[0])

    def test_html_or_comment_inside_the_table_fails(self):
        lines = table(claude_rows()).split('\n')
        for extra in ('<!-- x -->', '<br>'):
            with self.subTest(extra=extra):
                changed = lines[:3] + [lines[3] + ' ' + extra] + lines[4:]
                self.assertIn('holds HTML or a comment', errors('\n'.join(changed))[0])

    def test_lowercase_header_after_html_gets_the_html_hint(self):
        body = '<details>\n\n' + table(claude_rows()).replace('| Relecteur', '| relecteur', 1)
        self.assertIn('after an HTML tag', errors(body)[0])

    def test_text_after_a_blank_line_is_not_a_row(self):
        body = table(claude_rows()) + '\n\nNote : a | b.'
        self.assertEqual(errors(body), [])

    def test_table_under_a_list_item_is_ignored(self):
        lines = table(claude_rows()).split('\n')
        for indent in ('  ', ' '):
            with self.subTest(indent=repr(indent)):
                nested = '- Revue :\n\n' + '\n'.join(indent + line for line in lines)
                self.assertIn('no review table', errors(nested)[0])

    def test_quoted_table_is_ignored(self):
        quoted = '\n'.join('> ' + line for line in table(claude_rows()).split('\n'))
        self.assertIn('no review table', errors(quoted)[0])

    def test_indented_table_is_code_and_ignored(self):
        indented = '\n'.join('    ' + line for line in table(claude_rows()).split('\n'))
        self.assertIn('no review table', errors(indented)[0])

    def test_row_without_name_but_results_fails(self):
        rows = claude_rows() + [('', ['0,0,0', '0,0,0', '5,5,5'])]
        self.assertTrue(any('without a reviewer name' in e for e in errors(table(rows))))

    def test_decomposed_accents_are_read(self):
        import unicodedata
        body = unicodedata.normalize('NFD', table(claude_rows()))
        self.assertEqual(errors(body), [])

    def test_cycle_overflow_is_reported_once(self):
        passes = [(f'P{n}', OLD[:7]) for n in range(1, 13)] + [('P13', HEAD[:7])]
        rows = [(label, ['0,0,0'] * 13) for label, _ in claude_rows()]
        found = [e for e in errors(table(rows, passes)) if 'more than 10 passes' in e]
        self.assertEqual(len(found), 1)

    def test_comment_marker_inside_code_does_not_hide_the_table(self):
        body = '```\n<!-- not a comment\n```\n\n' + table(claude_rows())
        self.assertEqual(errors(body), [])

    def test_fence_with_a_word_does_not_close_the_block(self):
        body = '```\n```python\n' + table(claude_rows()) + '\n```'
        self.assertIn('no review table', errors(body)[0])

    def test_separator_must_match_the_header(self):
        lines = table(claude_rows()).split('\n')
        lines[1] = '|---|---|'
        self.assertIn('no review table', errors('\n'.join(lines))[0])

    def test_aliases_are_exact_names(self):
        rows = claude_rows()
        rows[1] = ('Qualite whatever (Claude)', rows[1][1])
        self.assertTrue(any('row "Qualite whatever (Claude)"' in e for e in errors(table(rows))))
        rows[1] = ('qualité  CODE (claude)', claude_rows()[1][1])
        self.assertEqual(errors(table(rows)), [])

    def test_comment_alone_on_its_line_is_allowed_before_the_table(self):
        for comment in ('<!-- claude-projects-attribution: {"github_login":"x"} -->',
                        '<!--\nnote\n-->'):
            with self.subTest(comment=comment):
                self.assertEqual(errors(comment + '\n\n' + table(claude_rows())), [])

    def test_inline_comment_or_marker_before_the_table_fails_closed(self):
        for prefix in ('The check skips `<!--` blocks.', 'Text <!-- hidden --> text.',
                       'Texte <!-- a -- <details> -->', 'Texte <!--> <details> -->'):
            with self.subTest(prefix=prefix):
                self.assertIn('no review table', errors(prefix + '\n\n' + table(claude_rows()))[0])

    def test_short_separator_is_a_table(self):
        lines = table(claude_rows()).split('\n')
        lines[1] = '|-|-|-|-|'
        self.assertEqual(errors('\n'.join(lines)), [])

    def test_backticks_with_a_backtick_after_are_not_a_fence(self):
        body = '```x``` is inline code\n\n' + table(claude_rows())
        self.assertEqual(errors(body), [])

    def test_short_profile_names_are_refused(self):
        rows = claude_rows()
        rows[1] = ('Qualité (Claude)', rows[1][1])
        self.assertTrue(any('row "Qualité (Claude)"' in e for e in errors(table(rows))))
        rows[1] = ('Qualite code (Claude)', rows[1][1])
        self.assertEqual(errors(table(rows)), [])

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


if __name__ == '__main__':
    unittest.main()
