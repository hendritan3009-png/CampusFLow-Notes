import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/task_model.dart';

class NotificationService {
  NotificationService({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const _channelId = 'smart_deadline_reminder';
  static const _channelName = 'Smart Deadline Reminder';
  static const _channelDescription = 'Reminder otomatis untuk deadline tugas.';
  static const _customSoundUriKey = 'custom_deadline_sound_uri';
  static const _customSoundNameKey = 'custom_deadline_sound_name';
  static const _customSoundDurationMsKey = 'custom_deadline_sound_duration_ms';
  static const _customSoundVersionKey = 'custom_deadline_sound_version';
  static const _customSoundDelayPadding = Duration(milliseconds: 700);
  static const _fallbackCustomSoundDelay = Duration(seconds: 3);
  static const _maxCustomSoundDelay = Duration(seconds: 12);

  static const reminderOffsets = [
    Duration(days: 1),
    Duration(hours: 12),
    Duration(hours: 6),
    Duration(hours: 5),
    Duration(hours: 3),
    Duration(hours: 2),
    Duration(hours: 1),
    Duration(minutes: 50),
    Duration(minutes: 40),
    Duration(minutes: 30),
    Duration(minutes: 20),
    Duration(minutes: 10),
    Duration(minutes: 5),
    Duration(minutes: 4),
    Duration(minutes: 3),
    Duration(minutes: 2),
    Duration(minutes: 1),
    Duration.zero,
  ];

  final FlutterLocalNotificationsPlugin _plugin;
  String? _customSoundUri;
  String? _customSoundName;
  Duration _customSoundDuration = Duration.zero;
  int _customSoundVersion = 0;
  bool _customSoundEnabled = false;
  bool _initialized = false;

  String? get customSoundName => _customSoundName;

  bool get hasCustomSound =>
      _customSoundUri != null && _customSoundUri!.trim().isNotEmpty;

  bool get hasActiveCustomSound => _customSoundEnabled && hasCustomSound;

  Duration get ttsDelayAfterNotificationSound {
    if (!hasActiveCustomSound) {
      return Duration.zero;
    }

    final soundDuration = _customSoundDuration;
    if (soundDuration <= Duration.zero) {
      return _fallbackCustomSoundDelay;
    }

    final delay = soundDuration + _customSoundDelayPadding;
    if (delay > _maxCustomSoundDelay) {
      return _maxCustomSoundDelay;
    }
    return delay;
  }

  Future<void> initialize() async {
    if (_initialized) {
      return;
    }

    await _configureLocalTimezone();
    await _loadCustomSoundPreference();

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const settings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
      macOS: darwinSettings,
    );

    await _plugin.initialize(settings);
    await _requestPermissions();
    _initialized = true;
  }

  Future<void> scheduleSmartReminders(TaskModel task) async {
    final taskId = task.id;
    if (taskId == null || task.statusSelesai) {
      return;
    }

    await cancelTaskReminders(taskId);

    final now = DateTime.now();
    for (var index = 0; index < reminderOffsets.length; index++) {
      final offset = reminderOffsets[index];
      final scheduledAt = task.deadline.subtract(offset);
      if (!scheduledAt.isAfter(now)) {
        continue;
      }

      await _plugin.zonedSchedule(
        _notificationId(taskId, index),
        buildReminderTitle(offset),
        buildReminderBody(task, offset),
        tz.TZDateTime.from(scheduledAt, tz.local),
        _notificationDetails(),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: 'task:$taskId',
      );
    }
  }

  Future<void> cancelTaskReminders(int taskId) async {
    for (var index = 0; index < reminderOffsets.length; index++) {
      await _plugin.cancel(_notificationId(taskId, index));
    }
  }

  Future<void> cancelAll() => _plugin.cancelAll();

  void setCustomSoundEnabled(bool value) {
    _customSoundEnabled = value;
  }

  Future<void> setCustomSound({
    required String uri,
    required String name,
    required Duration duration,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    final version = DateTime.now().millisecondsSinceEpoch;

    await preferences.setString(_customSoundUriKey, uri);
    await preferences.setString(_customSoundNameKey, name);
    await preferences.setInt(
      _customSoundDurationMsKey,
      duration.inMilliseconds,
    );
    await preferences.setInt(_customSoundVersionKey, version);

    _customSoundUri = uri;
    _customSoundName = name;
    _customSoundDuration = duration;
    _customSoundVersion = version;
  }

  Future<void> clearCustomSound() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_customSoundUriKey);
    await preferences.remove(_customSoundNameKey);
    await preferences.remove(_customSoundDurationMsKey);
    await preferences.remove(_customSoundVersionKey);

    _customSoundUri = null;
    _customSoundName = null;
    _customSoundDuration = Duration.zero;
    _customSoundVersion = 0;
  }

  Future<void> waitForNotificationSoundBeforeTts() async {
    final delay = ttsDelayAfterNotificationSound;
    if (delay <= Duration.zero) {
      return;
    }

    await Future<void>.delayed(delay);
  }

  Future<void> showDeadlineReminder(TaskModel task, Duration offset) async {
    final taskId = task.id;
    if (taskId == null) {
      return;
    }

    final reminderIndex = reminderOffsets.indexOf(offset);
    if (reminderIndex < 0) {
      return;
    }

    final notificationId = _notificationId(taskId, reminderIndex);
    await _plugin.cancel(notificationId);
    await _plugin.show(
      notificationId,
      buildReminderTitle(offset),
      buildReminderBody(task, offset),
      _notificationDetails(),
      payload: 'task:$taskId',
    );
  }

  static int _notificationId(int taskId, int index) => taskId * 100 + index;

  NotificationDetails _notificationDetails() {
    final android = AndroidNotificationDetails(
      _androidChannelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.max,
      priority: Priority.high,
      ticker: 'deadline',
      playSound: true,
      sound: hasActiveCustomSound
          ? UriAndroidNotificationSound(_customSoundUri!)
          : null,
    );

    const darwin = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    return NotificationDetails(android: android, iOS: darwin, macOS: darwin);
  }

  String get _androidChannelId {
    if (!hasActiveCustomSound) {
      return _channelId;
    }

    return '$_channelId.custom.$_customSoundVersion';
  }

  static String buildReminderTitle(Duration offset) {
    if (offset == Duration.zero) {
      return 'Deadline Sekarang';
    }

    return 'Pengingat Deadline';
  }

  static String buildReminderBody(TaskModel task, Duration offset) {
    final taskName = _notificationTaskName(task);

    if (offset == Duration.zero) {
      return '$taskName sudah masuk deadline.';
    }
    if (offset.inDays == 1) {
      return '$taskName tinggal 1 hari lagi.';
    }
    if (offset.inHours >= 1) {
      return '$taskName tinggal ${offset.inHours} jam lagi.';
    }
    return '$taskName tinggal ${offset.inMinutes} menit lagi.';
  }

  static String buildSpokenReminder(TaskModel task, Duration offset) {
    final taskName = _spokenTaskName(task);

    if (offset == Duration.zero) {
      return 'Sekarang waktunya mengumpulkan $taskName.';
    }
    if (offset.inDays == 1) {
      return 'Jangan lupa, $taskName dikumpulkan besok.';
    }
    if (offset.inHours >= 1) {
      return 'Jangan lupa, $taskName tinggal '
          '${_spokenNumber(offset.inHours)} jam lagi.';
    }
    return 'Sebentar lagi, $taskName tinggal '
        '${_spokenNumber(offset.inMinutes)} menit lagi.';
  }

  static String _notificationTaskName(TaskModel task) {
    final title = task.judulTugas.trim();
    if (title.isEmpty) {
      return 'Tugas ${task.mataKuliah}';
    }

    return 'Tugas $title untuk ${task.mataKuliah}';
  }

  static String _spokenTaskName(TaskModel task) {
    final title = task.judulTugas.trim();
    if (title.isEmpty) {
      return 'tugas mata kuliah ${task.mataKuliah}';
    }

    return 'tugas $title untuk mata kuliah ${task.mataKuliah}';
  }

  static String _spokenNumber(int value) {
    return switch (value) {
      1 => 'satu',
      2 => 'dua',
      3 => 'tiga',
      4 => 'empat',
      5 => 'lima',
      6 => 'enam',
      7 => 'tujuh',
      8 => 'delapan',
      9 => 'sembilan',
      10 => 'sepuluh',
      11 => 'sebelas',
      12 => 'dua belas',
      20 => 'dua puluh',
      30 => 'tiga puluh',
      40 => 'empat puluh',
      50 => 'lima puluh',
      _ => value.toString(),
    };
  }

  Future<void> _loadCustomSoundPreference() async {
    final preferences = await SharedPreferences.getInstance();
    _customSoundUri = preferences.getString(_customSoundUriKey);
    _customSoundName = preferences.getString(_customSoundNameKey);
    _customSoundDuration = Duration(
      milliseconds: preferences.getInt(_customSoundDurationMsKey) ?? 0,
    );
    _customSoundVersion = preferences.getInt(_customSoundVersionKey) ?? 0;
  }

  Future<void> _configureLocalTimezone() async {
    tz_data.initializeTimeZones();

    if (kIsWeb || Platform.isLinux) {
      return;
    }

    try {
      final Object timezone = await FlutterTimezone.getLocalTimezone();
      final timezoneName = timezone is String
          ? timezone
          : (timezone as dynamic).identifier as String;
      tz.setLocalLocation(tz.getLocation(timezoneName));
    } catch (_) {
      tz.setLocalLocation(tz.UTC);
    }
  }

  Future<void> _requestPermissions() async {
    if (kIsWeb) {
      return;
    }

    if (Platform.isAndroid) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await android?.requestNotificationsPermission();
      await android?.requestExactAlarmsPermission();
    }

    if (Platform.isIOS) {
      await _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    }
  }
}
