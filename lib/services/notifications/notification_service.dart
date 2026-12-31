import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart'
    show MethodChannel, MissingPluginException, PlatformException;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'notification_schedule.dart';

/// A reminder in the interface language, with the name and description of
/// its Android channel, shown in the system notification settings (UI-02).
typedef _ReminderText = ({
  String title,
  String body,
  String channelName,
  String channelDescription,
});

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static final _taps = StreamController<void>.broadcast();

  /// A notification touched while the app runs: the app opens Today (REM-21).
  static Stream<void> get taps => _taps.stream;

  static const _dailyReminderId = 1;
  static const _streakWarningId = 2;

  /// The test notification has its own slot: it never replaces, re-enables or
  /// cancels the daily reminder (M11).
  static const _testNotificationId = 3;

  static const _studyChannelId = 'study_reminders';
  static const _streakChannelId = 'streak_alerts';

  /// The plugin's error code when SCHEDULE_EXACT_ALARM is not granted.
  static const _exactAlarmsRefused = 'exact_alarms_not_permitted';

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  final _scheduleGenerations = <int, int>{};
  final _platformOperations = <int, Future<void>>{};
  final _notificationLocales = <String, Map<String, dynamic>>{};

  Future<_ReminderText> _reminderText(Locale? locale, {int? streakDays}) async {
    final language = switch (locale?.languageCode) {
      'en' => 'en',
      'ko' => 'ko',
      _ => 'fr',
    };
    final strings = _notificationLocales[language] ??=
        await const RootBundleAssetLoader().load(
          'assets/translations',
          Locale(language),
        ) ??
        (throw StateError('Missing notification copy for $language'));
    if (streakDays == null) {
      return (
        title: strings['notifications.daily_title'] as String,
        body: strings['notifications.daily_body'] as String,
        channelName: strings['notifications.daily_channel_name'] as String,
        channelDescription:
            strings['notifications.daily_channel_description'] as String,
      );
    }
    return (
      title: strings['notifications.streak_title'] as String,
      body: (strings['notifications.streak_body'] as String).replaceAll(
        '{days}',
        '$streakDays',
      ),
      channelName: strings['notifications.streak_channel_name'] as String,
      channelDescription:
          strings['notifications.streak_channel_description'] as String,
    );
  }

  Future<tz.TZDateTime> _nowForScheduling() async {
    const channel = MethodChannel('ponderin/device_time_zone');
    var location = tz.local;
    try {
      final name = await channel.invokeMethod<String>('get');
      if (name != null) location = tz.getLocation(name);
    } on MissingPluginException {
      // Hosts without mobile scheduling use the configured fallback.
    } on PlatformException {
      // The configured fallback remains available.
    } on tz.LocationNotFoundException {
      // The bundled zone database may lag a newly added platform zone.
    }
    return tz.TZDateTime.now(location);
  }

  Future<void> init() async {
    if (_initialized) return;
    tz_data.initializeTimeZones();

    const android = AndroidInitializationSettings('ic_notification');
    const iOS = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    await _plugin.initialize(
      const InitializationSettings(android: android, iOS: iOS),
      onDidReceiveNotificationResponse: _onTapped,
    );
    _initialized = true;
  }

  // Returns true if the user granted permission (either platform).
  Future<bool> requestPermissions() async {
    var granted = false;

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      final ok = await android.requestNotificationsPermission();
      // Request exact alarms separately (Android 12+; the plugin answers true
      // below). A refusal leaves the reminders approximate: not a grant (M12).
      bool? exact;
      try {
        exact = await android.requestExactAlarmsPermission();
      } on PlatformException {
        // Another permission request is still open: nothing was granted.
      }
      granted = ok == true && exact == true;
    }

    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios != null) {
      final ok = await ios.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      granted = ok ?? false;
    }

    return granted;
  }

  /// False when Android refuses exact alarms: the daily reminder and the
  /// streak warning are then approximate. An unknown answer, or a platform
  /// without this permission, counts as allowed.
  Future<bool> exactAlarmsAllowed() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return await android?.canScheduleExactNotifications() ?? true;
  }

  // ─── Daily study reminder ─────────────────────────────────────────────────

  Future<void> scheduleDailyReminder({
    int hour = 9,
    int minute = 0,
    Locale? locale,
  }) => _schedule(
    _dailyReminderId,
    (now) => nextDailyReminder(now, hour, minute),
    () => _reminderText(locale),
    _scheduleDailyReminder,
  );

  Future<void> _scheduleDailyReminder(
    tz.TZDateTime next,
    _ReminderText text,
  ) async {
    await _scheduleExactOrApproximate(
      (mode) => _plugin.zonedSchedule(
        _dailyReminderId,
        text.title,
        text.body,
        next,
        NotificationDetails(
          android: AndroidNotificationDetails(
            _studyChannelId,
            text.channelName,
            channelDescription: text.channelDescription,
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
        ),
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
        androidScheduleMode: mode,
      ),
    );
  }

  // ─── Test notification ────────────────────────────────────────────────────

  /// Schedules a one-off notice in one minute, in its own slot, with the daily
  /// reminder's text. Returns false when Android has notifications turned off
  /// for the app or refuses the exact alarm, or when [cancelAll] supersedes the
  /// request, so the screen never reports a test that will not come (M11, M12).
  Future<bool> scheduleTestNotification({Locale? locale}) async {
    final generation = _invalidate(_testNotificationId);
    bool current() => _scheduleGenerations[_testNotificationId] == generation;
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    // Only a clear "off" blocks: an unknown answer keeps the exact-alarm check.
    if (await android?.areNotificationsEnabled() == false) return false;
    final now = await _nowForScheduling();
    final text = await _reminderText(locale);
    var scheduled = false;
    await _orderPlatformOperation(_testNotificationId, () async {
      if (!current()) return;
      try {
        await _plugin.zonedSchedule(
          _testNotificationId,
          text.title,
          text.body,
          testNotificationSlot(now),
          NotificationDetails(
            android: AndroidNotificationDetails(
              _studyChannelId,
              text.channelName,
              channelDescription: text.channelDescription,
              importance: Importance.high,
              priority: Priority.high,
            ),
            iOS: const DarwinNotificationDetails(
              presentAlert: true,
              presentBadge: false,
              presentSound: true,
            ),
          ),
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        );
        scheduled = true;
      } on PlatformException {
        // SCHEDULE_EXACT_ALARM refused (Android 12+), or any other platform
        // refusal: the screen says so.
      }
    });
    return scheduled;
  }

  // ─── Streak-at-risk warning ───────────────────────────────────────────────

  // Schedules a one-off warning for today at 20:00 if the user has a streak
  // and hasn't studied yet. Call after app launch / profile load. 20:00 leaves
  // an approximate alarm four hours before the midnight its text announces.
  Future<void> scheduleStreakWarning(int streakDays, {Locale? locale}) =>
      _schedule(
        _streakWarningId,
        (now) => streakWarningSlot(now, streakDays),
        () => _reminderText(locale, streakDays: streakDays),
        _scheduleStreakWarning,
      );

  Future<void> _scheduleStreakWarning(
    tz.TZDateTime warning,
    _ReminderText text,
  ) async {
    await _scheduleExactOrApproximate(
      (mode) => _plugin.zonedSchedule(
        _streakWarningId,
        text.title,
        text.body,
        warning,
        NotificationDetails(
          android: AndroidNotificationDetails(
            _streakChannelId,
            text.channelName,
            channelDescription: text.channelDescription,
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: false,
            presentSound: true,
          ),
        ),
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        androidScheduleMode: mode,
      ),
    );
  }

  /// Schedules a reminder at the exact time or, when Android refuses exact
  /// alarms, at an approximate one: late beats never (Thomas's choice of
  /// 21 December 2026, V1-14).
  Future<void> _scheduleExactOrApproximate(
    Future<void> Function(AndroidScheduleMode mode) schedule,
  ) async {
    try {
      try {
        await schedule(AndroidScheduleMode.exactAllowWhileIdle);
      } on PlatformException catch (error) {
        if (error.code != _exactAlarmsRefused) rethrow;
        await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
      }
    } on PlatformException {
      // Any other platform refusal: the reminder is skipped.
    }
  }

  int _invalidate(int id) => _scheduleGenerations.update(
    id,
    (generation) => generation + 1,
    ifAbsent: () => 1,
  );

  Future<void> _schedule(
    int id,
    tz.TZDateTime? Function(tz.TZDateTime) nextSlot,
    Future<_ReminderText> Function() loadText,
    Future<void> Function(tz.TZDateTime, _ReminderText) write,
  ) async {
    final generation = _invalidate(id);
    bool current() => _scheduleGenerations[id] == generation;
    await _orderPlatformOperation(id, () async {
      if (current()) await _plugin.cancel(id);
    });
    if (!current()) return;

    // Resolve the zone outside the platform queue. Cancel and subsequent
    // requests remain usable if this reply is slow or never arrives.
    final now = await _nowForScheduling();
    if (!current()) return;
    final slot = nextSlot(now);
    if (slot == null) return;
    final text = await loadText();
    if (!current()) return;
    await _orderPlatformOperation(id, () async {
      if (current()) await write(slot, text);
    });
  }

  Future<void> _orderPlatformOperation(int id, Future<void> Function() action) {
    final operation = (_platformOperations[id] ?? Future<void>.value()).then(
      (_) => action(),
    );
    _trackPlatformOperation(operation, [id]);
    return operation;
  }

  void _trackPlatformOperation(Future<void> operation, List<int> ids) {
    late final Future<void> settled;
    void release() {
      for (final id in ids) {
        if (identical(_platformOperations[id], settled)) {
          _platformOperations.remove(id);
        }
      }
    }

    settled = operation.then<void>(
      (_) => release(),
      onError: (Object _, StackTrace _) => release(),
    );
    for (final id in ids) {
      _platformOperations[id] = settled;
    }
  }

  Future<void> _cancel(int id) {
    _invalidate(id);
    return _orderPlatformOperation(id, () => _plugin.cancel(id));
  }

  Future<void> cancelDailyReminder() => _cancel(_dailyReminderId);
  Future<void> cancelStreakWarning() => _cancel(_streakWarningId);

  Future<void> cancelAll() {
    _invalidate(_dailyReminderId);
    _invalidate(_streakWarningId);
    _invalidate(_testNotificationId);
    final operation = Future.wait(
      _platformOperations.values,
    ).then((_) => _plugin.cancelAll());
    _trackPlatformOperation(operation, const [
      _dailyReminderId,
      _streakWarningId,
      _testNotificationId,
    ]);
    return operation;
  }

  void _onTapped(NotificationResponse response) => _taps.add(null);
}
