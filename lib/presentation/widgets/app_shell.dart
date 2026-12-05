import 'dart:async' show Timer, unawaited;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/network/connectivity_status.dart';
import '../providers/auth/auth_provider.dart';
import '../providers/lists/vocabulary_provider.dart';
import '../providers/purchases/purchase_service_provider.dart';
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
      if (previous != null) {
        unawaited(ref.read(purchaseServiceProvider).retryCurrentSession());
      }
      unawaited(restoreThenDrain());
    }
  });
  // Initial drain on login / app start.
  unawaited(restoreThenDrain());
});

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.child});
  final Widget child;

  static const _routes = ['/home', '/lists', '/grammar', '/stats', '/profile'];

  int _selectedIndex(BuildContext context) {
    final loc = GoRouterState.of(context).matchedLocation;
    for (var i = 0; i < _routes.length; i++) {
      if (loc.startsWith(_routes[i])) return i;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(pushOnReconnectProvider);
    final connectivityAsync = ref.watch(connectivityStreamProvider);
    final offline =
        connectivityAsync.valueOrNull != null &&
        isOffline(connectivityAsync.valueOrNull!);
    final selected = _selectedIndex(context);
    final inSession = GoRouterState.of(context).uri.path == '/quiz';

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

// ── Nav widget ─────────────────────────────────────────────────────────────────

class _VkBottomNav extends StatelessWidget {
  const _VkBottomNav({required this.selectedIndex, required this.onTap});

  final int selectedIndex;
  final void Function(int index) onTap;

  static const _tabs = [
    _SlotDef(Icons.route_outlined, Icons.route_rounded, 'shell.nav_home'),
    _SlotDef(Icons.bookmark_border, Icons.bookmark, 'shell.nav_lists'),
    _SlotDef(Icons.menu_book_outlined, Icons.menu_book, 'shell.nav_lessons'),
    _SlotDef(Icons.insights_outlined, Icons.insights, 'shell.nav_progress'),
    _SlotDef(
      Icons.person_outline_rounded,
      Icons.person_rounded,
      'shell.nav_profile',
    ),
  ];
  static const _tabNames = ['home', 'lists', 'grammar', 'stats', 'profile'];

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
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < _tabs.length; i++)
              Expanded(
                child: _NavTile(
                  key: ValueKey(WidgetKeys.navTab(_tabNames[i])),
                  def: _tabs[i],
                  active: i == selectedIndex,
                  onTap: () => onTap(i),
                ),
              ),
          ],
        ),
      ),
    );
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
    required this.onTap,
  });

  final _SlotDef def;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = active
        ? (isDark ? AppColors.onDark : AppColors.ink)
        : (isDark ? AppColors.onDarkMuted : AppColors.muted);
    return Semantics(
      selected: active,
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: color,
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 12),
          minimumSize: const Size(48, _kBarHeight),
          shape: const RoundedRectangleBorder(),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(active ? def.activeIcon : def.icon, color: color, size: 24),
            const SizedBox(height: 4),
            // Tighter tracking than the eyebrow style so that the longest
            // label (« VOCABULAIRE ») fits one line at the default and
            // slightly reduced font sizes (recette V1, A1). The text is never
            // shrunk: at large font sizes it wraps.
            Text(
              def.labelKey.tr(),
              textAlign: TextAlign.center,
              style: AppTextStyles.eyebrowSm.copyWith(
                color: color,
                letterSpacing: 0.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
