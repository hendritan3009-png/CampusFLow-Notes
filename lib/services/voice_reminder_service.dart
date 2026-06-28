import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/task_model.dart';

class VoiceReminderService {
  VoiceReminderService({FlutterTts? flutterTts})
    : _flutterTts = flutterTts ?? FlutterTts();

  static const _voiceEnabledKey = 'voice_reminder_enabled';

  final FlutterTts _flutterTts;

  DateTime? _lastSpokenAt;
  int? _lastSpokenTaskId;
  bool _initialized = false;
  Future<void>? _initializing;
  Future<void> _speakQueue = Future<void>.value();
  int _speechGeneration = 0;

  Future<void> initialize() async {
    await _ensureInitialized(force: true);
  }

  Future<bool> isEnabled() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(_voiceEnabledKey) ?? true;
  }

  Future<void> setEnabled(bool value) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_voiceEnabledKey, value);
    if (!value) {
      await stop();
    }
  }

  Future<void> speakDashboardReminder(List<TaskModel> tasks) async {
    if (!await isEnabled()) {
      return;
    }

    final activeTasks =
        tasks
            .where((task) => !task.statusSelesai)
            .where((task) => !task.isOverdue)
            .toList()
          ..sort((a, b) => a.deadline.compareTo(b.deadline));

    if (activeTasks.isEmpty) {
      return;
    }

    final dueToday = activeTasks.where((task) => task.isDueToday).length;
    if (dueToday >= 3) {
      if (_wasRecentlySpoken(-1)) {
        return;
      }

      await _speak(
        'Kamu punya $dueToday tugas yang perlu dikumpulkan hari ini.',
      );
      _markSpoken(-1);
      return;
    }

    final nearest = activeTasks.first;
    final timeLeft = nearest.timeUntilDeadline;
    if (timeLeft.inMinutes <= 0) {
      return;
    }

    if (timeLeft.inHours >= 24) {
      if (nearest.isDueTomorrow && !_wasRecentlySpoken(nearest.id)) {
        await _speak(
          'Jangan lupa, tugas ${nearest.mataKuliah} dikumpulkan besok '
          'pukul ${_spokenTime(nearest.deadline)}.',
        );
        _markSpoken(nearest.id);
      }
      return;
    }

    if (_wasRecentlySpoken(nearest.id)) {
      return;
    }

    if (timeLeft.inHours < 1) {
      await _speak(
        'Sebentar lagi, tugas ${nearest.mataKuliah} tinggal '
        '${timeLeft.inMinutes} menit lagi.',
      );
    } else {
      await _speak(
        'Jangan lupa, tugas ${nearest.mataKuliah} tinggal '
        '${timeLeft.inHours} jam lagi.',
      );
    }

    _markSpoken(nearest.id);
  }

  Future<void> stop() async {
    _speechGeneration++;
    await _flutterTts.stop();
  }

  Future<void> speakNotification(String message, {int? taskId}) async {
    if (!await isEnabled()) {
      return;
    }

    await _speak(message);
    _markSpoken(taskId);
  }

  Future<void> _speak(String message) {
    final normalizedMessage = message.trim();
    if (normalizedMessage.isEmpty) {
      return Future<void>.value();
    }

    final generation = _speechGeneration;
    final next = _speakQueue.then(
      (_) => _speakWithRetry(normalizedMessage, generation),
    );
    _speakQueue = next.catchError((Object error, StackTrace stackTrace) {
      debugPrint('Voice reminder speak error: $error');
    });
    return next;
  }

  Future<void> _speakWithRetry(String message, int generation) async {
    Object? lastError;

    for (var attempt = 0; attempt < 2; attempt++) {
      if (_isSpeechCancelled(generation) || !await isEnabled()) {
        return;
      }

      try {
        await _ensureInitialized(force: attempt > 0);
        if (_isSpeechCancelled(generation)) {
          return;
        }

        await _flutterTts.stop();
        await Future<void>.delayed(const Duration(milliseconds: 120));
        final result = await _flutterTts.speak(message);
        if (!_isSpeakFailure(result)) {
          return;
        }

        lastError = StateError('TTS engine returned $result');
      } catch (error) {
        lastError = error;
      }

      await Future<void>.delayed(const Duration(milliseconds: 300));
    }

    if (lastError != null) {
      throw lastError;
    }
  }

  Future<void> _ensureInitialized({bool force = false}) async {
    if (_initialized && !force) {
      return;
    }

    final activeInitialization = _initializing;
    if (activeInitialization != null) {
      await activeInitialization;
      if (_initialized && !force) {
        return;
      }
    }

    final initialization = _configureTts();
    _initializing = initialization;
    try {
      await initialization;
      _initialized = true;
    } finally {
      if (identical(_initializing, initialization)) {
        _initializing = null;
      }
    }
  }

  Future<void> _configureTts() async {
    await _setPreferredLanguage();
    await _ignoreTtsSetupError(() => _flutterTts.setSpeechRate(0.48));
    await _ignoreTtsSetupError(() => _flutterTts.setPitch(1.0));
    await _ignoreTtsSetupError(() => _flutterTts.setVolume(1));
    await _ignoreTtsSetupError(() => _flutterTts.awaitSpeakCompletion(true));
  }

  Future<void> _setPreferredLanguage() async {
    const languages = ['id-ID', 'id', 'en-US'];

    for (final language in languages) {
      try {
        if (!await _isLanguageAvailable(language)) {
          continue;
        }

        await _flutterTts.setLanguage(language);
        return;
      } catch (error) {
        debugPrint('TTS language $language unavailable: $error');
      }
    }
  }

  Future<bool> _isLanguageAvailable(String language) async {
    try {
      final result = await _languageAvailabilityResult(language);
      return _isTruthyTtsResult(result, defaultValue: true);
    } catch (_) {
      return true;
    }
  }

  Future<Object?> _languageAvailabilityResult(String language) async {
    return await _flutterTts.isLanguageAvailable(language);
  }

  Future<void> _ignoreTtsSetupError(Future<Object?> Function() action) async {
    try {
      await action();
    } catch (error) {
      debugPrint('TTS setup skipped: $error');
    }
  }

  bool _isSpeakFailure(Object? result) {
    return !_isTruthyTtsResult(result, defaultValue: true);
  }

  bool _isTruthyTtsResult(Object? result, {required bool defaultValue}) {
    if (result == null) {
      return defaultValue;
    }
    if (result is String) {
      final normalized = result.trim().toLowerCase();
      return normalized == 'true' || normalized == '1' || normalized == 'yes';
    }
    if (result is bool) {
      return result;
    }
    if (result is num) {
      return result > 0;
    }
    return defaultValue;
  }

  bool _isSpeechCancelled(int generation) {
    return generation != _speechGeneration;
  }

  void _markSpoken(int? taskId) {
    _lastSpokenAt = DateTime.now();
    _lastSpokenTaskId = taskId;
  }

  String _spokenTime(DateTime deadline) {
    if (deadline.minute == 0) {
      return '${deadline.hour} tepat';
    }
    return '${deadline.hour} lewat ${deadline.minute} menit';
  }

  bool _wasRecentlySpoken(int? taskId) {
    final lastSpokenAt = _lastSpokenAt;
    if (lastSpokenAt == null || _lastSpokenTaskId != taskId) {
      return false;
    }

    return DateTime.now().difference(lastSpokenAt) <
        const Duration(minutes: 10);
  }
}
