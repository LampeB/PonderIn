import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/domain/entities/app_user.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/notifications/notification_provider.dart';
import 'package:ponderin/services/notifications/notification_schedule.dart';
import 'package:ponderin/services/notifications/notification_service.dart';
import '../../helpers/local_owner.dart';

Future<NotificationService> _mockNotifications(
  WidgetTester tester, {
  required FutureOr<String> Function() timeZone,
  required FutureOr<Object?> Function(MethodCall) onNotification,
}) async {
  const zone = MethodChannel('ponderin/device_time_zone');
  const notifications = MethodChannel(
    'dexterous.com/flutter/local_notifications',
  );
  final messenger = tester.binding.defaultBinaryMessenger;
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  messenger.setMockMethodCallHandler(zone, (_) async => timeZone());
  messenger.setMockMethodCallHandler(notifications, (call) async {
    if (call.method == 'initialize') return true;
    return onNotification(call);
  });
  addTearDown(() {
    messenger.setMockMethodCallHandler(zone, null);
    messenger.setMockMethodCallHandler(notifications, null);
  });
  final service = NotificationService.instance;
  await service.init();
  return service;
}

String _scheduleMode(Object? arguments) =>
    ((arguments as Map)['platformSpecifics'] as Map)['scheduleMode'] as String;

String _zoneBeforeCutoff() => [
  'Europe/Paris',
  'Pacific/Tahiti',
  'Asia/Tokyo',
].firstWhere((name) => tz.TZDateTime.now(tz.getLocation(name)).hour < 18);

/// The *when/whether* of notifications is pure wall-clock logic (extracted from
/// NotificationService so it's testable without the native plugin or a device).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final translations = <String, String>{};
  setUpAll(() async {
    tz_data.initializeTimeZones();
    for (final language in ['fr', 'en', 'ko']) {
      translations[language] = await rootBundle.loadString(
        'assets/translations/$language.json',
      );
    }
  });
  final assets =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUp(() {
    rootBundle.clear();
    assets.setMockMessageHandler('flutter/assets', (request) {
      final path = utf8.decode(request!.buffer.asUint8List());
      final language = path.split('/').last.split('.').first;
      final copy = translations[language];
      return SynchronousFuture<ByteData?>(
        copy == null
            ? null
            : ByteData.sublistView(Uint8List.fromList(utf8.encode(copy))),
      );
    });
  });
  tearDown(() {
    assets.setMockMessageHandler('flutter/assets', null);
    rootBundle.clear();
  });

  // REM-21, the part of the system: the plugin tells the app of a touch.
  testWidgets('a reminder touched while the app is open is announced', (
    tester,
  ) async {
    await _mockNotifications(
      tester,
      timeZone: () => 'Europe/Paris',
      onNotification: (_) => null,
    );
    var taps = 0;
    addTearDown(NotificationService.taps.listen((_) => taps++).cancel);
    unawaited(
      tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'dexterous.com/flutter/local_notifications',
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('didReceiveNotificationResponse', {
            'notificationId': 1,
            'actionId': null,
            'input': null,
            'payload': null,
            'notificationResponseType': 0,
          }),
        ),
        (_) {},
      ),
    );
    await tester.pump();
    expect(taps, 1);
  });

  testWidgets(
    'cancellation supersedes a pending localized notification body',
    (tester) async {
      final reply = Completer<ByteData>();
      final messenger = tester.binding.defaultBinaryMessenger;
      String? requestedAsset;
      rootBundle.evict('assets/translations/ko.json');
      messenger.setMockMessageHandler('flutter/assets', (request) async {
        requestedAsset = utf8.decode(request!.buffer.asUint8List());
        return reply.future;
      });
      addTearDown(
        () => messenger.setMockMessageHandler('flutter/assets', null),
      );
      final calls = <String>[];
      final service = await _mockNotifications(
        tester,
        timeZone: _zoneBeforeCutoff,
        onNotification: (call) {
          calls.add(call.method);
          return null;
        },
      );
      final old = service.scheduleDailyReminder(locale: const Locale('ko'));
      await tester.pump();
      expect(requestedAsset, 'assets/translations/ko.json');
      await service.cancelDailyReminder();
      reply.complete(
        ByteData.sublistView(
          Uint8List.fromList(utf8.encode(translations['ko']!)),
        ),
      );
      await old;
      expect(calls, ['cancel', 'cancel']);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  for (final language in ['fr', 'en', 'ko']) {
    testWidgets(
      'Android schedules both notices in $language',
      (tester) async {
        final messages =
            jsonDecode(translations[language]!) as Map<String, dynamic>;
        final schedules = <Map<Object?, Object?>>[];
        final service = await _mockNotifications(
          tester,
          timeZone: _zoneBeforeCutoff,
          onNotification: (call) {
            if (call.method == 'zonedSchedule') {
              schedules.add(call.arguments as Map<Object?, Object?>);
            }
            return null;
          },
        );
        await service.scheduleDailyReminder(locale: Locale(language));
        await service.scheduleStreakWarning(11, locale: Locale(language));
        expect(schedules, hasLength(2));
        expect(schedules[0]['title'], messages['notifications.daily_title']);
        expect(schedules[0]['body'], messages['notifications.daily_body']);
        // REM-06: the streak warning is set for 20:00 today.
        expect(schedules[1]['scheduledDateTime'], endsWith('T20:00:00'));
        expect(schedules[1]['title'], messages['notifications.streak_title']);
        expect(
          schedules[1]['body'],
          (messages['notifications.streak_body'] as String).replaceAll(
            '{days}',
            '11',
          ),
        );
        expect(
          schedules[0]['title'],
          isNot(contains(RegExp(r'[\u{1F1E6}-\u{1F1FF}]', unicode: true))),
        );
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  }

  for (final (waitingForZone, switchAccount) in [
    (false, false),
    (true, false),
    (false, true),
    (true, true),
  ]) {
    testWidgets(
      'auth clears the real streak scheduling (pending: $waitingForZone, switch: $switchAccount)',
      (tester) async {
        SharedPreferences.setMockInitialValues({'notif_daily_enabled': false});
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);
        final zone = _zoneBeforeCutoff();
        final civilNow = tz.TZDateTime.now(tz.getLocation(zone));
        await tester.runAsync(() async {
          // V1: the streak to protect is the run of local study days.
          for (var back = 1; back <= 4; back++) {
            final day = DateTime(
              civilNow.year,
              civilNow.month,
              civilNow.day - back,
            );
            await db
                .into(db.quizStudyDaysTable)
                .insert(
                  QuizStudyDaysTableCompanion.insert(
                    userId: 'learner',
                    studyDate: day.toIso8601String().split('T').first,
                  ),
                );
          }
        });
        final zoneReply = Completer<String>();
        var lookup = false;
        var armed = false;
        var cancels = 0;
        final service = await _mockNotifications(
          tester,
          timeZone: () {
            lookup = true;
            return waitingForZone ? zoneReply.future : zone;
          },
          onNotification: (call) {
            if (call.arguments['id'] == 2) {
              if (call.method == 'zonedSchedule') armed = true;
              if (call.method == 'cancel') {
                armed = false;
                cancels++;
              }
            }
            return null;
          },
        );
        final profile = StateProvider<AppUser?>(
          (_) => AppUser(
            id: 'learner',
            email: 'learner@example.test',
            username: 'learner',
            createdAt: DateTime(2026),
            currentStreak: 4,
            lastStudyDate: DateTime(
              civilNow.year,
              civilNow.month,
              civilNow.day - 1,
            ),
          ),
        );
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            ...signedInFrom(profile),
            notificationServiceProvider.overrideWithValue(service),
            notificationClockProvider.overrideWithValue(() => civilNow),
          ],
        );
        addTearDown(container.dispose);
        container.read(localStudyDayProvider('studied').notifier).state =
            civilNow;
        container.listen(
          authenticatedRemindersProvider(const Locale('fr')),
          (_, _) {},
        );
        for (var frame = 0; frame < 10 && !lookup; frame++) {
          await tester.pump(const Duration(milliseconds: 1));
        }
        expect(lookup, isTrue);
        expect(armed, !waitingForZone);
        final before = cancels;
        container.read(profile.notifier).state = switchAccount
            ? AppUser(
                id: 'studied',
                email: 'studied@example.test',
                username: 'studied',
                createdAt: DateTime(2026),
                currentStreak: 4,
                lastStudyDate: DateTime(
                  civilNow.year,
                  civilNow.month,
                  civilNow.day - 1,
                ),
              )
            : null;
        await tester.pump(const Duration(milliseconds: 1));
        expect(cancels, before + 1);
        expect(armed, isFalse);
        if (waitingForZone) {
          zoneReply.complete(zone);
          await tester.pump();
          expect(armed, isFalse);
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  }

  testWidgets(
    'daily schedule sends 09:00 in the device zone to Android',
    (tester) async {
      final schedules = <Map<Object?, Object?>>[];
      final service = await _mockNotifications(
        tester,
        timeZone: () => 'Europe/Paris',
        onNotification: (call) {
          if (call.method == 'zonedSchedule') {
            schedules.add(call.arguments as Map<Object?, Object?>);
          }
          return null;
        },
      );
      await service.scheduleDailyReminder();
      expect(schedules.single['timeZoneName'], 'Europe/Paris');
      expect(schedules.single['scheduledDateTime'], endsWith('T09:00:00'));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  for (final streak in [false, true]) {
    testWidgets(
      'cancel invalidates the pending device zone lookup (streak: $streak)',
      (tester) async {
        final zone = ['Europe/Paris', 'Pacific/Tahiti', 'Asia/Tokyo']
            .firstWhere(
              (name) => tz.TZDateTime.now(tz.getLocation(name)).hour < 18,
            );
        final delayedZone = Completer<String>();
        final calls = <MethodCall>[];
        var lookups = 0;
        final service = await _mockNotifications(
          tester,
          timeZone: () => ++lookups == 1 ? delayedZone.future : zone,
          onNotification: (call) {
            calls.add(call);
            return null;
          },
        );
        final old = streak
            ? service.scheduleStreakWarning(7)
            : service.scheduleDailyReminder(hour: 9);
        await tester.pump();
        expect(lookups, 1);

        if (streak) {
          await service.cancelStreakWarning();
        } else {
          await service.cancelDailyReminder();
        }
        expect(calls.map((call) => call.method), ['cancel', 'cancel']);
        if (streak) {
          await service.scheduleStreakWarning(11, locale: const Locale('en'));
        } else {
          await service.scheduleDailyReminder(hour: 11);
        }
        expect(lookups, 2);
        delayedZone.complete(zone);
        await old;

        final schedule = calls
            .where((call) => call.method == 'zonedSchedule')
            .single;
        expect(schedule.arguments['id'], streak ? 2 : 1);
        if (streak) {
          expect(schedule.arguments['body'], contains('11-day'));
        } else {
          expect(
            schedule.arguments['scheduledDateTime'],
            endsWith('T11:00:00'),
          );
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  }

  testWidgets(
    'cancelAll drains an active platform write and invalidates the other ID',
    (tester) async {
      final nativeWrite = Completer<void>();
      final delayedZone = Completer<String>();
      final operations = <String>[];
      var lookups = 0;
      var writes = 0;
      final service = await _mockNotifications(
        tester,
        timeZone: () => ++lookups == 2 ? delayedZone.future : 'Europe/Paris',
        onNotification: (call) async {
          operations.add(call.method);
          if (call.method == 'zonedSchedule' && ++writes == 1) {
            await nativeWrite.future;
          }
          return null;
        },
      );
      final active = service.scheduleDailyReminder();
      await tester.pump();
      expect(writes, 1);
      final stale = service.scheduleStreakWarning(4);
      await tester.pump();
      expect(lookups, 2);
      final cancellation = service.cancelAll();
      final replacement = service.scheduleDailyReminder(hour: 11);
      await tester.pump();
      expect(operations, ['cancel', 'zonedSchedule', 'cancel']);

      nativeWrite.complete();
      await active;
      await cancellation;
      await replacement;
      delayedZone.complete('Europe/Paris');
      await stale;
      expect(operations, [
        'cancel',
        'zonedSchedule',
        'cancel',
        'cancelAll',
        'cancel',
        'zonedSchedule',
      ]);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  group('permission request', () {
    // An exact-alarm refusal is not a grant, even if the reminders are then
    // approximate (M12, fixed by V1-14). "busy" is the plugin's error while another request is
    // still open.
    for (final (notify, Object? exact, expected) in [
      (true, true, true),
      (false, true, false),
      (null, true, false),
      (true, false, false),
      (true, null, false),
      (true, 'busy', false),
    ]) {
      testWidgets('Android asks for notifications then exact alarms '
          '(notifications: $notify, exact alarms: $exact)', (tester) async {
        final calls = <String>[];
        final service = await _mockNotifications(
          tester,
          timeZone: _zoneBeforeCutoff,
          onNotification: (call) {
            calls.add(call.method);
            if (call.method == 'requestNotificationsPermission') {
              return notify;
            }
            if (call.method == 'requestExactAlarmsPermission') {
              if (exact == 'busy') {
                throw PlatformException(code: 'permissionRequestInProgress');
              }
              return exact;
            }
            return null;
          },
        );

        expect(await service.requestPermissions(), expected);
        expect(calls, [
          'requestNotificationsPermission',
          'requestExactAlarmsPermission',
        ]);
      }, variant: TargetPlatformVariant.only(TargetPlatform.android));
    }

    for (final granted in [true, false]) {
      testWidgets(
        'iOS asks for alert, badge and sound (granted: $granted)',
        (tester) async {
          const notifications = MethodChannel(
            'dexterous.com/flutter/local_notifications',
          );
          final messenger = tester.binding.defaultBinaryMessenger;
          IOSFlutterLocalNotificationsPlugin.registerWith();
          addTearDown(AndroidFlutterLocalNotificationsPlugin.registerWith);
          final requests = <Object?>[];
          messenger.setMockMethodCallHandler(notifications, (call) async {
            if (call.method == 'requestPermissions') {
              requests.add(call.arguments);
              return granted;
            }
            return true;
          });
          addTearDown(
            () => messenger.setMockMethodCallHandler(notifications, null),
          );

          expect(
            await NotificationService.instance.requestPermissions(),
            granted,
          );
          expect(requests, [
            allOf(
              containsPair('alert', true),
              containsPair('badge', true),
              containsPair('sound', true),
            ),
          ]);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.iOS),
      );
    }
  });

  // V1-14, REM-17: Thomas accepted an approximate reminder on 21 December 2026
  // (docs/plans/2026-11-29-offline-v1.md).
  testWidgets(
    'a refused exact alarm schedules both reminders approximately',
    (tester) async {
      final attempts = <Map<Object?, Object?>>[];
      final service = await _mockNotifications(
        tester,
        timeZone: _zoneBeforeCutoff,
        onNotification: (call) {
          if (call.method == 'zonedSchedule') {
            attempts.add(call.arguments as Map<Object?, Object?>);
            if (_scheduleMode(call.arguments) == 'exactAllowWhileIdle') {
              throw PlatformException(code: 'exact_alarms_not_permitted');
            }
          }
          return null;
        },
      );

      await service.scheduleDailyReminder(hour: 7, minute: 45);
      await service.scheduleStreakWarning(3);

      expect(
        [for (final args in attempts) (args['id'], _scheduleMode(args))],
        [
          (1, 'exactAllowWhileIdle'),
          (1, 'inexactAllowWhileIdle'),
          (2, 'exactAllowWhileIdle'),
          (2, 'inexactAllowWhileIdle'),
        ],
      );
      // Same reminder, same time, still repeated every day.
      final daily = attempts[1];
      expect(daily['scheduledDateTime'], endsWith('T07:45:00'));
      expect(daily['matchDateTimeComponents'], DateTimeComponents.time.index);
      // The streak warning keeps four hours of margin before midnight.
      expect(attempts[3]['scheduledDateTime'], endsWith('T20:00:00'));
      expect(attempts[3]['matchDateTimeComponents'], isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'another platform refusal is not retried and does not fail',
    (tester) async {
      final attempts = <Object?>[];
      final service = await _mockNotifications(
        tester,
        timeZone: _zoneBeforeCutoff,
        onNotification: (call) {
          if (call.method == 'zonedSchedule') {
            attempts.add(call.arguments['id']);
            throw PlatformException(code: 'invalid_icon');
          }
          return null;
        },
      );

      await service.scheduleDailyReminder();
      await service.scheduleStreakWarning(3);

      expect(attempts, [1, 2]);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  for (final (Object? answer, allowed) in [
    (true, true),
    (false, false),
    (null, true),
  ]) {
    testWidgets(
      'exact alarms are reported refused only on a clear no (answer: $answer)',
      (tester) async {
        final service = await _mockNotifications(
          tester,
          timeZone: _zoneBeforeCutoff,
          onNotification: (call) =>
              call.method == 'canScheduleExactNotifications' ? answer : null,
        );

        expect(await service.exactAlarmsAllowed(), allowed);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  }

  testWidgets(
    'the test notification takes its own slot in one minute, once',
    (tester) async {
      final calls = <(String, Object?)>[];
      final zone = _zoneBeforeCutoff();
      final service = await _mockNotifications(
        tester,
        timeZone: () => zone,
        onNotification: (call) {
          calls.add((call.method, call.arguments));
          return null;
        },
      );
      final before = tz.TZDateTime.now(tz.getLocation(zone));

      expect(
        await service.scheduleTestNotification(locale: const Locale('en')),
        isTrue,
      );

      final after = tz.TZDateTime.now(tz.getLocation(zone));
      // One call only: the daily reminder (id 1) is neither cancelled nor
      // rescheduled, so an active one stays and a disabled one stays off.
      expect(calls.map((c) => c.$1), [
        'areNotificationsEnabled',
        'zonedSchedule',
      ]);
      final args = calls.last.$2 as Map<Object?, Object?>;
      expect(args['id'], 3);
      // A one-off notice: no daily repeat.
      expect(args['matchDateTimeComponents'], isNull);
      // The plugin sends the wall-clock time of the zone, without offset.
      final wall = DateTime.parse(args['scheduledDateTime'] as String);
      expect(args['timeZoneName'], zone);
      final at = tz.TZDateTime(
        tz.getLocation(zone),
        wall.year,
        wall.month,
        wall.day,
        wall.hour,
        wall.minute,
        wall.second,
      );
      final latest = after.add(const Duration(minutes: 1));
      expect(
        at.isBefore(before.add(const Duration(seconds: 59))) ||
            at.isAfter(latest.add(const Duration(seconds: 1))),
        isFalse,
        reason: 'scheduled at $at, tapped between $before and $after',
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'a refused exact alarm reports the test notification as not scheduled',
    (tester) async {
      var attempts = 0;
      final service = await _mockNotifications(
        tester,
        timeZone: _zoneBeforeCutoff,
        onNotification: (call) {
          if (call.method == 'zonedSchedule') {
            attempts++;
            throw PlatformException(code: 'exact_alarms_not_permitted');
          }
          return null;
        },
      );

      expect(await service.scheduleTestNotification(), isFalse);
      // "In 1 minute" is a promise only an exact alarm keeps: no fallback.
      expect(attempts, 1);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'notifications turned off report the test notification as not scheduled',
    (tester) async {
      final calls = <String>[];
      final service = await _mockNotifications(
        tester,
        timeZone: _zoneBeforeCutoff,
        onNotification: (call) {
          calls.add(call.method);
          if (call.method == 'areNotificationsEnabled') return false;
          return null;
        },
      );

      expect(await service.scheduleTestNotification(), isFalse);
      expect(calls, ['areNotificationsEnabled']);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'cancelling everything supersedes a pending test notification',
    (tester) async {
      final zoneReply = Completer<String>();
      final calls = <String>[];
      final service = await _mockNotifications(
        tester,
        timeZone: () => zoneReply.future,
        onNotification: (call) {
          calls.add(call.method);
          return null;
        },
      );

      final pending = service.scheduleTestNotification();
      await tester.pump();
      await service.cancelAll();
      zoneReply.complete(_zoneBeforeCutoff());

      expect(await pending, isFalse);
      expect(calls, isNot(contains('zonedSchedule')));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  group('testNotificationSlot', () {
    for (final (label, from, to) in [
      (
        'at 09:59:30 stays one minute away, not tomorrow',
        (2026, 7, 2, 9, 59, 30),
        (2026, 7, 2, 10, 0, 30),
      ),
      (
        'at 23:59:30 moves to the next day',
        (2026, 7, 31, 23, 59, 30),
        (2026, 8, 1, 0, 0, 30),
      ),
      (
        'across the spring clock change stays one real minute',
        (2026, 3, 29, 1, 59, 30),
        (2026, 3, 29, 3, 0, 30),
      ),
    ]) {
      test(label, () {
        final paris = tz.getLocation('Europe/Paris');
        final (y, mo, d, h, mi, s) = from;
        final (y2, mo2, d2, h2, mi2, s2) = to;
        final now = tz.TZDateTime(paris, y, mo, d, h, mi, s);
        final slot = testNotificationSlot(now);
        expect(slot, tz.TZDateTime(paris, y2, mo2, d2, h2, mi2, s2));
        expect(slot.difference(now), const Duration(minutes: 1));
      });
    }
  });

  for (final (label, Object? Function() reply) in [
    ('a platform error', () => throw PlatformException(code: 'unavailable')),
    ('an unknown zone name', () => 'Mars/Olympus_Mons'),
  ]) {
    testWidgets(
      'the reminder still schedules when the device zone gives $label',
      (tester) async {
        final schedules = <Map<Object?, Object?>>[];
        final service = await _mockNotifications(
          tester,
          timeZone: () => reply() as String,
          onNotification: (call) {
            if (call.method == 'zonedSchedule') {
              schedules.add(call.arguments as Map<Object?, Object?>);
            }
            return null;
          },
        );

        await service.scheduleDailyReminder();

        expect(schedules.single['timeZoneName'], tz.local.name);
        expect(schedules.single['scheduledDateTime'], endsWith('T09:00:00'));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  }

  group('nextDailyReminder', () {
    test("today's slot when the time is still ahead", () {
      final now = tz.TZDateTime(tz.UTC, 2026, 7, 2, 8, 0);
      expect(
        nextDailyReminder(now, 9, 0),
        tz.TZDateTime(tz.UTC, 2026, 7, 2, 9, 0),
      );
    });

    test('rolls to tomorrow when the slot already passed', () {
      final now = tz.TZDateTime(tz.UTC, 2026, 7, 2, 10, 0);
      expect(
        nextDailyReminder(now, 9, 0),
        tz.TZDateTime(tz.UTC, 2026, 7, 3, 9, 0),
      );
    });

    test('exactly at the slot counts as today (not before → not rolled)', () {
      final now = tz.TZDateTime(tz.UTC, 2026, 7, 2, 9, 0, 0);
      expect(
        nextDailyReminder(now, 9, 0),
        tz.TZDateTime(tz.UTC, 2026, 7, 2, 9, 0),
      );
    });

    test('one second past the slot rolls to tomorrow', () {
      final now = tz.TZDateTime(tz.UTC, 2026, 7, 2, 9, 0, 1);
      expect(
        nextDailyReminder(now, 9, 0),
        tz.TZDateTime(tz.UTC, 2026, 7, 3, 9, 0),
      );
    });

    test('rolls across a month boundary', () {
      final now = tz.TZDateTime(tz.UTC, 2026, 7, 31, 23, 0);
      expect(
        nextDailyReminder(now, 9, 0),
        tz.TZDateTime(tz.UTC, 2026, 8, 1, 9, 0),
      );
    });

    for (final (month, day, elapsed) in [(3, 28, 22), (10, 24, 24)]) {
      test('Paris keeps 09:00 when clocks change after $month/$day', () {
        final paris = tz.getLocation('Europe/Paris');
        final now = tz.TZDateTime(paris, 2026, month, day, 10);
        final next = nextDailyReminder(now, 9, 0);
        expect(next, tz.TZDateTime(paris, 2026, month, day + 1, 9));
        expect(next.difference(now), Duration(hours: elapsed));
      });
    }
  });

  group('streakWarningSlot', () {
    test('uses the scheduling zone for the date and cutoff', () {
      final paris = tz.getLocation('Europe/Paris');
      final instant = DateTime.utc(2026, 7, 2, 18, 30);
      expect(streakWarningSlot(tz.TZDateTime.from(instant, paris), 3), isNull);
      expect(
        streakWarningSlot(tz.TZDateTime.from(instant, tz.UTC), 3),
        isNotNull,
      );
      final nearMidnight = tz.TZDateTime.from(
        DateTime.utc(2026, 7, 2, 22, 30),
        paris,
      );
      expect(
        streakWarningSlot(nearMidnight, 3),
        tz.TZDateTime(paris, 2026, 7, 3, 20),
      );
    });

    test('no streak → skip (null)', () {
      expect(
        streakWarningSlot(tz.TZDateTime(tz.UTC, 2026, 7, 2, 12, 0), 0),
        isNull,
      );
    });

    test('negative streak → skip (null)', () {
      expect(
        streakWarningSlot(tz.TZDateTime(tz.UTC, 2026, 7, 2, 12, 0), -1),
        isNull,
      );
    });

    test('active streak before 8 PM → today at 20:00', () {
      expect(
        streakWarningSlot(tz.TZDateTime(tz.UTC, 2026, 7, 2, 18, 0), 5),
        tz.TZDateTime(tz.UTC, 2026, 7, 2, 20, 0),
      );
    });

    test('active streak already past 8 PM → skip (null)', () {
      expect(
        streakWarningSlot(tz.TZDateTime(tz.UTC, 2026, 7, 2, 21, 0), 5),
        isNull,
      );
    });

    test('exactly at 8 PM still schedules (not before → kept)', () {
      expect(
        streakWarningSlot(tz.TZDateTime(tz.UTC, 2026, 7, 2, 20, 0), 5),
        tz.TZDateTime(tz.UTC, 2026, 7, 2, 20, 0),
      );
    });
  });

  group('StudyNotifSettings', () {
    test('sensible defaults: daily on at 09:00, streak on', () {
      const s = StudyNotifSettings();
      expect(s.dailyReminderEnabled, isTrue);
      expect(s.reminderHour, 9);
      expect(s.reminderMinute, 0);
      expect(s.streakWarningEnabled, isTrue);
      expect(s.reminderTimeLabel, '09:00');
    });

    test('reminderTimeLabel zero-pads hour and minute', () {
      const s = StudyNotifSettings(reminderHour: 7, reminderMinute: 5);
      expect(s.reminderTimeLabel, '07:05');
    });

    test('copyWith changes only the given field', () {
      const s = StudyNotifSettings();
      final updated = s.copyWith(reminderHour: 21, streakWarningEnabled: false);
      expect(updated.reminderHour, 21);
      expect(updated.streakWarningEnabled, isFalse);
      expect(updated.reminderMinute, 0); // untouched
      expect(updated.dailyReminderEnabled, isTrue); // untouched
    });
  });
}
