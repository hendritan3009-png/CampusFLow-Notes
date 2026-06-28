import 'package:flutter_test/flutter_test.dart';
import 'package:projectuastaskmanagement/models/task_model.dart';
import 'package:projectuastaskmanagement/services/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('TaskModel marks upcoming tasks as this week', () {
    final task = TaskModel(
      judulTugas: 'Laporan Praktikum',
      deskripsi: 'Kumpulkan PDF',
      mataKuliah: 'Pemrograman Mobile',
      deadline: DateTime.now().add(const Duration(days: 2)),
      statusSelesai: false,
    );

    expect(task.badgeLabel, 'Minggu Ini');
    expect(task.isActive, true);
  });

  test('NotificationService contains realtime deadline reminder ranges', () {
    expect(NotificationService.reminderOffsets, [
      const Duration(days: 1),
      const Duration(hours: 12),
      const Duration(hours: 6),
      const Duration(hours: 5),
      const Duration(hours: 3),
      const Duration(hours: 2),
      const Duration(hours: 1),
      const Duration(minutes: 50),
      const Duration(minutes: 40),
      const Duration(minutes: 30),
      const Duration(minutes: 20),
      const Duration(minutes: 10),
      const Duration(minutes: 5),
      const Duration(minutes: 4),
      const Duration(minutes: 3),
      const Duration(minutes: 2),
      const Duration(minutes: 1),
      Duration.zero,
    ]);
  });

  test(
    'NotificationService builds deadline voice text from notification text',
    () {
      final task = TaskModel(
        judulTugas: 'Makalah',
        deskripsi: 'Kumpulkan PDF',
        mataKuliah: 'Bahasa Indonesia',
        deadline: DateTime.now().add(const Duration(minutes: 1)),
        statusSelesai: false,
      );

      expect(
        NotificationService.buildSpokenReminder(
          task,
          const Duration(minutes: 1),
        ),
        'Sebentar lagi, tugas Makalah untuk mata kuliah Bahasa Indonesia tinggal '
        'satu menit lagi.',
      );
      expect(
        NotificationService.buildSpokenReminder(task, Duration.zero),
        'Sekarang waktunya mengumpulkan tugas Makalah untuk mata kuliah Bahasa '
        'Indonesia.',
      );
    },
  );

  test(
    'NotificationService delays TTS after custom notification sound',
    () async {
      SharedPreferences.setMockInitialValues({});
      final service = NotificationService();

      expect(service.ttsDelayAfterNotificationSound, Duration.zero);

      await service.setCustomSound(
        uri: 'content://sound/reminder.mp3',
        name: 'reminder.mp3',
        duration: const Duration(seconds: 2),
      );

      expect(
        service.ttsDelayAfterNotificationSound,
        const Duration(milliseconds: 2700),
      );
    },
  );
}
