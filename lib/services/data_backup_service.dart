import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum DataBackupStatus { signedOut, pending, syncing, synced, offline, failed }

class DataBackupState {
  const DataBackupState({
    required this.status,
    this.hasPendingChanges = false,
    this.lastSyncedAt,
    this.lastAttemptAt,
    this.lastError,
  });

  const DataBackupState.signedOut()
    : status = DataBackupStatus.signedOut,
      hasPendingChanges = false,
      lastSyncedAt = null,
      lastAttemptAt = null,
      lastError = null;

  final DataBackupStatus status;
  final bool hasPendingChanges;
  final DateTime? lastSyncedAt;
  final DateTime? lastAttemptAt;
  final String? lastError;

  bool get isSyncing => status == DataBackupStatus.syncing;

  DataBackupState copyWith({
    DataBackupStatus? status,
    bool? hasPendingChanges,
    DateTime? lastSyncedAt,
    DateTime? lastAttemptAt,
    String? lastError,
    bool clearLastError = false,
  }) {
    return DataBackupState(
      status: status ?? this.status,
      hasPendingChanges: hasPendingChanges ?? this.hasPendingChanges,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastAttemptAt: lastAttemptAt ?? this.lastAttemptAt,
      lastError: clearLastError ? null : lastError ?? this.lastError,
    );
  }
}

class DataBackupException implements Exception {
  const DataBackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

class RemoteBackup {
  const RemoteBackup({
    required this.fileId,
    required this.payload,
    this.modifiedTime,
  });

  final String fileId;
  final Map<String, Object?> payload;
  final DateTime? modifiedTime;
}

class DataBackupService {
  DataBackupService({
    FirebaseFirestore? firestore,
    FirebaseAuth? firebaseAuth,
    HttpClient? httpClient,
    Future<bool> Function()? networkChecker,
  }) : _firestore = firestore,
       _firebaseAuth = firebaseAuth,
       _httpClient = httpClient ?? HttpClient(),
       _networkChecker = networkChecker;

  static const _pendingPayloadPrefix = 'campusflow_backup_pending_payload';
  static const _pendingFlagPrefix = 'campusflow_backup_pending';
  static const _statusPrefix = 'campusflow_backup_status';
  static const _lastSyncedAtPrefix = 'campusflow_backup_last_synced_at';
  static const _lastAttemptAtPrefix = 'campusflow_backup_last_attempt_at';
  static const _lastErrorPrefix = 'campusflow_backup_last_error';
  static const _requestTimeout = Duration(seconds: 12);
  static const _connectivityTimeout = Duration(seconds: 5);

  final FirebaseFirestore? _firestore;
  final FirebaseAuth? _firebaseAuth;
  final HttpClient _httpClient;
  final Future<bool> Function()? _networkChecker;

  FirebaseFirestore get _db {
    final firestore = _firestore;
    if (firestore != null) {
      return firestore;
    }

    if (Firebase.apps.isEmpty) {
      throw const DataBackupException(
        'Firebase belum dikonfigurasi untuk backup Firestore.',
      );
    }

    return FirebaseFirestore.instance;
  }

  FirebaseAuth get _auth {
    final auth = _firebaseAuth;
    if (auth != null) {
      return auth;
    }

    if (Firebase.apps.isEmpty) {
      throw const DataBackupException(
        'Firebase belum dikonfigurasi untuk autentikasi backup.',
      );
    }

    return FirebaseAuth.instance;
  }

  Future<DataBackupState> loadState(String? accountKey) async {
    final uid = _currentFirebaseUidOrNull();
    if (uid == null) {
      return const DataBackupState.signedOut();
    }

    final requestedKey = accountKey?.trim() ?? '';
    if (requestedKey.isNotEmpty && requestedKey != uid) {
      _log(
        'Abaikan state backup untuk uid lama "$requestedKey"; '
        'akun aktif "$uid".',
      );
    }

    final preferences = await SharedPreferences.getInstance();
    final hasPendingChanges =
        preferences.getBool(_key(_pendingFlagPrefix, uid)) ?? false;
    final lastSyncedAt = _dateFromMilliseconds(
      preferences.getInt(_key(_lastSyncedAtPrefix, uid)),
    );
    final lastAttemptAt = _dateFromMilliseconds(
      preferences.getInt(_key(_lastAttemptAtPrefix, uid)),
    );
    final lastError = preferences.getString(_key(_lastErrorPrefix, uid));
    final savedStatus = _statusFromName(
      preferences.getString(_key(_statusPrefix, uid)),
    );
    final status =
        savedStatus ??
        (hasPendingChanges
            ? DataBackupStatus.pending
            : lastSyncedAt == null
            ? DataBackupStatus.pending
            : DataBackupStatus.synced);

    return DataBackupState(
      status: status,
      hasPendingChanges: hasPendingChanges,
      lastSyncedAt: lastSyncedAt,
      lastAttemptAt: lastAttemptAt,
      lastError: lastError,
    );
  }

  Future<DataBackupState> queueBackup({
    required String accountKey,
    required Map<String, Object?> payload,
  }) async {
    final uid = _requireCurrentUid(
      operation: 'menyiapkan backup Firestore',
      expectedAccountKey: accountKey,
    );
    final normalizedPayload = _payloadWithComputedSummary(payload);
    final tasks = _mapListFromPayload(normalizedPayload['tasks']);
    final courses = _mapListFromPayload(normalizedPayload['courses']);
    _log(
      'Queue backup users/$uid: taskCount=${tasks.length}, '
      'courseCount=${courses.length}.',
    );

    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _key(_pendingPayloadPrefix, uid),
      const JsonEncoder().convert(normalizedPayload),
    );
    await preferences.setBool(_key(_pendingFlagPrefix, uid), true);
    await preferences.setString(
      _key(_statusPrefix, uid),
      DataBackupStatus.pending.name,
    );
    await preferences.remove(_key(_lastErrorPrefix, uid));

    return (await loadState(uid)).copyWith(clearLastError: true);
  }

  Future<DataBackupState> syncPendingBackup({
    required String accountKey,
  }) async {
    final uid = _requireCurrentUid(
      operation: 'menyimpan backup Firestore',
      expectedAccountKey: accountKey,
    );
    final preferences = await SharedPreferences.getInstance();
    final pendingPayloadKey = _key(_pendingPayloadPrefix, uid);
    final payload = preferences.getString(pendingPayloadKey);

    if (payload == null || payload.trim().isEmpty) {
      return loadState(uid);
    }

    await _saveState(
      preferences: preferences,
      accountKey: uid,
      status: DataBackupStatus.syncing,
      hasPendingChanges: true,
      lastError: null,
    );

    final now = DateTime.now();
    final networkAvailable = await _hasUsableNetwork();
    if (!networkAvailable) {
      await _saveState(
        preferences: preferences,
        accountKey: uid,
        status: DataBackupStatus.offline,
        hasPendingChanges: true,
        lastAttemptAt: now,
        lastError: 'Jaringan belum memadai untuk backup.',
      );
      return loadState(uid);
    }

    try {
      final decodedPayload = _payloadWithComputedSummary(
        _decodeJsonObject(payload),
      );
      final tasks = _mapListFromPayload(decodedPayload['tasks']);
      final courses = _mapListFromPayload(decodedPayload['courses']);
      _log(
        'Sync backup users/$uid: taskCount=${tasks.length}, '
        'courseCount=${courses.length}.',
      );
      await _writeBackupSnapshot(uid, decodedPayload);
      final latestPayload = preferences.getString(pendingPayloadKey);
      final hasNewerPendingPayload =
          latestPayload != null && latestPayload != payload;
      if (!hasNewerPendingPayload) {
        await preferences.remove(pendingPayloadKey);
      }

      final syncedAt = DateTime.now();
      await _saveState(
        preferences: preferences,
        accountKey: uid,
        status: hasNewerPendingPayload
            ? DataBackupStatus.pending
            : DataBackupStatus.synced,
        hasPendingChanges: hasNewerPendingPayload,
        lastSyncedAt: syncedAt,
        lastAttemptAt: now,
        lastError: null,
      );

      return loadState(uid);
    } on SocketException {
      await _saveState(
        preferences: preferences,
        accountKey: uid,
        status: DataBackupStatus.offline,
        hasPendingChanges: true,
        lastAttemptAt: now,
        lastError: 'Jaringan belum memadai untuk backup.',
      );
      return loadState(uid);
    } on TimeoutException {
      await _saveState(
        preferences: preferences,
        accountKey: uid,
        status: DataBackupStatus.offline,
        hasPendingChanges: true,
        lastAttemptAt: now,
        lastError: 'Koneksi backup terlalu lambat.',
      );
      return loadState(uid);
    } on FirebaseException catch (error) {
      await _saveState(
        preferences: preferences,
        accountKey: uid,
        status: DataBackupStatus.failed,
        hasPendingChanges: true,
        lastAttemptAt: now,
        lastError: _firestoreErrorMessage(error),
      );
      return loadState(uid);
    } on DataBackupException catch (error) {
      await _saveState(
        preferences: preferences,
        accountKey: uid,
        status: DataBackupStatus.failed,
        hasPendingChanges: true,
        lastAttemptAt: now,
        lastError: error.message,
      );
      return loadState(uid);
    } catch (error) {
      _log('Sync backup users/$uid gagal: $error');
      await _saveState(
        preferences: preferences,
        accountKey: uid,
        status: DataBackupStatus.failed,
        hasPendingChanges: true,
        lastAttemptAt: now,
        lastError: 'Backup Firestore belum berhasil disimpan.',
      );
      return loadState(uid);
    }
  }

  Future<RemoteBackup?> fetchLatestBackup({required String accountKey}) async {
    final uid = _requireCurrentUid(
      operation: 'mengambil restore Firestore',
      expectedAccountKey: accountKey,
    );
    _log(
      'Restore UID verification: requested=$accountKey, '
      'FirebaseAuth.currentUser.uid=$uid, identical=${accountKey == uid}.',
    );
    _log('Fetch backup dari users/$uid.');

    final userSnapshot = await _userDocument(uid).get();
    if (!userSnapshot.exists) {
      return null;
    }

    final userData = _jsonReadyMap(userSnapshot.data());
    final payload = await _readBackupSnapshot(uid, userData);
    final modifiedTime =
        _dateFromFirestoreValue(userData['dataUpdatedAt']) ??
        _dateFromFirestoreValue(userData['lastBackupAt']) ??
        _dateFromFirestoreValue(userData['updatedAt']);

    return RemoteBackup(
      fileId: uid,
      payload: payload,
      modifiedTime: modifiedTime,
    );
  }

  String? _currentFirebaseUidOrNull() {
    try {
      final uid = _auth.currentUser?.uid.trim() ?? '';
      return uid.isEmpty ? null : uid;
    } catch (error) {
      _log('UID Firebase aktif belum tersedia: $error');
      return null;
    }
  }

  String _requireCurrentUid({
    required String operation,
    required String? expectedAccountKey,
  }) {
    final user = _auth.currentUser;
    if (user == null) {
      throw DataBackupException('Login Firebase diperlukan untuk $operation.');
    }

    final uid = user.uid.trim();
    if (uid.isEmpty) {
      throw DataBackupException(
        'UID Firebase kosong saat mencoba $operation.',
      );
    }

    final expectedUid = expectedAccountKey?.trim() ?? '';
    _log('FirebaseAuth.currentUser.uid saat $operation: $uid.');
    if (expectedUid.isNotEmpty && expectedUid != uid) {
      _log(
        'UID mismatch saat $operation. expected="$expectedUid", '
        'current="$uid".',
      );
      throw const DataBackupException(
        'Akun Firebase yang login tidak sama dengan akun backup lokal. '
        'Login ulang sebelum menjalankan backup atau restore.',
      );
    }

    return uid;
  }

  Map<String, Object?> _payloadWithComputedSummary(
    Map<String, Object?> payload,
  ) {
    final tasks = _mapListFromPayload(payload['tasks']);
    final courses = _mapListFromPayload(payload['courses']);
    final profile = _jsonObject(payload['profile']) ?? <String, Object?>{};
    final savedSummary = _jsonObject(payload['summary']) ?? <String, Object?>{};

    return {
      ...payload,
      'summary': {
        ...savedSummary,
        'taskCount': tasks.length,
        'courseCount': courses.length,
        'profileBackedUp': profile.isNotEmpty,
      },
    };
  }

  void _log(String message) {
    debugPrint('DataBackupService: $message');
  }

  Future<bool> _hasUsableNetwork() async {
    final checker = _networkChecker;
    if (checker != null) {
      return checker();
    }

    try {
      final request = await _httpClient
          .getUrl(Uri.parse('https://www.gstatic.com/generate_204'))
          .timeout(_connectivityTimeout);
      request.followRedirects = false;
      final response = await request.close().timeout(_connectivityTimeout);
      await response.drain<void>();
      return response.statusCode == HttpStatus.noContent ||
          response.statusCode == HttpStatus.ok;
    } catch (_) {
      return false;
    }
  }

  Future<void> _writeBackupSnapshot(
    String uid,
    Map<String, Object?> payload,
  ) async {
    final firestore = _db;
    final tasks = _mapListFromPayload(payload['tasks']);
    final courses = _mapListFromPayload(payload['courses']);
    final profile = _jsonObject(payload['profile']) ?? <String, Object?>{};
    final settings = _jsonObject(payload['settings']) ?? <String, Object?>{};
    final summary =
        _jsonObject(_payloadWithComputedSummary(payload)['summary']) ??
        <String, Object?>{
          'taskCount': tasks.length,
          'courseCount': courses.length,
          'profileBackedUp': profile.isNotEmpty,
        };
    final now = DateTime.now().toUtc().toIso8601String();
    final generatedAt = _stringValue(payload['generatedAt']) ?? now;
    final dataUpdatedAt =
        _stringValue(payload['dataUpdatedAt']) ?? generatedAt;
    final schemaVersion = payload['schemaVersion'] is int
        ? payload['schemaVersion'] as int
        : 1;
    final source = _stringValue(payload['source']) ?? 'CampusFlow Notes';

    _log(
      'Write backup users/$uid: taskCount=${tasks.length}, '
      'courseCount=${courses.length}, profileFields=${profile.length}.',
    );
    _log(
      'Firestore send target users/$uid/tasks: records=${tasks.length}.',
    );
    _log(
      'Firestore send target users/$uid/courses: records=${courses.length}.',
    );

    final writer = _FirestoreBatchWriter(firestore);
    await writer.set(_userDocument(uid), {
      'uid': uid,
      'schemaVersion': schemaVersion,
      'source': source,
      'summary': _firestoreValue(summary),
      'dataUpdatedAt': dataUpdatedAt,
      'lastBackupAt': generatedAt,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await writer.set(_profileDocument(uid), {
      ..._firestoreDataFromMap(profile),
      'firebaseUid': uid,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    await writer.set(_settingsDocument(uid), {
      ..._firestoreDataFromMap(settings),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    await _replaceRemoteCollection(
      writer: writer,
      collection: _tasksCollection(uid),
      records: tasks,
      fallbackPrefix: 'task',
    );
    await _replaceRemoteCollection(
      writer: writer,
      collection: _coursesCollection(uid),
      records: courses,
      fallbackPrefix: 'course',
    );

    await writer.commit();
    _log(
      'Firestore backup committed users/$uid: sentTasks=${tasks.length}, '
      'sentCourses=${courses.length}.',
    );
  }

  Future<Map<String, Object?>> _readBackupSnapshot(
    String uid,
    Map<String, Object?> userData,
  ) async {
    final profileSnapshot = await _profileDocument(uid).get();
    final settingsSnapshot = await _settingsDocument(uid).get();
    final taskSnapshots = await _tasksCollection(uid).get();
    final courseSnapshots = await _coursesCollection(uid).get();

    final tasks = taskSnapshots.docs
        .map((document) => _jsonReadyMap(document.data()))
        .toList()
      ..sort(_compareLocalId);
    final courses = courseSnapshots.docs
        .map((document) => _jsonReadyMap(document.data()))
        .toList()
      ..sort(_compareLocalId);

    final modifiedAt =
        _backupDateString(userData['dataUpdatedAt']) ??
        _backupDateString(userData['lastBackupAt']) ??
        _backupDateString(userData['updatedAt']) ??
        DateTime.now().toUtc().toIso8601String();

    _log(
      'Read backup users/$uid: taskCount=${tasks.length}, '
      'courseCount=${courses.length}.',
    );

    return {
      'schemaVersion': userData['schemaVersion'] ?? 1,
      'generatedAt': _backupDateString(userData['lastBackupAt']) ?? modifiedAt,
      'dataUpdatedAt': modifiedAt,
      'source': userData['source'] ?? 'CampusFlow Notes',
      'summary': {
        ...(_jsonObject(userData['summary']) ?? <String, Object?>{}),
        'taskCount': tasks.length,
        'courseCount': courses.length,
      },
      'profile': _jsonReadyMap(profileSnapshot.data()),
      'tasks': tasks,
      'courses': courses,
      'settings': _jsonReadyMap(settingsSnapshot.data()),
    };
  }

  Future<void> _replaceRemoteCollection({
    required _FirestoreBatchWriter writer,
    required CollectionReference<Map<String, dynamic>> collection,
    required List<Map<String, Object?>> records,
    required String fallbackPrefix,
  }) async {
    final nextDocumentIds = <String>{};

    for (var index = 0; index < records.length; index++) {
      final record = records[index];
      final documentId = _documentIdForRecord(record, fallbackPrefix, index);
      nextDocumentIds.add(documentId);
      await writer.set(collection.doc(documentId), {
        ..._firestoreDataFromMap(record),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }

    final existingDocuments = await collection.get();
    for (final document in existingDocuments.docs) {
      if (!nextDocumentIds.contains(document.id)) {
        await writer.delete(document.reference);
      }
    }
  }

  DocumentReference<Map<String, dynamic>> _userDocument(String uid) {
    return _db.collection('users').doc(uid);
  }

  DocumentReference<Map<String, dynamic>> _profileDocument(String uid) {
    return _userDocument(uid).collection('profile').doc('current');
  }

  DocumentReference<Map<String, dynamic>> _settingsDocument(String uid) {
    return _userDocument(uid).collection('settings').doc('current');
  }

  CollectionReference<Map<String, dynamic>> _tasksCollection(String uid) {
    return _userDocument(uid).collection('tasks');
  }

  CollectionReference<Map<String, dynamic>> _coursesCollection(String uid) {
    return _userDocument(uid).collection('courses');
  }

  Map<String, Object?> _decodeJsonObject(String body) {
    final decoded = jsonDecode(body);
    if (decoded is Map<String, Object?>) {
      return decoded;
    }
    if (decoded is Map) {
      return Map<String, Object?>.from(decoded);
    }

    throw const DataBackupException('Data backup lokal tidak valid.');
  }

  List<Map<String, Object?>> _mapListFromPayload(Object? value) {
    if (value is! List) {
      return const [];
    }

    return value
        .map(_jsonObject)
        .whereType<Map<String, Object?>>()
        .map((item) => Map<String, Object?>.from(item))
        .toList();
  }

  Map<String, Object?>? _jsonObject(Object? value) {
    if (value is Map<String, Object?>) {
      return value;
    }

    if (value is Map) {
      return Map<String, Object?>.from(value);
    }

    return null;
  }

  Map<String, dynamic> _firestoreDataFromMap(Map<String, Object?> map) {
    return map.map((key, value) => MapEntry(key, _firestoreValue(value)));
  }

  Object? _firestoreValue(Object? value) {
    if (value is DateTime) {
      return value.toUtc().toIso8601String();
    }

    if (value is List) {
      return value.map(_firestoreValue).toList();
    }

    if (value is Map<String, Object?>) {
      return _firestoreDataFromMap(value);
    }

    if (value is Map) {
      final result = <String, Object?>{};
      for (final entry in value.entries) {
        final key = entry.key;
        if (key is String) {
          result[key] = _firestoreValue(entry.value);
        }
      }
      return result;
    }

    return value;
  }

  Map<String, Object?> _jsonReadyMap(Map<String, dynamic>? map) {
    if (map == null) {
      return const {};
    }

    return map.map((key, value) => MapEntry(key, _jsonReadyValue(value)));
  }

  Object? _jsonReadyValue(Object? value) {
    if (value is Timestamp) {
      return value.toDate().toUtc().toIso8601String();
    }

    if (value is DateTime) {
      return value.toUtc().toIso8601String();
    }

    if (value is List) {
      return value.map(_jsonReadyValue).toList();
    }

    if (value is Map<String, dynamic>) {
      return _jsonReadyMap(value);
    }

    if (value is Map) {
      final result = <String, Object?>{};
      for (final entry in value.entries) {
        final key = entry.key;
        if (key is String) {
          result[key] = _jsonReadyValue(entry.value);
        }
      }
      return result;
    }

    return value;
  }

  String _documentIdForRecord(
    Map<String, Object?> record,
    String fallbackPrefix,
    int index,
  ) {
    final id = record['id'];
    final rawId = switch (id) {
      int value => value.toString(),
      num value => value.toInt().toString(),
      String value => value.trim(),
      _ => '',
    };

    if (rawId.isNotEmpty && !rawId.contains('/') && rawId != '.') {
      return rawId == '..' ? '$fallbackPrefix-$index' : rawId;
    }

    return '$fallbackPrefix-$index';
  }

  int _compareLocalId(Map<String, Object?> left, Map<String, Object?> right) {
    return _localId(left).compareTo(_localId(right));
  }

  int _localId(Map<String, Object?> value) {
    final id = value['id'];
    if (id is int) {
      return id;
    }
    if (id is num) {
      return id.toInt();
    }
    if (id is String) {
      return int.tryParse(id) ?? 0;
    }
    return 0;
  }

  String? _stringValue(Object? value) {
    if (value is String && value.trim().isNotEmpty) {
      return value;
    }

    return null;
  }

  String? _backupDateString(Object? value) {
    if (value is String && value.trim().isNotEmpty) {
      return value;
    }

    final date = _dateFromFirestoreValue(value);
    return date?.toUtc().toIso8601String();
  }

  DateTime? _dateFromFirestoreValue(Object? value) {
    if (value is Timestamp) {
      return value.toDate().toLocal();
    }

    if (value is DateTime) {
      return value.toLocal();
    }

    if (value is String && value.trim().isNotEmpty) {
      return DateTime.tryParse(value)?.toLocal();
    }

    if (value is int) {
      return _dateFromMilliseconds(value);
    }

    return null;
  }

  String _firestoreErrorMessage(FirebaseException error) {
    return switch (error.code) {
      'permission-denied' =>
        'Aturan Firestore menolak akses backup akun ini.',
      'unauthenticated' => 'Login Firebase diperlukan untuk backup.',
      'unavailable' => 'Firestore belum bisa dijangkau.',
      _ => error.message?.trim().isNotEmpty == true
          ? error.message!
          : 'Backup Firestore belum berhasil disimpan.',
    };
  }

  Future<void> _saveState({
    required SharedPreferences preferences,
    required String accountKey,
    required DataBackupStatus status,
    required bool hasPendingChanges,
    DateTime? lastSyncedAt,
    DateTime? lastAttemptAt,
    String? lastError,
  }) async {
    await preferences.setString(_key(_statusPrefix, accountKey), status.name);
    await preferences.setBool(
      _key(_pendingFlagPrefix, accountKey),
      hasPendingChanges,
    );

    if (lastSyncedAt != null) {
      await preferences.setInt(
        _key(_lastSyncedAtPrefix, accountKey),
        lastSyncedAt.millisecondsSinceEpoch,
      );
    }

    if (lastAttemptAt != null) {
      await preferences.setInt(
        _key(_lastAttemptAtPrefix, accountKey),
        lastAttemptAt.millisecondsSinceEpoch,
      );
    }

    if (lastError == null || lastError.trim().isEmpty) {
      await preferences.remove(_key(_lastErrorPrefix, accountKey));
    } else {
      await preferences.setString(
        _key(_lastErrorPrefix, accountKey),
        lastError,
      );
    }
  }

  DateTime? _dateFromMilliseconds(int? value) {
    if (value == null || value <= 0) {
      return null;
    }

    return DateTime.fromMillisecondsSinceEpoch(value);
  }

  DataBackupStatus? _statusFromName(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null;
    }

    for (final status in DataBackupStatus.values) {
      if (status.name == value) {
        return status;
      }
    }

    return null;
  }

  String _key(String prefix, String accountKey) {
    final suffix = base64Url
        .encode(utf8.encode(accountKey))
        .replaceAll('=', '');
    return '$prefix.$suffix';
  }
}

class _FirestoreBatchWriter {
  _FirestoreBatchWriter(this.firestore);

  static const _maxWritesPerBatch = 450;

  final FirebaseFirestore firestore;
  WriteBatch? _batch;
  int _writeCount = 0;

  Future<void> set(
    DocumentReference<Map<String, dynamic>> reference,
    Map<String, dynamic> data, [
    SetOptions? options,
  ]) async {
    final batch = _activeBatch();
    if (options == null) {
      batch.set(reference, data);
    } else {
      batch.set(reference, data, options);
    }
    await _countWrite();
  }

  Future<void> delete(
    DocumentReference<Map<String, dynamic>> reference,
  ) async {
    _activeBatch().delete(reference);
    await _countWrite();
  }

  Future<void> commit() async {
    final batch = _batch;
    if (batch == null || _writeCount == 0) {
      return;
    }

    await batch.commit().timeout(DataBackupService._requestTimeout);
    _batch = null;
    _writeCount = 0;
  }

  WriteBatch _activeBatch() {
    return _batch ??= firestore.batch();
  }

  Future<void> _countWrite() async {
    _writeCount += 1;
    if (_writeCount >= _maxWritesPerBatch) {
      await commit();
    }
  }
}
