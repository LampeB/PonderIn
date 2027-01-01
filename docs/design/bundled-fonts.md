# Bundled interface fonts (V1-07)

The app draws its text with `google_fonts`. Since V1-07 (behaviours OFF-05,
OFF-06, OFF-07) every font file it uses ships in
[`assets/google_fonts/`](../../assets/google_fonts/): `google_fonts` finds each
one by its file name (`Family-Variant.ttf`) in the app's assets and never
downloads it. `main()` calls `configureBundledFonts()`
([`lib/core/theme/bundled_fonts.dart`](../../lib/core/theme/bundled_fonts.dart)),
which:

1. turns off runtime fetching (`GoogleFonts.config.allowRuntimeFetching`): a
   weight missing from the folder is logged and drawn with the system font,
   never fetched from fonts.gstatic.com;
2. adds the fonts' licence ([OFL.txt](../../assets/google_fonts/OFL.txt)) to
   the licence page;
3. loads Noto Sans KR Medium under the name of each Latin family (Space
   Grotesk, Space Mono, DM Serif Display): Hangul written in a Latin
   style (a language name, a word the learner typed) shows with this font, not
   as boxes on a phone without a Korean system font. A failed load is logged
   and never stops the startup.

The golden captures ([writing guide §5.1](../tests/writing-tests.md#51-golden-layer-testgolden))
read the same files and the same fallback: a capture shows what the app
ships.

## Files

The Latin files are the ones `google_fonts` 6.3.3 downloads from
fonts.gstatic.com, unchanged; the two Korean files are subsets of those
downloads (see below). They cover the weights the app uses (the list of the flow tests' font requests on
13 December 2026, less Figtree and two weights of Noto Sans KR, gone with the
old style on 1 January 2027):

- Space Grotesk: Regular, SemiBold, Bold
- Space Mono: Regular, Bold
- DM Serif Display: Regular
- Noto Sans KR: Medium
- Noto Serif KR: SemiBold

`test/unit/core/theme/bundled_glyphs_test.dart` reads the character maps of
these files: every Hangul character of `assets/` and `lib/` must be in each
Korean file, and every letter of the French, English and Korean interface in
each Latin file. IPA letters of the pronunciations (ɛ, ɥ, ʁ, ʒ) are in none
of them and use the phone's font.

A new weight or family in the code must add its file here, or it shows in the
system font: `test/unit/core/theme/bundled_fonts_test.dart` lists the files
and `flows/offline_flow_test.dart` fails if a journey's font is not bundled.

The two Korean files are cut down with fontTools (`pyftsubset` options
`--layout-features='*' --name-IDs='*' --name-languages='*'
--notdef-outline`) to: Basic Latin, Latin-1 and Latin Extended-A
(U+0020–U+017F), general punctuation (U+2010–U+2026), CJK punctuation
(U+3000–U+3003), the Hangul Jamo (U+1100–U+11FF, U+3130–U+318F), the 2,350
Hangul syllables of KS X 1001, every other syllable found in `assets/`, `lib/`
and `test/` on 13 December 2026, and 日本語 (the Japanese name in the language
picker). The full files weigh 6 to 14 MB each; the two subsets weigh 3.2 MB
in all. A syllable outside this set (rare outside KS X 1001) is drawn by the
phone's system font when it has one; on a phone with no Korean font it shows
as a box. Add a missing character to the subset and say so in the PR.

Under the OFL these two subsets are Modified Versions. They keep their
original names (Noto Sans KR, Noto Serif KR), which do not use the Reserved
Font Name 'Source', and their copyright and licence notices.

All these fonts are under the SIL Open Font License 1.1: see
[OFL.txt](../../assets/google_fonts/OFL.txt).
