import 'package:flutter_test/flutter_test.dart';
import 'helpers/steps.dart';
import 'helpers/test_helpers.dart';

// Navigation net for the V0 bottom-nav tabs, the retained setup route,
// the Profile nav tiles, and a list → detail tap. Each maintained scenario
// checks that its destination renders its own screen.
//
// Assertions use screen-root keys (WidgetKeys.screen*), never localized text, so
// a copy/locale change can't break them — only an actual routing regression can.
// Every destination lives inside the shell, so the bottom nav stays visible and
// each test returns to a known screen via a tab tap (no fragile back-presses).

const _navList = 'E2E Nav Test List';

void main() {
  // Each bottom-nav tab opens its corresponding screen.
  isolatedPatrolTest(
    'Navigation — bottom-nav tabs open Home, Lists, Path, Pond, Profile',
    timeout: const Timeout(Duration(minutes: 3)),
    config: kFastSettle,
    ($) async {
      final app = Steps($);
      addTearDown(
        () => cleanupAfterTest($),
      ); // leave a clean slate (even on failure)

      await app.given.appOpen();
      await app.given.aCleanSlate();
      await app.then.onScreen(Screen.home);

      await app.when.tapsNavTab(NavTab.lists);
      await app.then.onScreen(Screen.lists);

      await app.when.tapsNavTab(NavTab.path);
      await app.then.onScreen(Screen.path);

      await app.when.tapsNavTab(NavTab.pond);
      await app.then.onScreen(Screen.pond);

      await app.when.tapsNavTab(NavTab.profile);
      await app.then.onScreen(Screen.profile);

      await app.when.tapsNavTab(NavTab.home);
      await app.then.onScreen(Screen.home);
    },
  );

  // The retained setup route opens the Start-a-session screen.
  isolatedPatrolTest(
    'Navigation — setup route opens Start-a-session',
    timeout: const Timeout(Duration(minutes: 3)),
    config: kFastSettle,
    ($) async {
      final app = Steps($);
      addTearDown(
        () => cleanupAfterTest($),
      ); // leave a clean slate (even on failure)

      await app.given.appOpen();
      await app.given.aCleanSlate();
      await app.when.opensStartASession();
      await app.then.onScreen(Screen.startSession);

      await app.when.tapsNavTab(NavTab.home);
      await app.then.onScreen(Screen.home);
    },
  );

  // The rows of Me open My sessions, Voice and Reminders in turn.
  isolatedPatrolTest(
    'Navigation — the rows of Me open their screens',
    timeout: const Timeout(Duration(minutes: 3)),
    config: kFastSettle,
    ($) async {
      final app = Steps($);
      addTearDown(
        () => cleanupAfterTest($),
      ); // leave a clean slate (even on failure)

      await app.given.appOpen();
      await app.given.aCleanSlate();
      await app.when.tapsNavTab(NavTab.profile);
      await app.then.onScreen(Screen.profile);

      await app.when.opensProfileTile(ProfileTile.sessions);
      await app.then.onScreen(Screen.sessions);
      await app.when.tapsNavTab(NavTab.profile);
      await app.then.onScreen(Screen.profile);

      await app.when.opensProfileTile(ProfileTile.voice);
      await app.then.onScreen(Screen.voice);
      await app.when.tapsNavTab(NavTab.profile);
      await app.then.onScreen(Screen.profile);

      await app.when.opensProfileTile(ProfileTile.notifications);
      await app.then.onScreen(Screen.notifications);

      await app.when.tapsNavTab(NavTab.home);
      await app.then.onScreen(Screen.home);
    },
  );

  // Tapping a list on the Lists screen opens its detail screen.
  isolatedPatrolTest(
    'Navigation — tapping a list opens its detail',
    timeout: const Timeout(Duration(minutes: 3)),
    config: kFastSettle,
    ($) async {
      final app = Steps($);
      addTearDown(
        () => cleanupAfterTest($),
      ); // leave a clean slate (even on failure)

      await app.given.appOpen();
      await app.given.aCleanSlate();
      await app.given.aListWithOneWord(
        name: _navList,
        french: 'bonjour',
        korean: '안녕',
      );

      await app.when.tapsNavTab(NavTab.lists);
      await app.then.onScreen(Screen.lists);

      await app.when.opensList(_navList);
      await app.then.onScreen(Screen.listDetail);

      await app.when.tapsNavTab(NavTab.home);
      await app.then.onScreen(Screen.home);
    },
  );
}
