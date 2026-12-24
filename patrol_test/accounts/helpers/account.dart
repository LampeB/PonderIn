import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:ponderin/core/config/app_config.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/main.dart' as app;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/reset_app.dart';
import '../../helpers/steps.dart';
import 'scenario_account.dart';

// Outside V1: the app has no account (AppConfig.accountsEnabled is false), so
// these helpers and the scenarios of this folder wait for V2.

late ScenarioAccount _account;
String get kTestEmail => _account.email;
String get kTestPassword => _account.password;
String get kTestUsername => _account.username;

/// The `prepare` of a scenario with an account: selects its own account, then
/// resets the app on the phone (refused without TEST_MODE) and the account.
Future<void> Function() accountOf(String scenarioId) => () async {
  _account = accountForScenario(
    scenarioId,
    const String.fromEnvironment('TEST_ACCOUNTS_JSON'),
  );
  await resetLocalData();
  await _resetServerAccount(_account);
};

/// Runs before app.main(), so no sync or provider can repopulate cleared data.
/// Only the server-side administrator allowlist authorizes the destructive RPC.
Future<void> _resetServerAccount(ScenarioAccount account) async {
  final email = account.email;
  final password = account.password;
  if (const String.fromEnvironment('TEST_SESSION').isNotEmpty ||
      email.isEmpty ||
      password.isEmpty) {
    throw StateError(
      'E2E reset requires dedicated credentials and no shared TEST_SESSION.',
    );
  }
  final client = SupabaseClient(
    AppConfig.supabaseUrl,
    AppConfig.supabaseAnonKey,
  );
  try {
    // A GET RPC needs a params map, even an empty one (postgrest throws
    // ArgumentError on null before any request is sent).
    final contract = await client.rpc<Object?>(
      'e2e_patrol_contract',
      params: const <String, Object?>{},
      get: true,
    );
    if (contract != 'study-catalog-v5') {
      throw StateError('Hosted Patrol schema is not ready.');
    }
    final auth = await client.auth.signInWithPassword(
      email: email,
      password: password,
    );
    if (auth.user == null ||
        auth.user!.id.toLowerCase() != account.userId ||
        auth.user!.email?.toLowerCase() != email.toLowerCase()) {
      throw StateError('E2E account identity mismatch.');
    }
    final result = await client.rpc(
      'reset_e2e_account',
      params: {'p_scenario_id': account.scenarioId},
    );
    if (result is! Map ||
        result['user_id'] != auth.user!.id ||
        result['scenario_id'] != account.scenarioId ||
        result['username'] != account.username ||
        result['baseline'] != 'empty-free-v1') {
      throw StateError('E2E server baseline was not confirmed.');
    }
  } finally {
    // Do not revoke other sessions: the app will sign in independently.
    await client.dispose();
  }
}

/// Launches the app and signs in with [kTestEmail] / [kTestPassword].
/// Handles three starting states: welcome screen, auth screen, already signed in.
Future<void> launchAndSignIn(PatrolIntegrationTester $) async {
  final welcome = find.text('J\'ai déjà un compte');
  final shell = find.byKey(ValueKey(WidgetKeys.navTab('home')));

  // Launch the app ONLY if it isn't already running. Re-calling app.main() on
  // every test leaks providers/Supabase listeners and destabilises the Patrol
  // process after ~10 tests (hang/crash). If the binding tore the tree down
  // between tests (no MaterialApp), we relaunch as before; otherwise we reuse
  // the already-running app within this scenario.
  final alreadyRunning = find.byType(MaterialApp).evaluate().isNotEmpty;
  if (!alreadyRunning) {
    unawaited(app.main());
    // Poll for welcome (signed-out) or the shell (a prior Supabase session
    // survived in this process). Polling keeps it fast when already signed in.
    final deadline = DateTime.now().add(const Duration(minutes: 5));
    while (DateTime.now().isBefore(deadline)) {
      if (welcome.evaluate().isNotEmpty || shell.evaluate().isNotEmpty) break;
      try {
        await $.pump(const Duration(milliseconds: 400));
      } catch (_) {
        break;
      }
    }
  } else {
    try {
      await $.pump(const Duration(milliseconds: 300));
    } catch (_) {}
  }

  // Sign in if we're not already in the signed-in shell.
  if (shell.evaluate().isEmpty) {
    if ($(welcome).exists) {
      await $(welcome).tap();
      await $.pump(const Duration(milliseconds: 500));
    }
    if ($(find.byKey(const Key('email_field'))).exists) {
      await $(find.byKey(const Key('email_field'))).enterText(kTestEmail);
      // Brief settle: a SmartLock/autofill overlay or a resolving Supabase
      // session check can briefly hide the password field.
      await $.pump(const Duration(seconds: 2));
      if ($(find.byKey(const Key('password_field'))).exists) {
        await $(
          find.byKey(const Key('password_field')),
        ).enterText(kTestPassword);
        await $(find.byKey(const Key('auth_submit_button'))).tap();
        // Allow time for Supabase auth + profile load. Fixed pump — NOT
        // pumpAndSettle, which hangs on home-screen providers.
        await $.pump(const Duration(seconds: 4));
        await $.pump(const Duration(milliseconds: 1000));
      }
    }
  }

  // Reset to Home so every test starts from a known screen when the app is
  // reused by steps in this scenario (the home tab lives in the shell).
  final homeTab = find.byKey(ValueKey(WidgetKeys.navTab('home')));
  if (homeTab.evaluate().isNotEmpty) {
    try {
      await $(homeTab).tap();
      await $.pump(const Duration(milliseconds: 500));
    } catch (_) {}
  }
}

extension AccountGivenSteps on GivenSteps {
  /// The user is signed in and on the Today screen.
  Future<void> signedIn() => launchAndSignIn($);
}

extension AccountWhenSteps on WhenSteps {
  /// Signs out via the Profile sign-out tile + confirmation (→ Welcome).
  Future<void> signsOut() async {
    await tapsNavTab(NavTab.profile);
    final tile = find.byKey(const ValueKey(WidgetKeys.profileSignOut));
    await $(tile).scrollTo();
    await $(tile).tap();
    await $(find.byKey(const ValueKey(WidgetKeys.signOutConfirm))).tap();
    await $.pump(const Duration(milliseconds: 800));
  }

  /// From the Welcome screen, opens the sign-in screen.
  Future<void> goesToSignIn() async {
    await $(find.text('J\'ai déjà un compte')).tap();
    await $.pump(const Duration(milliseconds: 600));
  }

  /// Signs in through the REAL email/password UI (not the injected session).
  /// Must be on the sign-in screen (see goesToSignIn).
  ///
  /// The live Supabase round-trip on the CI emulator is slow and sometimes
  /// drops the first request, so the submit is retried with growing waits
  /// instead of a single fixed pump. If sign-in already succeeded, the submit
  /// button is gone — that's treated as progress, not an error.
  Future<void> signsInWith(String email, String password) async {
    await $(find.byKey(const Key('email_field'))).enterText(email);
    await $.pump(const Duration(seconds: 1));
    await $(find.byKey(const Key('password_field'))).enterText(password);

    final home = $(find.byKey(const ValueKey(WidgetKeys.screenHome)));
    for (var attempt = 1; attempt <= 3; attempt++) {
      try {
        await $(find.byKey(const Key('auth_submit_button'))).tap();
      } catch (_) {
        // Button no longer on screen — likely mid-navigation to Home.
      }
      try {
        await home.waitUntilVisible(timeout: Duration(seconds: 20 * attempt));
        return;
      } catch (_) {
        // Still on the sign-in screen — retry with a longer wait.
      }
    }
    // Fall through: the caller's then.onScreen(...) raises the real failure.
  }

  /// On the sign-in screen, requests a password reset for [email]
  /// (forgot-password link → email → send).
  Future<void> requestsPasswordReset(String email) async {
    await $(find.byKey(const ValueKey(WidgetKeys.authForgotPassword))).tap();
    final field = find.byKey(const ValueKey(WidgetKeys.authResetEmail));
    await $(field).waitUntilVisible(timeout: const Duration(seconds: 15));
    await $(field).enterText(email);
    await $(find.byKey(const ValueKey(WidgetKeys.authResetSend))).tap();
    await $.pump(const Duration(milliseconds: 800));
  }
}

extension AccountThenSteps on ThenSteps {
  /// The password-reset request was handled — a success OR error response is
  /// shown. Delivery isn't asserted, and Supabase rate-limits resets so *success*
  /// isn't guaranteed; this proves the form → submit → response flow works.
  Future<void> passwordResetResponded() async {
    final ok = find.byKey(const ValueKey(WidgetKeys.authResetSuccess));
    final err = find.byKey(const ValueKey(WidgetKeys.authResetError));
    final deadline = DateTime.now().add(const Duration(seconds: 20));
    while (DateTime.now().isBefore(deadline)) {
      if (ok.evaluate().isNotEmpty || err.evaluate().isNotEmpty) return;
      await $.pump(const Duration(milliseconds: 200));
    }
    throw StateError('No password-reset response snackbar appeared');
  }
}
