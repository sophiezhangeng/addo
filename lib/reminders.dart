import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// When the weekly "time to play" reminder fires.
@immutable
class ReminderSettings {
  const ReminderSettings({
    this.enabled = false,
    this.weekday = DateTime.saturday,
    this.hour = 10,
    this.minute = 0,
  });

  final bool enabled;

  /// 1 = Monday … 7 = Sunday, like [DateTime.weekday].
  final int weekday;
  final int hour;
  final int minute;

  static const dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  String get dayName => dayNames[weekday - 1];

  String timeLabel(BuildContext context) =>
      TimeOfDay(hour: hour, minute: minute).format(context);

  /// For the menu, e.g. "Sat · 10:00 AM" or "Off".
  String label(BuildContext context) =>
      enabled ? '$dayName · ${timeLabel(context)}' : 'Off';

  ReminderSettings copyWith(
          {bool? enabled, int? weekday, int? hour, int? minute}) =>
      ReminderSettings(
        enabled: enabled ?? this.enabled,
        weekday: weekday ?? this.weekday,
        hour: hour ?? this.hour,
        minute: minute ?? this.minute,
      );
}

/// Schedules the weekly reminder. Tests swap in [MemoryReminders].
abstract class ReminderService {
  Future<ReminderSettings> load();

  /// Saves [settings] and (re)schedules the reminder. Returns false when
  /// the player turned reminders on but the system refused permission.
  Future<bool> save(ReminderSettings settings, {String? nextUp});

  /// Re-schedules with fresh text (e.g. the level that's up next).
  Future<void> refresh({String? nextUp});
}

ReminderService reminders = LocalReminderService();

/// Reminder text. [nextUp] is like "Unit 2 · Level 3".
String reminderBody(String? nextUp) => nextUp == null
    ? 'A calm puzzle break is waiting for you 🧮'
    : '$nextUp is waiting for you. A few calm puzzles? 🧮';

/// Real local notifications via flutter_local_notifications.
class LocalReminderService implements ReminderService {
  static const _kEnabled = 'reminder_enabled';
  static const _kWeekday = 'reminder_weekday';
  static const _kHour = 'reminder_hour';
  static const _kMinute = 'reminder_minute';
  static const _id = 1;

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  Future<void> _init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } catch (_) {
      // Unknown zone: tz.local stays UTC. The reminder still fires weekly,
      // just possibly at a shifted hour.
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          // Ask only when the player turns reminders on.
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _ready = true;
  }

  @override
  Future<ReminderSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    return ReminderSettings(
      enabled: prefs.getBool(_kEnabled) ?? false,
      weekday: prefs.getInt(_kWeekday) ?? DateTime.saturday,
      hour: prefs.getInt(_kHour) ?? 10,
      minute: prefs.getInt(_kMinute) ?? 0,
    );
  }

  Future<bool> _askPermission() async {
    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) {
      return await ios.requestPermissions(alert: true, sound: true) ?? false;
    }
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    return true;
  }

  @override
  Future<bool> save(ReminderSettings settings, {String? nextUp}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kEnabled, settings.enabled);
    await prefs.setInt(_kWeekday, settings.weekday);
    await prefs.setInt(_kHour, settings.hour);
    await prefs.setInt(_kMinute, settings.minute);
    try {
      await _init();
      if (settings.enabled && !await _askPermission()) return false;
      await _schedule(settings, nextUp);
      return true;
    } catch (_) {
      return !settings.enabled;
    }
  }

  @override
  Future<void> refresh({String? nextUp}) async {
    try {
      final settings = await load();
      if (!settings.enabled) return;
      await _init();
      await _schedule(settings, nextUp);
    } catch (_) {
      // Never let a reminder problem get in the way of playing.
    }
  }

  Future<void> _schedule(ReminderSettings s, String? nextUp) async {
    await _plugin.cancelAll();
    if (!s.enabled) return;
    await _plugin.zonedSchedule(
      id: _id,
      title: 'Time for your weekly Addo',
      body: reminderBody(nextUp),
      scheduledDate: nextOccurrence(s, tz.TZDateTime.now(tz.local)),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'weekly_reminder',
          'Weekly reminder',
          channelDescription: 'A gentle weekly nudge to play Addo',
        ),
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
    );
  }
}

/// The next time after [now] that falls on the reminder's day and time.
tz.TZDateTime nextOccurrence(ReminderSettings s, tz.TZDateTime now) {
  for (var i = 0; i <= 7; i++) {
    final t = tz.TZDateTime(
        now.location, now.year, now.month, now.day + i, s.hour, s.minute);
    if (t.weekday == s.weekday && t.isAfter(now)) return t;
  }
  return tz.TZDateTime(
      now.location, now.year, now.month, now.day + 7, s.hour, s.minute);
}

/// Keeps settings in memory and schedules nothing. For tests.
class MemoryReminders implements ReminderService {
  ReminderSettings settings = const ReminderSettings();
  bool allowed = true;

  @override
  Future<ReminderSettings> load() async => settings;

  @override
  Future<bool> save(ReminderSettings s, {String? nextUp}) async {
    settings = s;
    return !s.enabled || allowed;
  }

  @override
  Future<void> refresh({String? nextUp}) async {}
}

/// The "Weekly reminder" dialog. Returns the saved settings, or null.
Future<ReminderSettings?> showReminderDialog(
  BuildContext context, {
  required ReminderSettings current,
  String? nextUp,
}) async {
  final chosen = await showDialog<ReminderSettings>(
    context: context,
    builder: (_) => _ReminderDialog(initial: current),
  );
  if (chosen == null || !context.mounted) return null;
  final ok = await reminders.save(chosen, nextUp: nextUp);
  if (!context.mounted) return chosen;
  final messenger = ScaffoldMessenger.of(context);
  if (!ok) {
    await reminders.save(chosen.copyWith(enabled: false));
    messenger.showSnackBar(const SnackBar(
      content: Text('Notifications are off for Addo. '
          'Turn them on in your phone\'s Settings, then try again.'),
    ));
    return chosen.copyWith(enabled: false);
  }
  messenger.showSnackBar(SnackBar(
    content: Text(chosen.enabled
        ? 'See you every ${chosen.dayName} at ${chosen.timeLabel(context)} 🌸'
        : 'Weekly reminder turned off.'),
  ));
  return chosen;
}

class _ReminderDialog extends StatefulWidget {
  const _ReminderDialog({required this.initial});

  final ReminderSettings initial;

  @override
  State<_ReminderDialog> createState() => _ReminderDialogState();
}

class _ReminderDialogState extends State<_ReminderDialog> {
  late ReminderSettings _s =
      widget.initial.enabled ? widget.initial : widget.initial.copyWith(enabled: true);

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _s.hour, minute: _s.minute),
    );
    if (picked != null) {
      setState(() => _s = _s.copyWith(hour: picked.hour, minute: picked.minute));
    }
  }

  @override
  Widget build(BuildContext context) {
    final on = _s.enabled;
    return AlertDialog(
      key: const ValueKey('reminder-dialog'),
      title: const Text('Weekly reminder'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            key: const ValueKey('reminder-switch'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Remind me to play'),
            value: on,
            onChanged: (v) => setState(() => _s = _s.copyWith(enabled: v)),
          ),
          const SizedBox(height: 8),
          Opacity(
            opacity: on ? 1 : 0.4,
            child: IgnorePointer(
              ignoring: !on,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (var d = 1; d <= 7; d++)
                        ChoiceChip(
                          key: ValueKey('reminder-day-$d'),
                          label: Text(ReminderSettings.dayNames[d - 1]),
                          selected: _s.weekday == d,
                          showCheckmark: false,
                          onSelected: (_) =>
                              setState(() => _s = _s.copyWith(weekday: d)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    key: const ValueKey('reminder-time'),
                    onPressed: _pickTime,
                    icon: const Icon(Icons.schedule),
                    label: Text(_s.timeLabel(context)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('reminder-save'),
          onPressed: () => Navigator.of(context).pop(_s),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
