import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../data/db/database.dart';
import '../data/reminders/reminder_service.dart';
import '../l10n/app_localizations.dart';

/// Reminders handed to the system, which shows them even with the app closed.
class SystemNotifier implements ReminderNotifier {
  SystemNotifier(this.texts);

  final AppLocalizations Function() texts;

  /// Told the id of the reminder that was pressed.
  ValueChanged<int>? onOpen;

  final _plugin = FlutterLocalNotificationsPlugin();

  late final Future<bool> _ready = () async {
    if (!Platform.isAndroid && !Platform.isWindows) return false;
    try {
      return await _plugin.initialize(
            settings: const InitializationSettings(
              android: AndroidInitializationSettings('ic_notification'),
              windows: WindowsInitializationSettings(
                appName: 'IPTV Reader',
                appUserModelId: 'ri389.IPTVReader',
                guid: '6f0c1d5e-3f0b-4b52-9a55-6d3a5a0f7c21',
              ),
            ),
            onDidReceiveNotificationResponse: (r) => _open(r.payload),
          ) ??
          false;
    } catch (e) {
      debugPrint('Notifications unavailable: ${e.runtimeType}');
      return false;
    }
  }();

  void _open(String? payload) {
    final id = int.tryParse(payload ?? '');
    if (id != null) onOpen?.call(id);
  }

  /// Starts listening; tells which reminder opened the app, if one did.
  Future<void> start() async {
    if (!await _ready) return;
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) _open(launch!.notificationResponse?.payload);
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  @override
  Future<bool> prepare() async {
    if (!await _ready) return false;
    return await _android?.requestNotificationsPermission() ?? true;
  }

  @override
  Future<void> introduce(ReminderRow r) async {
    if (!Platform.isWindows || !await _ready) return;
    try {
      await _plugin.show(
        id: r.id,
        title: texts().reminderAdded,
        body: '${r.title}, ${r.channelName}',
        payload: '${r.id}',
        notificationDetails: const NotificationDetails(windows: WindowsNotificationDetails()),
      );
    } catch (e) {
      debugPrint('Notification not shown: ${e.runtimeType}');
    }
  }

  @override
  Future<void> schedule(ReminderRow r) async {
    if (!await _ready || !r.startAt.isAfter(DateTime.now())) return;
    final l = texts();
    // Android may refuse the exact time, then shows it a few minutes around.
    final exact = await _android?.canScheduleExactNotifications() ?? true;
    try {
      await _plugin.zonedSchedule(
        id: r.id,
        title: l.reminderDue(r.title),
        body: r.channelName,
        payload: '${r.id}',
        scheduledDate: tz.TZDateTime.from(r.startAt, tz.UTC),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'reminders',
            l.reminders,
            importance: Importance.high,
            priority: Priority.high,
            category: AndroidNotificationCategory.reminder,
          ),
          windows: const WindowsNotificationDetails(),
        ),
        androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (e) {
      debugPrint('Reminder not planned: ${e.runtimeType}');
    }
  }

  @override
  Future<void> cancel(int id) async {
    if (!await _ready) return;
    try {
      await _plugin.cancel(id: id);
    } catch (e) {
      debugPrint('Reminder not cancelled: ${e.runtimeType}');
    }
  }
}
