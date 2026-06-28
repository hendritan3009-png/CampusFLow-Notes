import 'package:flutter/services.dart';

class ReminderSoundSelection {
  const ReminderSoundSelection({
    required this.uri,
    required this.name,
    required this.duration,
  });

  final String uri;
  final String name;
  final Duration duration;
}

class ReminderSoundService {
  static const _channel = MethodChannel('campusflow_notes/reminder_sound');

  Future<ReminderSoundSelection?> pickMp3Sound() async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'pickMp3Sound',
    );
    if (result == null) {
      return null;
    }

    final uri = result['uri'] as String?;
    final name = result['name'] as String?;
    final durationMs = result['durationMs'];
    if (uri == null || uri.trim().isEmpty) {
      return null;
    }

    return ReminderSoundSelection(
      uri: uri,
      name: (name == null || name.trim().isEmpty) ? 'Suara pilihan' : name,
      duration: Duration(milliseconds: durationMs is int ? durationMs : 0),
    );
  }
}
