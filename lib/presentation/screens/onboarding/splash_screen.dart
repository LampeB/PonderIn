import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../providers/auth/auth_provider.dart';
import '../../providers/lists/vocabulary_provider.dart';
import '../../providers/profile/local_profile_provider.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/v3_colors.dart';
import '../../../core/widget_keys.dart';
import '../../../domain/entities/app_user.dart';
import '../../widgets/v3_pond.dart';
import '../../widgets/scroll_affordance.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key, this.authTimeout});

  /// With accounts (V2), falls back to the restored local session when the
  /// profile is unavailable; only an anonymous learner goes to Welcome.
  final Duration? authTimeout;

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with TickerProviderStateMixin {
  static const _kTestMode = bool.fromEnvironment('TEST_MODE');
  late final AnimationController _ctrl;
  late final Animation<double> _fade;
  // Skeleton breathing: the wait can last several seconds (auth + starter
  // seeding), and a fully static screen reads as a frozen app.
  late final AnimationController _pulse;
  bool _failed = false;

  Duration get _authTimeout =>
      widget.authTimeout ??
      (_kTestMode ? const Duration(seconds: 3) : const Duration(seconds: 12));

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeIn);
    _ctrl.forward();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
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
  /// device, the starter lists are seeded for it, then the home screen
  /// opens. No sign-in screen, no network.
  Future<void> _openLocalProfile() async {
    try {
      await ref.read(localProfileProvider.future);
      if (!mounted) return;
      await _seedStarterLists();
    } catch (error) {
      return _showFailure(error);
    }
    if (mounted) context.go('/home');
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

  /// Both providers keep their error until invalidated, so « Réessayer »
  /// clears the failed one and runs the whole preparation again.
  void _retry() {
    // A second tap before the rebuild must not start a second run.
    if (!_failed) return;
    if (ref.read(localProfileProvider).hasError) {
      ref.invalidate(localProfileProvider);
    }
    ref.invalidate(seedStarterListsProvider);
    setState(() => _failed = false);
    _navigate();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: V3Colors.app,
      body: Stack(
        children: [
          const Positioned.fill(child: V3Pond(animate: false)),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) => ScrollAffordance(
                hint: 'v3.scroll_hint'.tr(),
                fillViewport: true,
                padding: const EdgeInsets.all(20),
                child: FadeTransition(
                  opacity: _fade,
                  child: Column(
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'PonderIn',
                          style: AppTextStyles.serif(
                            29,
                            FontWeight.w400,
                            color: V3Colors.light,
                          ),
                        ),
                      ),
                      const Spacer(),
                      FadeTransition(
                        opacity: Tween(begin: .55, end: 1.0).animate(
                          CurvedAnimation(
                            parent: _pulse,
                            curve: Curves.easeInOut,
                          ),
                        ),
                        child: SizedBox(
                          height: (constraints.maxHeight * .4).clamp(
                            100.0,
                            317.0,
                          ),
                          child: FittedBox(
                            fit: BoxFit.contain,
                            child: SizedBox(
                              width: constraints.maxWidth > 40
                                  ? constraints.maxWidth - 40
                                  : 1,
                              height: 317,
                              child: const _SplashPlateau(),
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (_failed)
                        _SplashFailure(onRetry: _retry)
                      else ...[
                        Text(
                          'v3.preparing'.tr(),
                          style: AppTextStyles.serif(
                            24,
                            FontWeight.w400,
                            color: V3Colors.light,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          'v3.preparing_hint'.tr(),
                          textAlign: TextAlign.center,
                          style: AppTextStyles.fig(
                            14.5,
                            FontWeight.w400,
                            color: V3Colors.light70,
                          ),
                        ),
                        const SizedBox(height: 17),
                        const LinearProgressIndicator(
                          minHeight: 5,
                          // Indeterminate: we don't know how far along seeding is.
                          backgroundColor: V3Colors.chip,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            V3Colors.amber,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Text(
                        'splash.subtitle'.tr(),
                        style: AppTextStyles.mono(
                          11,
                          FontWeight.w400,
                          letterSpacing: 1.4,
                          color: V3Colors.light60,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// OFF-09: the message is announced by screen readers, and the button is a
/// 48 dp target reachable by keyboard.
class _SplashFailure extends StatelessWidget {
  const _SplashFailure({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Semantics(
        liveRegion: true,
        child: Text(
          'v3.preparing_failed'.tr(),
          textAlign: TextAlign.center,
          style: AppTextStyles.serif(
            24,
            FontWeight.w400,
            color: V3Colors.light,
          ),
        ),
      ),
      const SizedBox(height: 7),
      Text(
        'v3.preparing_failed_hint'.tr(),
        textAlign: TextAlign.center,
        style: AppTextStyles.fig(
          14.5,
          FontWeight.w400,
          color: V3Colors.light70,
        ),
      ),
      const SizedBox(height: 17),
      FilledButton(
        key: const ValueKey(WidgetKeys.splashRetry),
        autofocus: true,
        style: FilledButton.styleFrom(
          backgroundColor: V3Colors.amber,
          foregroundColor: V3Colors.app,
          minimumSize: const Size(160, 48),
        ),
        onPressed: onRetry,
        child: Text('common.retry'.tr()),
      ),
    ],
  );
}

class _SplashPlateau extends StatelessWidget {
  const _SplashPlateau();

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Align(
        alignment: Alignment.centerLeft,
        child: Container(
          width: double.infinity,
          height: 150,
          decoration: BoxDecoration(
            color: V3Colors.chip2,
            borderRadius: BorderRadius.circular(15),
          ),
          child: Padding(
            padding: const EdgeInsets.all(17),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(width: 126, height: 10, color: V3Colors.moss),
                const SizedBox(height: 14),
                Container(width: 205, height: 24, color: V3Colors.light60),
                const SizedBox(height: 11),
                Container(width: 170, height: 10, color: V3Colors.moss),
                const Spacer(),
                Container(
                  width: double.infinity,
                  height: 39,
                  color: V3Colors.moss,
                ),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: 10),
      const Row(
        children: [
          Expanded(child: _SkeletonBlock()),
          SizedBox(width: 9),
          Expanded(child: _SkeletonBlock()),
        ],
      ),
      const SizedBox(height: 9),
      const Row(
        children: [
          Expanded(child: _SkeletonBlock()),
          SizedBox(width: 9),
          Expanded(child: _SkeletonBlock()),
        ],
      ),
    ],
  );
}

class _SkeletonBlock extends StatelessWidget {
  const _SkeletonBlock();
  @override
  Widget build(BuildContext context) => Container(
    height: 74,
    decoration: BoxDecoration(
      color: V3Colors.block2,
      borderRadius: BorderRadius.circular(13),
    ),
  );
}
