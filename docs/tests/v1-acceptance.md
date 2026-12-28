# V1 acceptance on a phone

Results of the V1 behaviours that neither a host test nor the Android emulator
can prove. This sheet starts ticket
[V1-20](../plans/2026-11-29-offline-v1.md#v1-20-run-the-physical-acceptance-test-of-the-offline-core);
its full acceptance test may add behaviours here. The emulator proves
HF-23, HF-24 and REM-14 to REM-16.

A row with an `OK` result is a proof: the behaviour's row in the
[catalogue](behaviours.md) cites it as `` `docs/tests/v1-acceptance#ID` ``.
`tool/check-behaviours.ps1` refuses the citation unless the row holds all of:

- **Action and expected result**: both, separated by one `→`, precise enough to redo the test;
- **Result**: `OK` (`KO` when it failed, `to do` before the test);
- **Date**: the day of the test, `YYYY-MM-DD`;
- **Device**: the phone, a comma, its Android version (`Galaxy S22, Android 15`), then after another comma the accessory used, with the word `keyboard` for TYPE-12 (`Gboard Korean keyboard`), `headset` or `car` for HF-25 (`Sony WH-1000XM5 headset`);
- **Commit**: the full id (40 characters) of the commit of `main` the tested app was built from.

One row per behaviour, starting in the first column, with no vertical bar
inside a cell, no comment and no code block in this file: the check refuses
anything else. A new test of the same behaviour replaces its row; the
history of this file keeps the old result. A `KO` row says nothing more here:
open a ticket for the defect, and if the catalogue cited the row, remove the
citation in the same PR: a behaviour proved only here goes back to 📵 with a new
"downgraded: <reason>". The check reads what is written; it cannot know
that the test took place, so only the person who held the phone gives the
result.

| ID | Action and expected result | Result | Date | Device | Commit |
|---|---|---|---|---|---|
| TYPE-12 | Write mode, Korean answer: type it with the phone's Korean keyboard → the syllables compose in the field and the right answer is accepted | to do |  |  |  |
| VOICE-15 | Voice mode, microphone allowed: say the right answer aloud → it is recognised and counted right | to do |  |  |  |
| VOICE-22 | Korean added to Google voice typing only, System voice engine, "Stay offline" chosen, once with Wi-Fi on and once with no network, on Android 13 or later, the app force-stopped and `adb logcat -c` run before each: say the right answer aloud → it is counted right, and `adb logcat` shows `offline engine for ko-KR: GOOGLE` and no `NetworkSpeechRecognizer` line | to do |  |  |  |
| HF-25 | Hands-free session with a Bluetooth headset or a car: listen, then answer aloud → the questions play in the headset and an answer said into its microphone is recognised | to do |  |  |  |
