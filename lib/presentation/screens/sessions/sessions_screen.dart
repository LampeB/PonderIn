import 'dart:math' as math;

import 'package:easy_localization/easy_localization.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/number_format.dart';
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../../domain/entities/quiz_session.dart';
import '../../providers/quiz/quiz_history_provider.dart';
import '../../providers/quiz/streak_provider.dart';
import '../../widgets/pond_card.dart';
import '../../widgets/pond_settings.dart';
import '../../widgets/pond_words.dart';
import '../../widgets/quiz_mode_label.dart';

/// [date] in the order of the language: "5 janv.", "1월 5일".
String sessionDay(DateTime date) => 'date.day_month'.tr(
  namedArgs: {
    'day': '${date.day}',
    'month': 'date.months_short'.tr().split(',')[date.month - 1],
  },
);

/// My sessions, opened from Me: the total of the whole history, the words
/// mastered, then the last hundred sessions by day.
class SessionsScreen extends ConsumerWidget {
  const SessionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(quizHistoryProvider);
    final sessions = history.valueOrNull;
    final onWater = PondPalette.of(context).onWater;

    Widget line(Widget child) => SliverToBoxAdapter(child: child);
    return PondSubpage(
      screenKey: WidgetKeys.screenSessions,
      title: 'sessions.title'.tr(),
      slivers: [
        if (sessions == null)
          line(
            PondReading(
              loading: !history.hasError,
              message:
                  (history.hasError ? 'sessions.error' : 'sessions.loading')
                      .tr(),
              onRetry: () => ref.invalidate(quizHistoryProvider),
              retryKey: const ValueKey(WidgetKeys.sessionsRetry),
              onWater: true,
            ),
          )
        else ...[
          if (sessions.isNotEmpty) line(_Totals(sessions: sessions)),
          line(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: _MasteredCard(),
            ),
          ),
          if (sessions.isEmpty)
            line(
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  'sessions.empty'.tr(),
                  style: PondText.body.copyWith(color: onWater),
                ),
              ),
            )
          else
            _History(sessions: sessions),
        ],
      ],
    );
  }
}

class _Totals extends ConsumerWidget {
  const _Totals({required this.sessions});

  final List<QuizSession> sessions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final read = ref.watch(statsTotalsProvider);
    // Totals that cannot be read fall back to the sessions listed.
    final totals =
        read.valueOrNull ??
        (read.hasError
            ? (
                sessions: sessions.length,
                cards: sessions.fold(0, (sum, s) => sum + s.cardCount),
                correct: sessions.fold(0, (sum, s) => sum + s.correctCount),
              )
            : null);
    String count(int? value) =>
        value == null ? '—' : formatCount(context, value);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Text(
        (totals?.sessions == 1 ? 'sessions.totals_one' : 'sessions.totals').tr(
          namedArgs: {
            'sessions': count(totals?.sessions),
            'correct': count(totals?.correct),
            'cards': count(totals?.cards),
          },
        ),
        key: const ValueKey(WidgetKeys.sessionsTotals),
        style: PondText.body.copyWith(color: PondPalette.of(context).onWater),
      ),
    );
  }
}

/// The words mastered now, and how they grew over the sessions.
class _MasteredCard extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mastered = ref.watch(masteredWordsProvider).valueOrNull;
    return PondCard(
      child: PondSettingRow(
        key: const ValueKey(WidgetKeys.sessionsMastered),
        label: 'sessions.mastered'.tr(),
        value: mastered == null ? '—' : formatCount(context, mastered),
        onTap: () => showPondSheet<void>(
          context,
          title: 'sessions.mastered'.tr(),
          builder: (_) => const _MasteredChart(),
        ),
      ),
    );
  }
}

class _MasteredChart extends ConsumerWidget {
  const _MasteredChart();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final read = ref.watch(masteredOverTimeProvider);
    final points = read.valueOrNull;
    if (points == null) {
      return PondReading(
        loading: !read.hasError,
        message: (read.hasError ? 'sessions.error' : 'sessions.loading').tr(),
        onRetry: () => ref.invalidate(masteredOverTimeProvider),
      );
    }
    if (points.isEmpty) {
      return Text(
        'sessions.chart_empty'.tr(),
        style: PondText.body.copyWith(color: PondPalette.inkSecondary),
      );
    }

    final highest = points.map((point) => point.$2).reduce(math.max);
    final step = math.max(1, (highest / 4).round()).toDouble();
    // The scales keep the size their room was drawn for.
    final style = PondText.caption.copyWith(color: PondPalette.inkSecondary);
    Widget mark(String text) =>
        Text(text, style: style, textScaler: TextScaler.noScaling);
    const none = AxisTitles();
    return SizedBox(
      height: 200,
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: math.max(1, points.length - 1).toDouble(),
          minY: 0,
          maxY: math.max(1, highest * 1.2),
          borderData: FlBorderData(show: false),
          gridData: FlGridData(
            drawVerticalLine: false,
            horizontalInterval: step,
            getDrawingHorizontalLine: (_) => FlLine(
              color: PondPalette.ink.withValues(alpha: .12),
              strokeWidth: 1,
            ),
          ),
          titlesData: FlTitlesData(
            topTitles: none,
            rightTitles: none,
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 40,
                interval: step,
                getTitlesWidget: (value, _) =>
                    mark(formatCount(context, value.toInt())),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 24,
                interval: math.max(1, points.length / 4),
                getTitlesWidget: (value, _) {
                  final index = value.toInt();
                  if (index < 0 || index >= points.length) {
                    return const SizedBox.shrink();
                  }
                  final day = points[index].$1;
                  return mark(
                    'date.day_month_numeric'.tr(
                      namedArgs: {'day': '${day.day}', 'month': '${day.month}'},
                    ),
                  );
                },
              ),
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: [
                for (final (index, (_, count)) in points.indexed)
                  FlSpot(index.toDouble(), count.toDouble()),
              ],
              color: PondPalette.knownOnPaper,
              barWidth: 2.5,
              dotData: FlDotData(
                show: points.length <= 12,
                getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                  radius: 3,
                  color: PondPalette.knownOnPaper,
                  strokeColor: Colors.transparent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The sessions, the last first, under the day they ended on.
class _History extends ConsumerWidget {
  const _History({required this.sessions});

  final List<QuizSession> sessions;

  static DateTime _day(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = _day(ref.watch(currentStudyDayProvider));
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    final onWater = PondPalette.of(context).onWater;
    return SliverList.builder(
      itemCount: sessions.length,
      itemBuilder: (context, index) {
        final session = sessions[index];
        final day = _day(session.completedAt);
        final first =
            index == 0 || _day(sessions[index - 1].completedAt) != day;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (first)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                child: Semantics(
                  header: true,
                  child: Text(
                    day == today
                        ? 'sessions.today'.tr()
                        : day == yesterday
                        ? 'sessions.yesterday'.tr()
                        : sessionDay(day),
                    style: PondText.button.copyWith(color: onWater),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _SessionCard(session: session),
            ),
          ],
        );
      },
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({required this.session});

  final QuizSession session;

  @override
  Widget build(BuildContext context) {
    final onWater = PondPalette.of(context).onWater;
    return PondQuietCard(
      key: ValueKey(WidgetKeys.sessionRow(session.id)),
      onTap: () => context.push('/sessions/${session.id}'),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  session.listName,
                  style: PondText.title.copyWith(color: onWater),
                ),
                Text(
                  'sessions.row'.tr(
                    namedArgs: {
                      'mode': sessionModeName(session.mode),
                      'correct': formatCount(context, session.correctCount),
                      'cards': formatCount(context, session.cardCount),
                    },
                  ),
                  style: PondText.caption.copyWith(color: onWater),
                ),
                const SizedBox(height: 8),
                PondShareBar(
                  known: session.correctCount,
                  total: session.cardCount,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const PondArrow(),
        ],
      ),
    );
  }
}
