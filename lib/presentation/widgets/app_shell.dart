import 'dart:async' show Timer, unawaited;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/network/connectivity_status.dart';
import '../providers/auth/auth_provider.dart';
import '../providers/lists/vocabulary_provider.dart';
import '../providers/quiz/study_day_sync_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widget_keys.dart';

const _kTestMode = bool.fromEnvironment('TEST_MODE');

/// Public so widget tests can override it (the plugin stream doesn't exist on
/// the host); behavior unchanged.
final connectivityStreamProvider = StreamProvider<List<ConnectivityResult>>((
  ref,
) {
  if (_kTestMode) return Stream.value([ConnectivityResult.wifi]);
  return Connectivity().onConnectivityChanged;
});

/// Restores unfinished inbound state, then drains outbound edits on login or
/// reconnect. Both stay scoped to the signed-in shell.
final pushOnReconnectProvider = Provider<void>((ref) {
  if (_kTestMode) return;
  final userId = ref.watch(currentUserProvider.select((user) => user?.id));
  if (userId == null) return;
  bool online() {
    final value = ref.read(connectivityStreamProvider).valueOrNull;
    return value != null && !isOffline(value);
  }

  var active = true;
  var restoring = false;
  var reconnectPending = false;
  void drain() {
    if (active && online() && !restoring) {
      unawaited(ref.read(pushSyncProvider).pushAll());
    }
  }

  Future<void> restoreThenDrain() async {
    if (!active || !online()) return;
    if (restoring) {
      reconnectPending = true;
      return;
    }
    restoring = true;
    try {
      do {
        reconnectPending = false;
        try {
          if (ref.read(syncOnLoginProvider).hasError) {
            ref.invalidate(syncOnLoginProvider);
          }
          await ref.read(syncOnLoginProvider.future);
          break;
        } catch (_) {
          // A reconnect during a failed pull retries before any push. Repeated
          // failures without a new reconnect remain pending for later.
        }
      } while (active && online() && reconnectPending);
    } finally {
      restoring = false;
      reconnectPending = false;
    }
    if (active && online()) {
      unawaited(ref.read(studyDaySyncProvider).pushPending(userId));
    }
    drain();
  }

  Timer? drainTimer;
  ref.onDispose(() {
    active = false;
    drainTimer?.cancel();
  });
  ref.listen(outboundMutationsProvider, (previous, next) {
    if (!next.hasValue) return;
    drainTimer?.cancel();
    if (!online()) return;
    drainTimer = Timer(const Duration(milliseconds: 300), drain);
  });
  ref.listen(connectivityStreamProvider, (prev, next) {
    final previous = prev?.valueOrNull;
    final wasOnline = previous != null && !isOffline(previous);
    final nowOnline = next.valueOrNull != null && !isOffline(next.valueOrNull!);
    if (!nowOnline) {
      drainTimer?.cancel();
    } else if (!wasOnline) {
      drainTimer?.cancel();
      unawaited(restoreThenDrain());
    }
  });
  // Initial drain on login / app start.
  unawaited(restoreThenDrain());
});

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.child});
  final Widget child;

  static const _routes = ['/home', '/lists', '/path', '/pond', '/profile'];

  int _selectedIndex(BuildContext context) {
    final loc = GoRouterState.of(context).matchedLocation;
    // A lesson and an exercise of Level 0 belong to the Path.
    if (loc.startsWith('/grammar') || loc.startsWith('/script')) {
      return _routes.indexOf('/path');
    }
    // The statistics are opened from the profile.
    if (loc.startsWith('/stats')) return _routes.indexOf('/profile');
    for (var i = 0; i < _routes.length; i++) {
      if (loc.startsWith(_routes[i])) return i;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(pushOnReconnectProvider);
    // The banner speaks of syncing, which only an account does. V1 works the
    // same with or without network, so it has no banner (OFF-10, OFF-11).
    final connectivity = ref.watch(accountsEnabledProvider)
        ? ref.watch(connectivityStreamProvider).valueOrNull
        : null;
    final offline = connectivity != null && isOffline(connectivity);
    final selected = _selectedIndex(context);
    final path = GoRouterState.of(context).uri.path;
    final inSession = path == '/quiz';

    // System Back (UI-10, V1-25). A stacked screen goes back to the previous
    // one: the shell's navigator pops it before this scope is asked. This
    // scope is asked only when the screen has nothing under it, such as the
    // root of a tab: outside home, Back returns to home instead of closing
    // the app; on home it closes the app, the standard Android behaviour.
    return PopScope(
      canPop: path == '/home',
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go('/home');
      },
      child: _scaffold(context, offline, inSession, selected),
    );
  }

  Widget _scaffold(
    BuildContext context,
    bool offline,
    bool inSession,
    int selected,
  ) {
    return Scaffold(
      // Background comes from the theme (paper in light, paperDark in dark) —
      // hardcoding AppColors.paper here forced a light shell in dark mode.
      body: Column(
        children: [
          if (offline && !inSession)
            Material(
              color: Colors.orange,
              child: SafeArea(
                bottom: false,
                child: SizedBox(
                  width: double.infinity,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 6,
                      horizontal: 16,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.wifi_off,
                          size: 16,
                          color: AppColors.ink,
                        ),
                        const SizedBox(width: 8),
                        // Expanded: the banner message is wider than any
                        // phone screen — let it wrap instead of clipping.
                        Expanded(
                          child: Text(
                            'shell.offline_banner'.tr(),
                            style: const TextStyle(
                              color: AppColors.ink,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          Expanded(child: child),
        ],
      ),
      bottomNavigationBar: inSession
          ? null
          : _VkBottomNav(
              selectedIndex: selected,
              onTap: (index) => context.go(_routes[index]),
            ),
    );
  }
}

// ── Constants ──────────────────────────────────────────────────────────────────

const _kBarHeight = 72.0;
const _kTilePadding = 2.0;

// Tighter tracking than the eyebrow style so that the longest label
// (« VOCABULAIRE ») fits one line on a typical phone.
final _labelStyle = AppTextStyles.eyebrowSm.copyWith(letterSpacing: 0.4);

// ── Nav widget ─────────────────────────────────────────────────────────────────

class _VkBottomNav extends StatelessWidget {
  const _VkBottomNav({required this.selectedIndex, required this.onTap});

  final int selectedIndex;
  final void Function(int index) onTap;

  static const _tabs = [
    _SlotDef(Icons.today_outlined, Icons.today_rounded, 'shell.nav_home'),
    _SlotDef(Icons.bookmark_border, Icons.bookmark, 'shell.nav_lists'),
    _SlotDef(Icons.route_outlined, Icons.route, 'shell.nav_path'),
    _SlotDef(Icons.spa_outlined, Icons.spa, 'shell.nav_pond'),
    _SlotDef(
      Icons.person_outline_rounded,
      Icons.person_rounded,
      'shell.nav_profile',
    ),
  ];
  static const _tabNames = ['home', 'lists', 'path', 'pond', 'profile'];

  @override
  Widget build(BuildContext context) {
    final safeBottom = MediaQuery.of(context).padding.bottom;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark
        ? AppColors.paperDark.withValues(alpha: 0.96)
        : const Color(0xFAF6F1EA);
    final borderColor = isDark ? const Color(0x1AFFFFFF) : AppColors.line;

    return Container(
      constraints: const BoxConstraints(minHeight: _kBarHeight),
      decoration: BoxDecoration(
        color: bgColor,
        border: Border(top: BorderSide(color: borderColor, width: 1)),
      ),
      padding: EdgeInsets.only(bottom: safeBottom),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final showLabels = _labelsFit(context, constraints.maxWidth);
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < _tabs.length; i++)
                  Expanded(
                    child: _NavTile(
                      key: ValueKey(WidgetKeys.navTab(_tabNames[i])),
                      def: _tabs[i],
                      active: i == selectedIndex,
                      showLabel: showLabels,
                      onTap: () => onTap(i),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Whether every label fits one line in its tab. When one does not (small
  /// screen, large font size), all tabs show their icon only, never a word
  /// cut in two (recette V1, A1). The label stays in a tooltip and is read
  /// by screen readers.
  static bool _labelsFit(BuildContext context, double barWidth) {
    final available = barWidth / _tabs.length - 2 * _kTilePadding;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    for (final tab in _tabs) {
      final painter = TextPainter(
        text: TextSpan(text: tab.labelKey.tr(), style: _labelStyle),
        textScaler: scaler,
        textDirection: direction,
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      if (width > available) return false;
    }
    return true;
  }
}

// ── Data + tiles ───────────────────────────────────────────────────────────────

class _SlotDef {
  const _SlotDef(this.icon, this.activeIcon, this.labelKey);
  final IconData icon;
  final IconData activeIcon;
  final String labelKey; // i18n key
}

class _NavTile extends StatelessWidget {
  const _NavTile({
    super.key,
    required this.def,
    required this.active,
    required this.showLabel,
    required this.onTap,
  });

  final _SlotDef def;
  final bool active;
  final bool showLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = active
        ? (isDark ? AppColors.onDark : AppColors.ink)
        : (isDark ? AppColors.onDarkMuted : AppColors.muted);
    final label = def.labelKey.tr();
    final button = TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: color,
        padding: const EdgeInsets.symmetric(
          horizontal: _kTilePadding,
          vertical: 12,
        ),
        minimumSize: const Size(48, _kBarHeight),
        shape: const RoundedRectangleBorder(),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            active ? def.activeIcon : def.icon,
            color: color,
            size: 24,
            // Icon only: the icon carries the tab's name for screen readers
            // (V1-11), the button merges it into its own node.
            semanticLabel: showLabel ? null : label,
          ),
          if (showLabel) ...[
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              textAlign: TextAlign.center,
              style: _labelStyle.copyWith(color: color),
            ),
          ],
        ],
      ),
    );
    // Icon only: the tooltip shows the name on a long press; the icon
    // already gives it to screen readers, so the tooltip is not read twice.
    return Semantics(
      selected: active,
      child: showLabel
          ? button
          : Tooltip(message: label, excludeFromSemantics: true, child: button),
    );
  }
}
