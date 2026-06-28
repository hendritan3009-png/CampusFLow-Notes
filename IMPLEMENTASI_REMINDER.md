# Implementasi CampusFlow Notes

Dokumen ini merangkum fitur Smart Deadline Reminder, Voice Reminder, dashboard akademik, dan struktur kode baru.

## Struktur folder

```text
lib/
  main.dart
  database/
    database_helper.dart
  models/
    course_model.dart
    task_model.dart
  providers/
    task_provider.dart
  screens/
    analysis_screen.dart
    dashboard_screen.dart
    profile_screen.dart
  services/
    notification_service.dart
    voice_reminder_service.dart
  widgets/
    dashboard_stat_card.dart
    task_card.dart
    task_form_sheet.dart
```

## Package yang dipakai

```yaml
sqflite: ^2.4.2
path: ^1.9.1
intl: ^0.20.2
provider: ^6.1.5+1
flutter_local_notifications: ^19.5.0
flutter_timezone: ^5.0.2
timezone: ^0.10.1
flutter_tts: ^4.2.5
shared_preferences: ^2.5.5
add_2_calendar: ^3.0.1 # opsional dari fitur kalender perangkat versi awal
```

`add_2_calendar` masih ada di project sebelumnya, tetapi fitur reminder otomatis sekarang memakai `flutter_local_notifications` supaya notifikasi bisa dijadwalkan tanpa membuka aplikasi kalender.

## Integrasi SQLite

`DatabaseHelper` adalah pintu utama database lokal. Database memakai nama `campusflow_notes.db` dan versi `3`.

Tabel utama:

```text
tasks:
  id
  title
  course
  task_type
  deadline
  difficulty
  created_at
  notes
  is_completed

courses:
  id
  name
  lecturer
  created_at
```

CRUD tugas dan mata kuliah ada di `DatabaseHelper`, lalu dipanggil lewat `TaskProvider`. Setelah data berubah, provider memuat ulang data dan memberi tahu UI.

## Smart Deadline Reminder

`NotificationService` mengatur notifikasi lokal. Saat tugas dibuat atau deadline diubah, service menjadwalkan notifikasi pada:

```text
H-1
12 jam sebelum deadline
6 jam sebelum deadline
5 jam sebelum deadline
3 jam sebelum deadline
2 jam sebelum deadline
1 jam sebelum deadline
50 menit sebelum deadline
40 menit sebelum deadline
30 menit sebelum deadline
20 menit sebelum deadline
10 menit sebelum deadline
5 menit sebelum deadline
4 menit sebelum deadline
3 menit sebelum deadline
2 menit sebelum deadline
1 menit sebelum deadline
Saat deadline tiba
```

Jika waktu reminder sudah lewat, jadwal itu otomatis dilewati. Jika tugas diedit, semua reminder lama dibatalkan lalu dibuat ulang. Jika tugas dihapus atau ditandai selesai, reminder terkait dibatalkan.

Selama aplikasi sedang berjalan, `TaskProvider` juga memasang timer real-time ke jadwal reminder terdekat. Saat salah satu range reminder tercapai, aplikasi langsung menampilkan notifikasi dan mengirim teks notifikasi yang sama ke `VoiceReminderService` untuk dibacakan.

Konfigurasi Android ada di:

```text
android/app/src/main/AndroidManifest.xml
android/app/build.gradle.kts
```

Konfigurasi iOS ada di:

```text
ios/Runner/AppDelegate.swift
```

## Voice Reminder

`VoiceReminderService` memakai `flutter_tts`. Saat dashboard selesai memuat, aplikasi mengecek deadline aktif terdekat. Jika Voice Reminder aktif, aplikasi membacakan informasi deadline yang dekat, termasuk tugas hari ini, kurang dari 24 jam, kurang dari 3 jam, kurang dari 1 jam, atau besok.

Voice Reminder juga dipakai oleh pengecekan real-time notifikasi. Jika Voice Reminder aktif, setiap notifikasi real-time akan dibacakan sesuai judul dan isi notifikasi yang muncul. Service TTS mengulang inisialisasi jika perlu, memakai fallback bahasa, dan memutar suara secara berurutan supaya reminder tidak saling membatalkan.

Preferensi aktif/nonaktif disimpan di `SharedPreferences` dengan key:

```text
voice_reminder_enabled
```

Tombol pengaturan ada di dashboard:

```text
Aktifkan Voice Reminder
Nonaktifkan Voice Reminder
```

## Dashboard akademik

Dashboard menampilkan:

```text
Total tugas aktif
Total tugas selesai
Deadline terdekat
Tugas jatuh tempo hari ini
Tugas jatuh tempo minggu ini
```

Home juga memiliki filter:

```text
Semua
Belum selesai
Selesai
```

Sorting tersedia untuk:

```text
Deadline terdekat
Deadline terjauh
Mata kuliah
Status
```

## Indikator prioritas

Warna kartu tugas:

```text
Merah  = deadline kurang dari 24 jam atau terlambat
Kuning = deadline kurang dari 3 hari
Hijau  = deadline masih aman
Abu    = tugas selesai
```

Badge:

```text
Terlambat
Hari Ini
Besok
Minggu Ini
Aman
```

Halaman Analisa memakai skor rekomendasi dari deadline, tingkat kesulitan, dan lama tugas menunggu.

## Cara menjalankan di mobile

Jalankan dari terminal project:

```bash
flutter clean
flutter pub get
flutter run
```

Jika emulator masih gagal dengan pesan disk penuh, kosongkan storage Windows minimal 10 sampai 15 GB, atau buat emulator baru yang lebih kecil dari Android Studio Device Manager. Alternatif paling stabil adalah menjalankan langsung di HP Android dengan USB debugging.

Jika build gagal dengan path seperti `C:\Users\Msi\ Bravo\...`, pindahkan project ke folder tanpa spasi, misalnya `C:\AndroidProjects\ProjectUASTaskManagement`, lalu jalankan `flutter clean`, `flutter pub get`, dan `flutter run` dari folder baru.

## Best practice Android dan iOS

Android:

```text
Minta izin notifikasi pada Android 13 ke atas.
Gunakan exact alarm hanya untuk reminder deadline yang benar-benar penting.
Tes reminder di perangkat asli karena beberapa emulator membatasi alarm background.
Setelah mengubah dependency, jalankan flutter clean dan flutter pub get.
```

iOS:

```text
Notifikasi lokal harus mendapat izin pengguna.
Suara TTS mengikuti bahasa dan engine yang tersedia di perangkat.
Tes di perangkat asli karena simulator bisa berbeda perilakunya untuk notifikasi dan audio.
```
