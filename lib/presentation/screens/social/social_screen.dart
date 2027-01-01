import 'dart:async';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/errors/failure.dart';
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../../domain/entities/friendship.dart';
import '../../../domain/entities/leaderboard_entry.dart';
import '../../providers/auth/auth_provider.dart';
import '../../providers/social/social_provider.dart';
import '../../widgets/pond_card.dart';
import '../../widgets/pond_dialog.dart';
import '../../widgets/pond_water.dart';

class SocialScreen extends ConsumerStatefulWidget {
  const SocialScreen({super.key});

  @override
  ConsumerState<SocialScreen> createState() => _SocialScreenState();
}

class _SocialScreenState extends ConsumerState<SocialScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tab;
  int _currentTab = 0;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    _tab.addListener(() {
      if (_tab.indexIsChanging) return;
      setState(() => _currentTab = _tab.index);
    });
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = PondPalette.of(context);

    return PondWater(
      child: Scaffold(
        key: const ValueKey(WidgetKeys.screenSocial),
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(
            children: [
              // ── Header ─────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'social.title'.tr(),
                        style: PondText.title.copyWith(color: palette.onWater),
                      ),
                    ),
                    if (_currentTab == 0)
                      GestureDetector(
                        onTap: _showSearchDialog,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: PondPalette.action,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.person_add_outlined,
                                color: Colors.white,
                                size: 16,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'social.add_friend_button'.tr(),
                                style: PondText.button.copyWith(
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // ── Custom tab pills ───────────────────────────────────────
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    _TabPill(
                      label: 'social.tab_friends'.tr(),
                      selected: _currentTab == 0,
                      onTap: () {
                        _tab.animateTo(0);
                        setState(() => _currentTab = 0);
                      },
                    ),
                    const SizedBox(width: 8),
                    _TabPill(
                      label: 'social.tab_leaderboard'.tr(),
                      selected: _currentTab == 1,
                      onTap: () {
                        _tab.animateTo(1);
                        setState(() => _currentTab = 1);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // ── Tab content ────────────────────────────────────────────
              Expanded(
                child: TabBarView(
                  controller: _tab,
                  children: const [_FriendsTab(), _LeaderboardTab()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSearchDialog() {
    showPondDialog<void>(
      context: context,
      builder: (_) => const _UserSearchDialog(),
    );
  }
}

// ── Tab pill ──────────────────────────────────────────────────────────────────

class _TabPill extends StatelessWidget {
  const _TabPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = PondPalette.of(context);
    // Selected: ink bg / onDark text — looks good in both themes (high contrast).
    // Unselected: surfaceContainerHighest bg / palette.onWater text — adapts to theme.

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? palette.onWater : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? palette.onWater : palette.onWater,
          ),
        ),
        child: Text(
          label,
          style: PondText.button.copyWith(
            color: selected ? palette.water[1] : palette.onWater,
          ),
        ),
      ),
    );
  }
}

// ─── Friends tab ──────────────────────────────────────────────────────────────

class _FriendsTab extends ConsumerWidget {
  const _FriendsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pendingAsync = ref.watch(pendingRequestsProvider);
    final friendsAsync = ref.watch(friendsProvider);
    final palette = PondPalette.of(context);

    return RefreshIndicator(
      color: PondPalette.action,
      backgroundColor: palette.paper,
      onRefresh: () async {
        ref.invalidate(friendsProvider);
        ref.invalidate(pendingRequestsProvider);
      },
      child: CustomScrollView(
        slivers: [
          // Pending requests
          pendingAsync.when(
            loading: () => const SliverToBoxAdapter(child: SizedBox.shrink()),
            error: (_, _) => const SliverToBoxAdapter(child: SizedBox.shrink()),
            data: (requests) {
              if (requests.isEmpty) {
                return const SliverToBoxAdapter(child: SizedBox.shrink());
              }
              return SliverList(
                delegate: SliverChildListDelegate([
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: Text(
                      'social.pending_section'.tr(),
                      style: PondText.label.copyWith(color: palette.onWater),
                    ),
                  ),
                  ...requests.map(
                    (r) => Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: _RequestCard(request: r),
                    ),
                  ),
                  const SizedBox(height: 8),
                ]),
              );
            },
          ),
          // Friends list
          friendsAsync.when(
            loading: () => const SliverFillRemaining(
              child: Center(
                child: CircularProgressIndicator(
                  color: PondPalette.action,
                  strokeWidth: 2,
                ),
              ),
            ),
            error: (e, _) => SliverFillRemaining(
              child: Center(
                child: Text(
                  'social.error_loading'.tr(),
                  style: PondText.caption.copyWith(color: palette.label),
                ),
              ),
            ),
            data: (friends) {
              if (friends.isEmpty) {
                return SliverFillRemaining(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 40),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.people_outline,
                            size: 56,
                            color: palette.onWater,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'social.empty_friends_title'.tr(),
                            style: PondText.title.copyWith(
                              color: palette.onWater,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'social.empty_friends_subtitle'.tr(),
                            textAlign: TextAlign.center,
                            style: PondText.body.copyWith(
                              color: palette.onWater,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }
              return SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (ctx, i) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _FriendCard(friendship: friends[i]),
                    ),
                    childCount: friends.length,
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _RequestCard extends ConsumerWidget {
  const _RequestCard({required this.request});
  final FriendRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final senderAsync = ref.watch(userSummaryProvider(request.fromUserId));
    final isLoading = ref.watch(socialActionsProvider) is AsyncLoading<void>;
    final name =
        senderAsync.valueOrNull?.displayName ??
        senderAsync.valueOrNull?.username ??
        '…';

    return Container(
      decoration: pondPaper(PondPalette.of(context).paper),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          _MiniAvatar(name: name, url: senderAsync.valueOrNull?.avatarUrl),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: PondText.button.copyWith(color: PondPalette.ink),
                ),
                Text(
                  'social.request_subtitle'.tr(),
                  style: PondText.caption.copyWith(
                    color: PondPalette.inkSecondary,
                  ),
                ),
              ],
            ),
          ),
          // Accept
          GestureDetector(
            onTap: isLoading
                ? null
                : () => ref
                      .read(socialActionsProvider.notifier)
                      .acceptRequest(request.id),
            child: Container(
              width: 36,
              height: 36,
              margin: const EdgeInsets.only(left: 6),
              decoration: BoxDecoration(
                color: PondPalette.knownOnPaper.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.check_rounded,
                color: PondPalette.knownOnPaper,
                size: 18,
              ),
            ),
          ),
          // Decline
          GestureDetector(
            onTap: isLoading
                ? null
                : () => ref
                      .read(socialActionsProvider.notifier)
                      .declineRequest(request.id),
            child: Container(
              width: 36,
              height: 36,
              margin: const EdgeInsets.only(left: 6),
              decoration: BoxDecoration(
                color: PondPalette.link.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.close_rounded,
                color: PondPalette.link,
                size: 18,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FriendCard extends ConsumerWidget {
  const _FriendCard({required this.friendship});
  final Friendship friendship;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final friend = friendship.friend;
    final displayName = friend.displayName ?? friend.username;

    return Container(
      decoration: pondPaper(PondPalette.of(context).paper),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      child: Row(
        children: [
          _MiniAvatar(name: displayName, url: friend.avatarUrl),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName,
                  style: PondText.button.copyWith(color: PondPalette.ink),
                ),
                Text(
                  '@${friend.username}',
                  style: PondText.caption.copyWith(
                    color: PondPalette.inkSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (friend.currentStreak > 0) ...[
            Icon(
              Icons.local_fire_department_rounded,
              size: 14,
              color: PondPalette.action,
            ),
            const SizedBox(width: 3),
            Text(
              '${friend.currentStreak}',
              style: PondText.label.copyWith(color: PondPalette.action),
            ),
            const SizedBox(width: 4),
          ],
          PopupMenuButton<String>(
            icon: Icon(
              Icons.more_vert,
              color: PondPalette.inkSecondary,
              size: 18,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'remove',
                child: Row(
                  children: [
                    const Icon(
                      Icons.person_remove_outlined,
                      size: 16,
                      color: PondPalette.link,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'social.remove_friend_menu'.tr(),
                      style: PondText.button.copyWith(color: PondPalette.link),
                    ),
                  ],
                ),
              ),
            ],
            onSelected: (v) {
              if (v == 'remove') _confirmRemove(context, ref);
            },
          ),
        ],
      ),
    );
  }

  void _confirmRemove(BuildContext context, WidgetRef ref) {
    final name = friendship.friend.displayName ?? friendship.friend.username;
    showPondDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('social.remove_dialog_title'.tr()),
        content: Text(
          'social.remove_dialog_body'.tr(namedArgs: {'name': name}),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('common.cancel'.tr()),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: PondPalette.link),
            onPressed: () {
              Navigator.pop(ctx);
              ref
                  .read(socialActionsProvider.notifier)
                  .removeFriend(friendship.id);
            },
            child: Text(
              'social.remove_confirm'.tr(),
              style: PondText.button.copyWith(color: PondPalette.link),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Leaderboard tab ──────────────────────────────────────────────────────────

class _LeaderboardTab extends ConsumerWidget {
  const _LeaderboardTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = PondPalette.of(context);
    final period = ref.watch(leaderboardPeriodProvider);
    final leaderboardAsync = ref.watch(leaderboardProvider(period));
    final currentUserId = ref.watch(currentUserProvider)?.id;

    return Column(
      children: [
        // Period pills
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
          child: Row(
            children: [
              _PeriodPill(
                label: 'social.leaderboard_period_week'.tr(),
                selected: period == LeaderboardPeriod.weekly,
                onTap: () =>
                    ref.read(leaderboardPeriodProvider.notifier).state =
                        LeaderboardPeriod.weekly,
              ),
              const SizedBox(width: 8),
              _PeriodPill(
                label: 'social.leaderboard_period_month'.tr(),
                selected: period == LeaderboardPeriod.monthly,
                onTap: () =>
                    ref.read(leaderboardPeriodProvider.notifier).state =
                        LeaderboardPeriod.monthly,
              ),
              const SizedBox(width: 8),
              _PeriodPill(
                label: 'social.leaderboard_period_all'.tr(),
                selected: period == LeaderboardPeriod.allTime,
                onTap: () =>
                    ref.read(leaderboardPeriodProvider.notifier).state =
                        LeaderboardPeriod.allTime,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Expanded(
          child: leaderboardAsync.when(
            loading: () => const Center(
              child: CircularProgressIndicator(
                color: PondPalette.action,
                strokeWidth: 2,
              ),
            ),
            error: (_, _) => Center(
              child: Text(
                'social.leaderboard_unavailable'.tr(),
                style: PondText.caption.copyWith(color: palette.onWater),
              ),
            ),
            data: (result) {
              final entries = result.valueOrNull ?? [];
              if (entries.isEmpty) {
                return Center(
                  child: Text(
                    'social.leaderboard_empty'.tr(),
                    textAlign: TextAlign.center,
                    style: PondText.body.copyWith(color: palette.onWater),
                  ),
                );
              }
              return RefreshIndicator(
                color: PondPalette.action,
                backgroundColor: palette.paper,
                onRefresh: () async =>
                    ref.invalidate(leaderboardProvider(period)),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (ctx, i) => _LeaderboardCard(
                    entry: entries[i],
                    isMe: entries[i].userId == currentUserId,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _PeriodPill extends StatelessWidget {
  const _PeriodPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = PondPalette.of(context);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? palette.onWater : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? palette.onWater : palette.onWater,
          ),
        ),
        child: Text(
          label,
          style: PondText.button.copyWith(
            color: selected ? palette.water[1] : palette.onWater,
          ),
        ),
      ),
    );
  }
}

class _LeaderboardCard extends StatelessWidget {
  const _LeaderboardCard({required this.entry, required this.isMe});
  final LeaderboardEntry entry;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    final rank = entry.rank ?? 0;
    final Color rankColor;
    if (rank == 1) {
      rankColor = const Color(0xFFFFD700);
    } else if (rank == 2) {
      rankColor = const Color(0xFFC0C0C0);
    } else if (rank == 3) {
      rankColor = const Color(0xFFCD7F32);
    } else {
      rankColor = PondPalette.inkSecondary;
    }

    return Container(
      decoration: pondPaper(PondPalette.of(context).paper),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Stack(
        children: [
          if (isMe)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: PondPalette.knownOnPaper,
                    width: 1.5,
                  ),
                ),
              ),
            ),
          Row(
            children: [
              // Rank badge
              SizedBox(
                width: 32,
                child: Center(
                  child: Text(
                    rank > 0 ? '#$rank' : '—',
                    style: PondText.label.copyWith(color: rankColor),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              _MiniAvatar(name: entry.username, url: entry.avatarUrl),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  entry.username,
                  style: PondText.button.copyWith(color: PondPalette.ink),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${entry.score}',
                    style: PondText.title.copyWith(
                      color: isMe ? PondPalette.knownOnPaper : PondPalette.ink,
                    ),
                  ),
                  Text(
                    'social.leaderboard_score_unit'.tr(),
                    style: PondText.caption.copyWith(
                      color: PondPalette.inkSecondary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── User search dialog ───────────────────────────────────────────────────────

class _UserSearchDialog extends ConsumerStatefulWidget {
  const _UserSearchDialog();

  @override
  ConsumerState<_UserSearchDialog> createState() => _UserSearchDialogState();
}

class _UserSearchDialogState extends ConsumerState<_UserSearchDialog> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  String _query = '';
  final _sent = <String>{};

  @override
  void dispose() {
    _ctrl.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      setState(() => _query = value.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      // dialogTheme handles title/content colors.
      title: Text('social.search_dialog_title'.tr()),
      contentPadding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      content: SizedBox(
        width: double.maxFinite,
        height: 320,
        child: Column(
          children: [
            TextField(
              controller: _ctrl,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'social.search_hint'.tr(),
                prefixIcon: const Icon(Icons.search_rounded),
              ),
              onChanged: _onChanged,
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _query.length >= 2
                  ? _buildResults(context)
                  : Center(
                      child: Text(
                        'social.search_min_chars'.tr(),
                        style: PondText.caption.copyWith(
                          color: PondPalette.inkSecondary,
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('common.cancel'.tr()),
        ),
      ],
    );
  }

  Widget _buildResults(BuildContext context) {
    final async = ref.watch(userSearchProvider(_query));
    return async.when(
      loading: () => const Center(
        child: CircularProgressIndicator(
          color: PondPalette.action,
          strokeWidth: 2,
        ),
      ),
      error: (_, _) => Center(
        child: Text(
          'social.search_error'.tr(),
          style: PondText.caption.copyWith(color: PondPalette.link),
        ),
      ),
      data: (result) {
        final users = result.valueOrNull ?? [];
        if (users.isEmpty) {
          return Center(
            child: Text(
              'social.search_no_results'.tr(),
              style: PondText.caption.copyWith(color: PondPalette.inkSecondary),
            ),
          );
        }
        return ListView.separated(
          itemCount: users.length,
          separatorBuilder: (_, _) => const SizedBox(height: 6),
          itemBuilder: (ctx, i) {
            final user = users[i];
            final name = user.displayName ?? user.username;
            final pending = _sent.contains(user.id);
            return Row(
              children: [
                _MiniAvatar(name: name, url: user.avatarUrl),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: PondText.button.copyWith(color: PondPalette.ink),
                      ),
                      Text(
                        '@${user.username}',
                        style: PondText.caption.copyWith(
                          color: PondPalette.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (pending)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: PondPalette.inkSecondary.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'social.search_request_sent'.tr(),
                      style: PondText.button.copyWith(
                        color: PondPalette.inkSecondary,
                      ),
                    ),
                  )
                else
                  GestureDetector(
                    onTap: () async {
                      final ok = await ref
                          .read(socialActionsProvider.notifier)
                          .sendRequest(user.id);
                      if (ok && mounted) {
                        setState(() => _sent.add(user.id));
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: PondPalette.action,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'social.search_add_button'.tr(),
                        style: PondText.button.copyWith(color: Colors.white),
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

// ─── Shared mini avatar ───────────────────────────────────────────────────────

class _MiniAvatar extends StatelessWidget {
  const _MiniAvatar({required this.name, this.url});
  final String name;
  final String? url;

  static const double _r = 18;

  @override
  Widget build(BuildContext context) {
    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';
    if (url != null && url!.isNotEmpty) {
      return CircleAvatar(
        radius: _r,
        backgroundImage: NetworkImage(url!),
        onBackgroundImageError: (_, _) {},
      );
    }
    return CircleAvatar(
      radius: _r,
      backgroundColor: PondPalette.action.withValues(alpha: 0.15),
      child: Text(
        initial,
        style: PondText.button.copyWith(color: PondPalette.action),
      ),
    );
  }
}
