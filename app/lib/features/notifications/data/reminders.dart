import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../pantry/domain/pantry_item.dart';
import '../domain/reminder_plan.dart';

/// What the user did with a reminder: tapped it, or pressed one of its buttons.
typedef ReminderTap = ({String? itemId, String? action}); // action: 'used', 'waste' or null

/// The user's reminder choices, kept on this phone.
class ReminderSettings {
  static const _on = 'reminders_on', _hour = 'reminder_hour', _asked = 'reminders_asked';

  Future<bool> enabled() async => (await SharedPreferences.getInstance()).getBool(_on) ?? true;
  Future<int> hour() async => (await SharedPreferences.getInstance()).getInt(_hour) ?? 8;
  Future<void> setEnabled(bool v) async => (await SharedPreferences.getInstance()).setBool(_on, v);
  Future<void> setHour(int h) async => (await SharedPreferences.getInstance()).setInt(_hour, h);
  Future<bool> asked() async => (await SharedPreferences.getInstance()).getBool(_asked) ?? false;
  Future<void> markAsked() async => (await SharedPreferences.getInstance()).setBool(_asked, true);
}

abstract class Reminders {
  /// Taps and button presses, including the one that opened the app.
  Stream<ReminderTap> get taps;
  Future<void> start();

  /// Replaces every scheduled reminder with ones for these items.
  Future<void> schedule(List<PantryItem> items);

  /// Shows a reminder now, about the item expiring soonest, so the user can check it works.
  /// False if notifications are not allowed.
  Future<bool> sendTest(List<PantryItem> items);
}

/// Does nothing: the web, tests and previews.
class NoReminders implements Reminders {
  @override
  Stream<ReminderTap> get taps => const Stream.empty();
  @override
  Future<void> start() async {}
  @override
  Future<void> schedule(List<PantryItem> items) async {}
  @override
  Future<bool> sendTest(List<PantryItem> items) async => false;
}

/// Malaysian time. Asia/Kuala_Lumpur is only an alias of this zone (same UTC+8, no DST),
/// and the slim `latest` tz database leaves aliases out.
const reminderZone = 'Asia/Singapore';

class LocalReminders implements Reminders {
  LocalReminders([ReminderSettings? settings]) : _settings = settings ?? ReminderSettings();
  final ReminderSettings _settings;
  final _plugin = FlutterLocalNotificationsPlugin();
  final _taps = StreamController<ReminderTap>.broadcast();
  bool _started = false;
  static const _category = 'expiry';

  @override
  Stream<ReminderTap> get taps => _taps.stream;

  ReminderTap _read(NotificationResponse r) => (
    itemId: (r.payload ?? '').isEmpty ? null : r.payload,
    action: r.actionId,
  );

  @override
  Future<void> start() async {
    if (_started || kIsWeb) return;
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation(reminderZone));
    await _plugin.initialize(
      settings: InitializationSettings(
        android: const AndroidInitializationSettings('ic_notification'), // res/drawable
        iOS: DarwinInitializationSettings(
          // Asked later, with context, not on first launch.
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          notificationCategories: [
            DarwinNotificationCategory(_category, actions: [
              DarwinNotificationAction.plain('used', 'Used it',
                  options: {DarwinNotificationActionOption.foreground}),
              DarwinNotificationAction.plain('waste', 'Threw it away…',
                  options: {DarwinNotificationActionOption.foreground}),
            ]),
          ],
        ),
      ),
      onDidReceiveNotificationResponse: (r) => _taps.add(_read(r)),
    );
    _started = true; // only once it worked, so a failed start is tried again
    final launch = await _plugin.getNotificationAppLaunchDetails();
    final r = launch?.notificationResponse;
    if (launch?.didNotificationLaunchApp == true && r != null) {
      // After this frame, so the app's listener is attached.
      Timer.run(() => _taps.add(_read(r)));
    }
  }

  Future<bool> _ask() async {
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(alert: true, sound: true) ??
        await android?.requestNotificationsPermission() ??
        true;
  }

  NotificationDetails _details({required bool actions}) => NotificationDetails(
    android: AndroidNotificationDetails(
      'expiry',
      'Expiry reminders',
      channelDescription: 'A nudge the day before food expires',
      actions: actions
          ? const [
              AndroidNotificationAction('used', 'Used it', showsUserInterface: true),
              AndroidNotificationAction('waste', 'Threw it away…', showsUserInterface: true),
            ]
          : null,
    ),
    iOS: DarwinNotificationDetails(categoryIdentifier: actions ? _category : null),
  );

  @override
  Future<bool> sendTest(List<PantryItem> items) async {
    if (kIsWeb) return false;
    await start();
    if (!await _ask()) return false;
    // The real wording for the item expiring soonest, else a generic one.
    final sorted = [...items]..sort((a, b) => a.daysLeft.compareTo(b.daysLeft));
    final item = sorted.where((i) => i.daysLeft >= 0).firstOrNull ?? sorted.firstOrNull;
    // Wording for anything due within two weeks; otherwise a generic line.
    final r = item == null ? null : planReminders([item], DateTime.now()).firstOrNull;
    await _plugin.show(
      id: 999,
      title: r?.title ?? 'Expiry reminders are on',
      body: r?.body ?? "We'll nudge you the day before food expires.",
      payload: r?.itemId,
      notificationDetails: _details(actions: r?.itemId != null),
    );
    return true;
  }

  Future<bool> _askOnce() async {
    if (await _settings.asked()) return true;
    await _settings.markAsked();
    return _ask();
  }

  @override
  Future<void> schedule(List<PantryItem> items) async {
    if (kIsWeb) return;
    await start();
    await _plugin.cancelAll();
    if (!await _settings.enabled()) return;
    final plan = planReminders(items, DateTime.now());
    if (plan.isEmpty || !await _askOnce()) return;
    final hour = await _settings.hour();
    final now = tz.TZDateTime.now(tz.local);
    for (final (n, r) in plan.indexed) {
      final at = tz.TZDateTime(tz.local, r.day.year, r.day.month, r.day.day, hour);
      if (!at.isAfter(now)) continue;
      await _plugin.zonedSchedule(
        id: n,
        title: r.title,
        body: r.body,
        payload: r.itemId,
        scheduledDate: at,
        // Inexact is fine for a morning nudge and needs no exact-alarm permission.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        notificationDetails: _details(actions: r.itemId != null),
      );
    }
  }
}
