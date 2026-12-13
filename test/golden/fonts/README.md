# Fonts of the golden captures

The app draws its text with `google_fonts`, which downloads each font on
first use. The golden tests (`test/golden/`, see
[the writing guide §5.1](../../../docs/tests/writing-tests.md#51-golden-layer-testgolden))
read the same files from here instead, by the file name `google_fonts` looks
for in the app's assets, and never download. They are not shipped with the
app: shipping the interface fonts is batch V1-07 (behaviours OFF-06, OFF-07).

Each file is the one `google_fonts` 6.3.3 downloads from fonts.gstatic.com
for the weights the app uses (the list of the flow tests' font requests on
13 December 2026):

- Figtree: Regular, Medium, SemiBold, Bold, ExtraBold
- Space Grotesk: Regular, SemiBold, Bold
- Space Mono: Regular, Bold
- DM Serif Display: Regular
- Noto Sans KR: Medium, SemiBold, Bold
- Noto Serif KR: SemiBold

The four Korean files are cut down with fontTools (`pyftsubset` options
`--layout-features='*' --name-IDs='*' --name-languages='*'
--notdef-outline`) to: Basic Latin, Latin-1 and Latin Extended-A
(U+0020–U+017F), general punctuation (U+2010–U+2026), CJK punctuation
(U+3000–U+3003), the Hangul Jamo (U+1100–U+11FF, U+3130–U+318F), the 2,350
Hangul syllables of KS X 1001, every other syllable found in `assets/`, `lib/`
and `test/` on 13 December 2026, and 日本語 (the Japanese name in the language
picker). The full files weigh 6 to 14 MB each. A character outside this set
shows as a box in a capture: add it to the subset and say so in the PR.

Under the OFL these four subsets are Modified Versions. They keep their
original names (Noto Sans KR, Noto Serif KR), which do not use the Reserved
Font Name 'Source', and their copyright and licence notices; they are used
by the tests only and do not ship with the app.

A missing font fails the capture: `GoldenCamera.shot` checks that no font
was requested from the network.

All these fonts are under the SIL Open Font License 1.1: see
[OFL.txt](OFL.txt).
