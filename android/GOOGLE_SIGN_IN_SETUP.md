# Google Sign-In Setup

Gunakan konfigurasi ini untuk OAuth client Android yang dipakai saat menjalankan
aplikasi dari mesin ini.

## Android debug build

- Package name: `com.example.projectuastaskmanagement`
- SHA-1: `61:56:B4:FF:00:10:30:F4:F0:33:6F:FD:DC:03:29:74:D6:97:7E:D8`
- SHA-256: `E5:FC:5A:2B:7A:24:10:0C:17:79:6A:9A:68:CA:A6:D3:52:98:94:C2:17:FF:B6:EB:CF:F5:42:F9:A3:88:B3:2B`

## Yang perlu dicek di Google Cloud/Firebase

1. Buat atau update OAuth client tipe **Android**.
2. Isi package name dengan `com.example.projectuastaskmanagement`.
3. Tambahkan SHA-1 debug di atas.
4. Aktifkan Firebase Authentication provider **Google**.
5. Aktifkan Cloud Firestore untuk project Firebase yang sama.
6. Unduh `google-services.json` dari Firebase dan letakkan di
   `android/app/google-services.json`.
7. Jika OAuth consent screen masih berstatus Testing, tambahkan email yang
   dipakai login ke daftar test users.
8. Untuk build release, tambahkan juga SHA-1 dari keystore release.

Backup aplikasi sekarang disimpan di Cloud Firestore berdasarkan Firebase Auth
UID, bukan Google Drive.

## Struktur Firestore

Semua collection dan document dibuat otomatis oleh kode saat backup pertama
berjalan:

- `users/{firebaseAuthUid}`
- `users/{firebaseAuthUid}/profile/current`
- `users/{firebaseAuthUid}/settings/current`
- `users/{firebaseAuthUid}/tasks/{localTaskId}`
- `users/{firebaseAuthUid}/courses/{localCourseId}`

SQLite tetap menjadi database utama aplikasi. Firestore hanya dipakai sebagai
backup/restore untuk data task, mata kuliah, profil, dan pengaturan reminder.
Saat login Google di perangkat baru, aplikasi mengambil backup dari
`users/{firebaseAuthUid}` dan me-restore data lokal otomatis jika perangkat
belum punya data pengguna atau backup Firestore lebih baru.

Jika login masih menampilkan error `ApiException: 10`, berarti package name atau
SHA-1 pada OAuth client Android belum sama dengan build yang sedang dipasang di
perangkat.
