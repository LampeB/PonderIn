import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../providers/auth/auth_provider.dart';
import '../../providers/lists/vocabulary_provider.dart';
import '../../providers/profile/local_profile_provider.dart';
import '../../providers/profile/first_launch_provider.dart';
import '../../providers/script/script_provider.dart';
import '../../providers/settings/default_pair_provider.dart';
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../../domain/entities/app_user.dart';
import '../../widgets/opening_page.dart';
import '../../widgets/pond_card.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key, this.authTimeout, this.starting = false});

  /// With accounts (V2), falls back to the restored local session when the
  /// profile is unavailable; only an anonymous learner goes to Welcome.
  final Duration? authTimeout;

  /// The learner has just pressed « Commencer » on the first launch screen.
  final bool starting;

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  static const _kTestMode = bool.fromEnvironment('TEST_MODE');
  bool _failed = false;

  Duration get _authTimeout =>
      widget.authTimeout ??
      (_kTestMode ? const Duration(seconds: 3) : const Duration(seconds: 12));

  @override
  void initState() {
    super.initState();
    _navigate();
  }

  Future<void> _navigate() async {
    if (!ref.read(accountsEnabledProvider)) return _openLocalProfile();
    // Do not route on a timer: the destination needs a resolved auth state and,
    // for a signed-in learner, its local starter curriculum. This also keeps
    // first launch usable when the remote sync is temporarily unavailable.
    AppUser? user;
    try {
      user = await ref.read(authStateProvider.future).timeout(_authTimeout);
    } catch (_) {
      if (!mounted) return;
      // The router uses the same local session. Sending a signed-in learner to
      // Welcome would redirect back to this already-initialized splash forever.
      user = ref.read(authStateProvider.notifier).useLocalSession();
    }
    if (!mounted) return;
    // Session arrival can also precede the profile event after an anonymous
    // notifier resolved. Use that identity instead of looping through Welcome.
    user ??= ref.read(authStateProvider.notifier).useLocalSession();
    if (user != null) {
      try {
        // The starter lists belong to the local profile: seeding before it is
        // read would succeed with nothing to seed (OFF-09).
        await ref.read(localProfileProvider.future);
        if (!mounted) return;
        await _seedStarterLists();
      } catch (error) {
        return _showFailure(error);
      }
    }
    if (mounted) context.go(user != null ? '/home' : '/welcome');
  }

  /// V1, no account (V1-04): the local profile is read or created on the
  /// device. On the first launch the learner then chooses their languages
  /// (OFF-01); otherwise the starter lists are seeded and the app opens. No
  /// sign-in screen, no network.
  Future<void> _openLocalProfile() async {
    try {
      await ref.read(localProfileProvider.future);
      if (!mounted) return;
      final firstLaunch = await ref.read(firstLaunchProvider.future);
      if (!mounted) return;
      if (firstLaunch) return context.go('/first-launch');
      await _seedStarterLists();
    } catch (error) {
      return _showFailure(error);
    }
    if (!mounted) return;
    // A beginner in Korean starts with the alphabet, at the top of the Path.
    final (_, learnt) = ref.read(defaultPairProvider);
    context.go(
      widget.starting && scriptCourseLangs.contains(learnt)
          ? '/path?start=alphabet'
          : '/home',
    );
  }

  /// OFF-08: a preparation that takes longer than 20 seconds opens home with
  /// the lists already on the device. A failure is rethrown (OFF-09).
  Future<void> _seedStarterLists() async {
    try {
      await ref
          .read(seedStarterListsProvider.future)
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      // Still running: the bootstrap keeps working behind home.
    }
  }

  /// OFF-09 (V1-24): a failed preparation stays on the splash with a message
  /// and « Réessayer », instead of opening home without the starter lists.
  void _showFailure(Object error) {
    debugPrint('starter preparation failed: $error');
    if (mounted) setState(() => _failed = true);
  }

  /// The providers keep their error until invalidated, so « Réessayer »
  /// clears the failed ones and runs the whole preparation again.
  void _retry() {
    // A second tap before the rebuild must not start a second run.
    if (!_failed) return;
    if (ref.read(localProfileProvider).hasError) {
      ref.invalidate(localProfileProvider);
    }
    if (ref.read(firstLaunchProvider).hasError) {
      ref.invalidate(firstLaunchProvider);
    }
    ref.invalidate(seedStarterListsProvider);
    setState(() => _failed = false);
    _navigate();
  }

  @override
  Widget build(BuildContext context) => OpeningPage(
    screenKey: WidgetKeys.screenSplash,
    sentence: 'first_launch.sentence'.tr(),
    children: _failed
        ? [
            _Message(
              title: 'v3.preparing_failed'.tr(),
              hint: 'v3.preparing_failed_hint'.tr(),
            ),
            const SizedBox(height: 16),
            PondMainButton(
              key: const ValueKey(WidgetKeys.splashRetry),
              autofocus: true,
              label: 'common.retry'.tr(),
              onPressed: _retry,
            ),
          ]
        : [
            _Message(
              title: 'v3.preparing'.tr(),
              hint: 'v3.preparing_hint'.tr(),
            ),
            const SizedBox(height: 16),
            // The one thing that moves: the wait can last several seconds, and
            // a still page reads as a frozen app. How far along is not known.
            LinearProgressIndicator(
              minHeight: 4,
              backgroundColor: PondPalette.of(
                context,
              ).onWater.withValues(alpha: .2),
              color: PondPalette.of(context).label,
            ),
          ],
  );
}

/// What the opening is doing, or why it stopped (OFF-09): read by a screen
/// reader when it changes.
class _Message extends StatelessWidget {
  const _Message({required this.title, required this.hint});

  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final onWater = PondPalette.of(context).onWater;
    return Column(
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: PondText.title.copyWith(color: onWater),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          hint,
          textAlign: TextAlign.center,
          style: PondText.body.copyWith(color: onWater),
        ),
      ],
    );
  }
}
