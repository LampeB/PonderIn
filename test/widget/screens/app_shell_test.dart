import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ponderin/core/theme/app_theme.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/presentation/providers/auth/auth_provider.dart'
    show accountsEnabledProvider;
import 'package:ponderin/presentation/widgets/app_shell.dart';
import '../../helpers/pump_screen.dart';
import '../../helpers/rendered_text_contrast.dart';

/// App shell: V1 shows no offline banner (OFF-10); with accounts (V2) the
/// banner appears/disappears with connectivity. Nav tabs route to their
/// destinations, with five equally sized V0 slots.

void main() {
  setUpAll(initTestLocalization);

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('offline banner contrast is readable in ${mode.name} '
        '(accounts)', (tester) async {
      useFallbackFontsForContrast();
      await pumpScreen(
        tester,
        screen: const AppShell(child: Text('Content')),
        themeMode: mode,
        overrides: [
          accountsEnabledProvider.overrideWithValue(true),
          connectivityStreamProvider.overrideWith(
            (ref) => Stream.value([ConnectivityResult.none]),
          ),
          pushOnReconnectProvider.overrideWith((ref) {}),
        ],
      );
      expect(
        await renderedTextContrast(
          tester,
          find.text('shell.offline_banner'.tr()),
        ),
        greaterThanOrEqualTo(4.5),
      );
      await unmountScreen(tester);
    });

    testWidgets('all nav labels meet small-text contrast in $mode', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        screen: const AppShell(child: Text('Content')),
        themeMode: mode,
        overrides: [
          connectivityStreamProvider.overrideWith(
            (ref) => Stream.value([ConnectivityResult.wifi]),
          ),
          pushOnReconnectProvider.overrideWith((ref) {}),
        ],
      );
      // Wide enough for every label to fit one line with the test font.
      tester.view.physicalSize = const Size(2400, 2340);
      await tester.pumpAndSettle();
      final home = find.byKey(ValueKey(WidgetKeys.navTab('home')));
      final container = tester.widget<Container>(
        find.ancestor(of: home, matching: find.byType(Container)).first,
      );
      final theme = Theme.of(tester.element(home));
      final fill = Color.alphaBlend(
        (container.decoration! as BoxDecoration).color!,
        theme.scaffoldBackgroundColor,
      );
      for (final tab in ['home', 'lists', 'path', 'pond', 'profile']) {
        final label = find.descendant(
          of: find.byKey(ValueKey(WidgetKeys.navTab(tab))),
          matching: find.byType(Text),
        );
        final color = tester.widget<Text>(label).style!.color!;
        final ink = Color.alphaBlend(color, fill).computeLuminance();
        final paper = fill.computeLuminance();
        expect(
          ink > paper
              ? (ink + .05) / (paper + .05)
              : (paper + .05) / (ink + .05),
          greaterThanOrEqualTo(4.5),
          reason: tab,
        );
      }
    });
  }

  testWidgets(
    'tabs keep readable labels and selected keyboard navigation at 320px double text',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final router = GoRouter(
        initialLocation: '/home',
        routes: [
          ShellRoute(
            builder: (_, _, child) => AppShell(child: child),
            routes: [
              for (final path in [
                '/home',
                '/lists',
                '/path',
                '/pond',
                '/profile',
                '/sessions',
              ])
                GoRoute(path: path, builder: (_, _) => const Text('Content')),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            connectivityStreamProvider.overrideWith(
              (ref) => Stream.value([ConnectivityResult.wifi]),
            ),
            pushOnReconnectProvider.overrideWith((ref) {}),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final home = find.byKey(ValueKey(WidgetKeys.navTab('home')));
      expect(
        tester.getSemantics(home).getSemanticsData().flagsCollection.isSelected,
        Tristate.isTrue,
      );
      // At 320px with double text the labels cannot fit one line: every tab
      // shows its icon only and keeps its name for screen readers.
      expect(
        find.descendant(of: home, matching: find.byType(Text)),
        findsNothing,
      );
      // The tab's button carries the name, read once: the long-press tooltip
      // is kept out of the semantics (V1-11).
      final button = find.descendant(
        of: home,
        matching: find.byType(TextButton),
      );
      final data = tester.getSemantics(button).getSemanticsData();
      expect(data.label, 'shell.nav_home'.tr());
      expect(data.tooltip, isEmpty);
      expect(data.flagsCollection.isButton, isTrue);
      expect(
        find.descendant(of: home, matching: find.byType(Tooltip)),
        findsOneWidget,
      );
      final icon = find.descendant(of: home, matching: find.byType(Icon));
      Focus.of(tester.element(icon)).requestFocus();
      await tester.pump();
      for (var i = 0; i < 2; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/pond');
      final active = find.byKey(ValueKey(WidgetKeys.navTab('pond')));
      expect(
        tester
            .getSemantics(active)
            .getSemanticsData()
            .flagsCollection
            .isSelected,
        Tristate.isTrue,
      );
      expect(
        find.descendant(
          of: find.byKey(ValueKey(WidgetKeys.navTab('lists'))),
          matching: find.byType(FittedBox),
        ),
        findsNothing,
      );
      for (final tab in ['home', 'lists', 'path', 'pond', 'profile']) {
        expect(
          tester.getSize(find.byKey(ValueKey(WidgetKeys.navTab(tab)))).width,
          closeTo(64, .1),
        );
      }
      // Opened from Me: its tab is the active one.
      router.go('/sessions');
      await tester.pumpAndSettle();
      expect(
        tester
            .getSemantics(find.byKey(ValueKey(WidgetKeys.navTab('profile'))))
            .getSemanticsData()
            .flagsCollection
            .isSelected,
        Tristate.isTrue,
      );
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );

  String? navigatedTo;

  Future<void> pump(
    WidgetTester tester, {
    required List<ConnectivityResult> connectivity,
    bool accounts = false,
  }) {
    navigatedTo = null;
    return pumpScreen(
      tester,
      screen: const AppShell(child: Text('page-content')),
      overrides: [
        if (accounts) ...[
          accountsEnabledProvider.overrideWithValue(true),
          pushOnReconnectProvider.overrideWith((ref) {}),
        ],
        connectivityStreamProvider.overrideWith(
          (ref) => Stream.value(connectivity),
        ),
      ],
      routes: [
        for (final r in ['/home', '/lists', '/path', '/pond', '/profile'])
          GoRoute(
            path: r,
            pageBuilder: (_, state) {
              navigatedTo = state.uri.toString();
              return const MaterialPage<void>(
                child: Scaffold(body: SizedBox()),
              );
            },
          ),
      ],
    );
  }

  testWidgets('online: renders the child without the offline banner', (
    tester,
  ) async {
    await pump(tester, connectivity: [ConnectivityResult.wifi]);

    expect(find.text('page-content'), findsOneWidget);
    expect(find.text('shell.offline_banner'.tr()), findsNothing);
    expect(find.byIcon(Icons.wifi_off), findsNothing);
  });

  // OFF-10 (V1-06): V1 has no account to sync, so no network changes
  // nothing on screen.
  testWidgets('offline: V1 shows no banner, only the content', (tester) async {
    await pump(tester, connectivity: [ConnectivityResult.none]);

    expect(find.text('shell.offline_banner'.tr()), findsNothing);
    expect(find.byIcon(Icons.wifi_off), findsNothing);
    expect(find.text('page-content'), findsOneWidget);
  });

  // The V2 contract kept for the return of accounts: the same offline state
  // shows the banner above the content.
  testWidgets('offline with accounts: shows the banner above the content', (
    tester,
  ) async {
    await pump(tester, connectivity: [ConnectivityResult.none], accounts: true);

    expect(find.text('shell.offline_banner'.tr()), findsOneWidget);
    expect(find.byIcon(Icons.wifi_off), findsOneWidget);
    expect(find.text('page-content'), findsOneWidget); // content still usable
  });

  testWidgets('five equal tabs, in the order of the pond charter: Today, '
      'Path, Pond, Lists, Me', (tester) async {
    await pump(tester, connectivity: [ConnectivityResult.wifi]);

    final tabs = [
      for (final tab in ['home', 'path', 'pond', 'lists', 'profile'])
        tester.getRect(find.byKey(ValueKey(WidgetKeys.navTab(tab)))),
    ];
    for (var i = 1; i < tabs.length; i++) {
      expect(tabs[i].left, greaterThan(tabs[i - 1].left));
      expect(tabs[i].width, moreOrLessEquals(tabs[0].width, epsilon: 0.5));
    }
    expect(find.byKey(const ValueKey('nav.study')), findsNothing);
  });

  testWidgets('the Path slot routes to the Path', (tester) async {
    await pump(tester, connectivity: [ConnectivityResult.wifi]);

    await tester.tap(find.byKey(ValueKey(WidgetKeys.navTab('path'))));
    await tester.pumpAndSettle();
    expect(navigatedTo, '/path');
  });

  testWidgets('quiz and its summary omit the general tabs and footer space', (
    tester,
  ) async {
    const home = ValueKey('home-content');
    const quiz = ValueKey('quiz-content');
    const summary = ValueKey(WidgetKeys.summary);
    final finished = ValueNotifier(false);
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        ShellRoute(
          builder: (_, _, child) => AppShell(child: child),
          routes: [
            GoRoute(
              path: '/home',
              builder: (_, _) => const SizedBox.expand(key: home),
            ),
            GoRoute(
              path: '/quiz',
              builder: (_, _) => ValueListenableBuilder(
                valueListenable: finished,
                builder: (_, done, _) =>
                    SizedBox.expand(key: done ? summary : quiz),
              ),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    addTearDown(finished.dispose);
    tester.view.padding = const FakeViewPadding(bottom: 24);
    addTearDown(tester.view.resetPadding);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          // With accounts, so the offline banner shows outside the session.
          accountsEnabledProvider.overrideWithValue(true),
          pushOnReconnectProvider.overrideWith((ref) {}),
          connectivityStreamProvider.overrideWith(
            (ref) => Stream.value([ConnectivityResult.none]),
          ),
        ],
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    final homeTab = find.byKey(ValueKey(WidgetKeys.navTab('home')));
    expect(homeTab, findsOneWidget);
    expect(find.byIcon(Icons.wifi_off), findsOneWidget);

    unawaited(router.push<void>('/quiz'));
    await tester.pumpAndSettle();
    final shell = find.byType(Scaffold);
    void expectFullSession(Key key) {
      expect(tester.getRect(find.byKey(key)), tester.getRect(shell));
      for (final tab in ['home', 'lists', 'path', 'pond', 'profile']) {
        expect(find.byKey(ValueKey(WidgetKeys.navTab(tab))), findsNothing);
      }
      expect(find.byIcon(Icons.wifi_off), findsNothing);
    }

    expectFullSession(quiz);
    finished.value = true;
    await tester.pumpAndSettle();
    expectFullSession(summary);
    router.pop();
    await tester.pumpAndSettle();
    expect(homeTab, findsOneWidget);
  });
}
