import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/database_helper.dart';
import '../models/course_model.dart';
import '../models/task_model.dart';
import '../models/user_profile_model.dart';
import '../services/data_backup_service.dart';
import '../services/notification_service.dart';
import '../services/reminder_sound_service.dart';
import '../services/user_profile_service.dart';
import '../services/voice_reminder_service.dart';

class TaskProvider extends ChangeNotifier {
  TaskProvider({
    DatabaseHelper? databaseHelper,
    NotificationService? notificationService,
    ReminderSoundService? reminderSoundService,
    UserProfileService? userProfileService,
    VoiceReminderService? voiceReminderService,
    DataBackupService? dataBackupService,
  }) : _databaseHelper = databaseHelper ?? DatabaseHelper.instance,
       _notificationService = notificationService ?? NotificationService(),
       _reminderSoundService = reminderSoundService ?? ReminderSoundService(),
       _userProfileService = userProfileService ?? UserProfileService(),
       _voiceReminderService = voiceReminderService ?? VoiceReminderService(),
       _dataBackupService = dataBackupService ?? DataBackupService();

  final DatabaseHelper _databaseHelper;
  final NotificationService _notificationService;
  final ReminderSoundService _reminderSoundService;
  final UserProfileService _userProfileService;
  final VoiceReminderService _voiceReminderService;
  final DataBackupService _dataBackupService;

  static const _realtimeReminderKeysPreference =
      'realtime_deadline_reminder_keys';
  static const _androidApplicationId = 'com.example.projectuastaskmanagement';
  static const _realtimeReminderCheckInterval = Duration(minutes: 1);
  static const _realtimeReminderWindow = Duration(seconds: 90);
  static const _backupSyncInterval = Duration(minutes: 5);

  final List<TaskModel> _tasks = [];
  final List<CourseModel> _courses = [];
  final Set<String> _realtimeReminderKeys = {};
  UserProfile _userProfile = const UserProfile();
  DataBackupState _backupState = const DataBackupState.signedOut();

  bool _isLoading = true;
  bool _isRealtimeReminderCheckRunning = false;
  bool _isBackupSyncRunning = false;
  bool _voiceReminderEnabled = true;
  String? _customReminderSoundName;
  String? _errorMessage;
  TaskSortOption _sortOption = TaskSortOption.deadlineNearest;
  Timer? _realtimeReminderTimer;
  Timer? _backupSyncTimer;

  List<TaskModel> get tasks => List.unmodifiable(_tasks);
  List<CourseModel> get courses => List.unmodifiable(_courses);
  UserProfile get userProfile => _userProfile;
  bool get isLoading => _isLoading;
  bool get voiceReminderEnabled => _voiceReminderEnabled;
  String? get customReminderSoundName => _customReminderSoundName;
  bool get hasCustomReminderSound =>
      _customReminderSoundName != null &&
      _customReminderSoundName!.trim().isNotEmpty;
  DataBackupState get backupState => _backupState;
  bool get isBackupAvailable => _backupAccountKey != null;
  String? get errorMessage => _errorMessage;
  TaskSortOption get sortOption => _sortOption;

  List<TaskModel> get activeTasks =>
      _tasks.where((task) => !task.statusSelesai).toList();

  List<TaskModel> get completedTasks =>
      _tasks.where((task) => task.statusSelesai).toList();

  List<TaskModel> get todayTasks =>
      activeTasks.where((task) => task.isDueToday).toList();

  List<TaskModel> get weekTasks =>
      activeTasks.where((task) => task.isDueThisWeek).toList();

  TaskModel? get nearestDeadline {
    final active = activeTasks.where((task) => !task.isOverdue).toList()
      ..sort((a, b) => a.deadline.compareTo(b.deadline));
    return active.isEmpty ? null : active.first;
  }

  List<TaskModel> get sortedTasks {
    final sorted = List<TaskModel>.from(_tasks);
    sorted.sort((a, b) {
      return switch (_sortOption) {
        TaskSortOption.deadlineNearest => a.deadline.compareTo(b.deadline),
        TaskSortOption.deadlineFarthest => b.deadline.compareTo(a.deadline),
        TaskSortOption.course => a.mataKuliah.compareTo(b.mataKuliah),
        TaskSortOption.status => a.statusSelesai.toString().compareTo(
          b.statusSelesai.toString(),
        ),
      };
    });
    return sorted;
  }

  Future<void> initialize() async {
    _setLoading(true);
    try {
      await _initializeServices();
      await _loadUserProfile();
      await _loadBackupState();
      await loadData();
      await _rescheduleActiveTasks();
      _startRealtimeReminderMonitor();
      _startBackupSyncMonitor();
      unawaited(_runBackupSyncCycle());
    } catch (error) {
      _errorMessage = 'Data aplikasi belum bisa dimuat.';
      debugPrint('TaskProvider initialize error: $error');
    } finally {
      _setLoading(false);
    }
  }

  Future<void> loadData() async {
    final loadedTasks = await _databaseHelper.getTasks();
    final loadedCourses = await _databaseHelper.getCourses();

    _tasks
      ..clear()
      ..addAll(loadedTasks);
    _courses
      ..clear()
      ..addAll(loadedCourses);
    _errorMessage = null;
    try {
      await _pruneRealtimeReminderKeys();
    } catch (error) {
      debugPrint('Prune realtime reminder keys error: $error');
    }
    notifyListeners();
  }

  Future<void> createTask(TaskModel task) async {
    final savedTask = await _databaseHelper.insertTask(task);
    if (!savedTask.statusSelesai) {
      await _scheduleRemindersSafely(savedTask);
    }
    await loadData();
    await _queueBackupForCurrentData();
    unawaited(_runRealtimeReminderCheck());
  }

  Future<void> updateTask(TaskModel task) async {
    await _databaseHelper.updateTask(task);
    final taskId = task.id;
    if (taskId != null) {
      await _cancelRemindersSafely(taskId);
      if (!task.statusSelesai) {
        await _scheduleRemindersSafely(task);
      }
    }
    await loadData();
    await _queueBackupForCurrentData();
    unawaited(_runRealtimeReminderCheck());
  }

  Future<void> toggleTaskStatus(TaskModel task) async {
    await updateTask(task.copyWith(statusSelesai: !task.statusSelesai));
  }

  Future<void> deleteTask(TaskModel task) async {
    final taskId = task.id;
    if (taskId == null) {
      return;
    }

    await _databaseHelper.deleteTask(taskId);
    await _cancelRemindersSafely(taskId);
    await loadData();
    await _queueBackupForCurrentData();
  }

  Future<void> createCourse(CourseModel course) async {
    await _databaseHelper.insertCourse(course);
    await loadData();
    await _queueBackupForCurrentData();
  }

  Future<void> updateCourse(
    CourseModel course, {
    required String previousName,
  }) async {
    await _databaseHelper.updateCourse(course, previousName: previousName);
    await loadData();
    await _queueBackupForCurrentData();
  }

  Future<void> deleteCourse(CourseModel course) async {
    final courseId = course.id;
    if (courseId == null) {
      return;
    }

    await _databaseHelper.deleteCourse(courseId);
    await loadData();
    await _queueBackupForCurrentData();
  }

  Future<void> saveUserProfile(
    UserProfile profile, {
    bool updateBackup = true,
  }) async {
    final normalizedProfile = profile.copyWith(
      name: profile.name.trim(),
      nim: profile.nim.trim(),
      faculty: profile.faculty.trim(),
      major: profile.major.trim(),
      campus: profile.campus.trim(),
      photoPath: profile.photoPath.trim(),
    );
    _userProfile = normalizedProfile;
    notifyListeners();
    await _userProfileService.saveProfile(normalizedProfile);
    if (updateBackup) {
      await _queueBackupForCurrentData();
    }
  }

  Future<bool> signInWithGoogle() async {
    try {
      final profile = await _userProfileService.signInWithGoogle(_userProfile);
      if (profile == null) {
        _errorMessage = null;
        return false;
      }

      await saveUserProfile(profile, updateBackup: false);
      await _loadBackupState();
      await _queueBackupForCurrentData();
      _errorMessage = null;
      return true;
    } catch (error) {
      _errorMessage = _googleSignInErrorMessage(error);
      debugPrint('Google sign-in error: $error');
      notifyListeners();
      return false;
    }
  }

  Future<void> signOutFromGoogle() async {
    try {
      final profile = await _userProfileService.signOutFromGoogle(_userProfile);
      await saveUserProfile(profile, updateBackup: false);
      _backupState = const DataBackupState.signedOut();
      _errorMessage = null;
      notifyListeners();
    } catch (error) {
      _errorMessage = 'Akun Google belum bisa dilepas.';
      debugPrint('Google sign-out error: $error');
      notifyListeners();
    }
  }

  String _googleSignInErrorMessage(Object error) {
    if (error is PlatformException) {
      final detailText = [
        error.code,
        error.message,
        error.details,
      ].whereType<Object>().join(' ');

      if (detailText.contains('ApiException: 10')) {
        return 'Konfigurasi Google Sign-In belum cocok. Daftarkan package '
            '$_androidApplicationId dan SHA-1 aplikasi di Google Cloud/Firebase.';
      }

      if (detailText.contains('ApiException: 7') ||
          error.code == 'network_error') {
        return 'Koneksi internet belum stabil untuk login Google.';
      }

      if (detailText.contains('ApiException: 12501') ||
          error.code == 'sign_in_canceled') {
        return 'Login Google dibatalkan.';
      }

      if (detailText.contains('ApiException: 12500')) {
        return 'Google Sign-In belum siap. Periksa OAuth consent screen, '
            'package aplikasi, dan SHA-1 yang terdaftar.';
      }
    }

    return 'Login Google belum berhasil. Periksa konfigurasi Google Sign-In.';
  }

  Future<void> setVoiceReminderEnabled(bool value) async {
    _voiceReminderEnabled = value;
    notifyListeners();
    await _voiceReminderService.setEnabled(value);
    await _queueBackupForCurrentData();
  }

  Future<bool> pickCustomReminderSound() async {
    try {
      final selection = await _reminderSoundService.pickMp3Sound();
      if (selection == null) {
        _errorMessage = null;
        return false;
      }

      await _notificationService.setCustomSound(
        uri: selection.uri,
        name: selection.name,
        duration: selection.duration,
      );
      _customReminderSoundName = selection.name;
      _errorMessage = null;
      await _rescheduleActiveTasks();
      await _queueBackupForCurrentData();
      notifyListeners();
      return true;
    } on PlatformException catch (error) {
      _errorMessage = error.code == 'UNSUPPORTED_SOUND'
          ? 'Pilih file MP3 untuk suara notifikasi.'
          : 'Suara notifikasi belum bisa dipilih.';
      debugPrint('Pick custom reminder sound error: $error');
      notifyListeners();
      return false;
    } catch (error) {
      _errorMessage = 'Suara notifikasi belum bisa dipilih.';
      debugPrint('Pick custom reminder sound error: $error');
      notifyListeners();
      return false;
    }
  }

  Future<void> clearCustomReminderSound() async {
    try {
      await _notificationService.clearCustomSound();
      _customReminderSoundName = null;
      await _rescheduleActiveTasks();
      await _queueBackupForCurrentData();
      notifyListeners();
    } catch (error) {
      _errorMessage = 'Suara notifikasi belum bisa dikembalikan.';
      debugPrint('Clear custom reminder sound error: $error');
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _realtimeReminderTimer?.cancel();
    _backupSyncTimer?.cancel();
    unawaited(_voiceReminderService.stop());
    super.dispose();
  }

  Future<void> syncBackupNow() async {
    if (_backupAccountKey == null) {
      _backupState = const DataBackupState.signedOut();
      notifyListeners();
      return;
    }

    await _queueBackupForCurrentData(tryNow: false);
    await _syncPendingBackup();
  }

  Future<void> runVoiceReminderCheck() async {
    try {
      await _voiceReminderService.speakDashboardReminder(_tasks);
    } catch (error) {
      debugPrint('Voice reminder check error: $error');
    }
  }

  void setSortOption(TaskSortOption option) {
    _sortOption = option;
    notifyListeners();
  }

  Future<void> _initializeServices() async {
    try {
      await _notificationService.initialize();
      _customReminderSoundName = _notificationService.hasCustomSound
          ? _notificationService.customSoundName
          : null;
    } catch (error) {
      debugPrint('NotificationService initialize error: $error');
    }

    try {
      await _voiceReminderService.initialize();
      _voiceReminderEnabled = await _voiceReminderService.isEnabled();
    } catch (error) {
      debugPrint('VoiceReminderService initialize error: $error');
    }

    try {
      await _loadRealtimeReminderKeys();
    } catch (error) {
      debugPrint('Load realtime reminder keys error: $error');
    }
  }

  Future<void> _loadUserProfile() async {
    try {
      _userProfile = await _userProfileService.loadProfile();
    } catch (error) {
      _userProfile = const UserProfile();
      debugPrint('Load user profile error: $error');
    }
  }

  Future<void> _loadBackupState() async {
    _backupState = await _dataBackupService.loadState(_backupAccountKey);
  }

  Future<void> _rescheduleActiveTasks() async {
    for (final task in activeTasks) {
      await _scheduleRemindersSafely(task);
    }
  }

  Future<void> _scheduleRemindersSafely(TaskModel task) async {
    try {
      await _notificationService.scheduleSmartReminders(task);
    } catch (error) {
      debugPrint('Schedule reminder error for task ${task.id}: $error');
    }
  }

  Future<void> _cancelRemindersSafely(int taskId) async {
    try {
      await _notificationService.cancelTaskReminders(taskId);
    } catch (error) {
      debugPrint('Cancel reminder error for task $taskId: $error');
    }
  }

  void _startRealtimeReminderMonitor() {
    _realtimeReminderTimer?.cancel();
    unawaited(_runRealtimeReminderCheck());
    _realtimeReminderTimer = Timer.periodic(
      _realtimeReminderCheckInterval,
      (_) => unawaited(_runRealtimeReminderCheck()),
    );
  }

  void _startBackupSyncMonitor() {
    _backupSyncTimer?.cancel();
    _backupSyncTimer = Timer.periodic(_backupSyncInterval, (_) {
      unawaited(_runBackupSyncCycle());
    });
  }

  Future<void> _runBackupSyncCycle() async {
    if (_backupAccountKey == null) {
      return;
    }

    if (_backupState.lastSyncedAt == null &&
        !_backupState.hasPendingChanges &&
        !_backupState.isSyncing) {
      await _queueBackupForCurrentData(tryNow: false);
    }

    if (_backupState.hasPendingChanges) {
      await _syncPendingBackup();
    }
  }

  Future<void> _queueBackupForCurrentData({bool tryNow = true}) async {
    final accountKey = _backupAccountKey;
    if (accountKey == null) {
      _backupState = const DataBackupState.signedOut();
      notifyListeners();
      return;
    }

    try {
      _backupState = await _dataBackupService.queueBackup(
        accountKey: accountKey,
        payload: _buildBackupPayload(),
      );
      notifyListeners();

      if (tryNow) {
        unawaited(_syncPendingBackup());
      }
    } catch (error) {
      _backupState = _backupState.copyWith(
        status: DataBackupStatus.failed,
        hasPendingChanges: true,
        lastError: 'Backup belum bisa disiapkan.',
      );
      debugPrint('Queue backup error: $error');
      notifyListeners();
    }
  }

  Future<void> _syncPendingBackup() async {
    if (_isBackupSyncRunning) {
      return;
    }

    final accountKey = _backupAccountKey;
    if (accountKey == null) {
      _backupState = const DataBackupState.signedOut();
      notifyListeners();
      return;
    }

    _isBackupSyncRunning = true;
    _backupState = _backupState.copyWith(
      status: DataBackupStatus.syncing,
      clearLastError: true,
    );
    notifyListeners();

    try {
      final authHeaders = await _userProfileService.backupAuthHeaders();
      if (authHeaders == null) {
        _backupState = _backupState.copyWith(
          status: DataBackupStatus.failed,
          hasPendingChanges: true,
          lastAttemptAt: DateTime.now(),
          lastError: 'Login Google diperlukan untuk backup.',
        );
        return;
      }

      _backupState = await _dataBackupService.syncPendingBackup(
        accountKey: accountKey,
        authHeaders: authHeaders,
      );
    } catch (error) {
      _backupState = _backupState.copyWith(
        status: DataBackupStatus.failed,
        hasPendingChanges: true,
        lastAttemptAt: DateTime.now(),
        lastError: 'Backup belum berhasil disimpan.',
      );
      debugPrint('Sync backup error: $error');
    } finally {
      _isBackupSyncRunning = false;
      notifyListeners();
    }
  }

  Map<String, Object?> _buildBackupPayload() {
    final sortedTasks = List<TaskModel>.from(_tasks)
      ..sort((a, b) => (a.id ?? 0).compareTo(b.id ?? 0));
    final sortedCourses = List<CourseModel>.from(_courses)
      ..sort((a, b) => (a.id ?? 0).compareTo(b.id ?? 0));

    return {
      'schemaVersion': 1,
      'generatedAt': DateTime.now().toUtc().toIso8601String(),
      'source': 'CampusFlow Notes',
      'profile': _userProfile.toJson(),
      'tasks': sortedTasks.map((task) => task.toMap()).toList(),
      'courses': sortedCourses.map((course) => course.toMap()).toList(),
      'settings': {
        'voiceReminderEnabled': _voiceReminderEnabled,
        'customReminderSoundName': _customReminderSoundName,
      },
    };
  }

  String? get _backupAccountKey {
    final googleId = _userProfile.googleId.trim();
    if (googleId.isNotEmpty) {
      return googleId;
    }

    final googleEmail = _userProfile.googleEmail.trim().toLowerCase();
    if (googleEmail.isNotEmpty) {
      return googleEmail;
    }

    return null;
  }

  Future<void> _runRealtimeReminderCheck() async {
    if (_isRealtimeReminderCheckRunning) {
      return;
    }

    _isRealtimeReminderCheckRunning = true;
    try {
      final now = DateTime.now();
      var hasNewReminder = false;

      for (final task in activeTasks) {
        final taskId = task.id;
        if (taskId == null || task.statusSelesai) {
          continue;
        }

        final offset = _dueRealtimeReminderOffset(task, now);
        if (offset == null) {
          continue;
        }

        final reminderKey = _realtimeReminderKey(task, offset);
        if (_realtimeReminderKeys.contains(reminderKey)) {
          continue;
        }

        await _notificationService.showDeadlineReminder(task, offset);
        if (_voiceReminderEnabled) {
          await _notificationService.waitForNotificationSoundBeforeTts();
          await _voiceReminderService.speakNotification(
            NotificationService.buildSpokenReminder(task, offset),
            taskId: taskId,
          );
        }
        _realtimeReminderKeys.add(reminderKey);
        hasNewReminder = true;
      }

      if (hasNewReminder) {
        await _saveRealtimeReminderKeys();
      }
    } catch (error) {
      debugPrint('Realtime reminder check error: $error');
    } finally {
      _isRealtimeReminderCheckRunning = false;
    }
  }

  Duration? _dueRealtimeReminderOffset(TaskModel task, DateTime now) {
    DateTime? latestDueAt;
    Duration? selectedOffset;

    for (final offset in NotificationService.reminderOffsets) {
      final reminderKey = _realtimeReminderKey(task, offset);
      if (_realtimeReminderKeys.contains(reminderKey)) {
        continue;
      }

      final dueAt = task.deadline.subtract(offset);
      final age = now.difference(dueAt);
      if (age.isNegative || age > _realtimeReminderWindow) {
        continue;
      }

      if (latestDueAt == null || dueAt.isAfter(latestDueAt)) {
        latestDueAt = dueAt;
        selectedOffset = offset;
      }
    }

    return selectedOffset;
  }

  Future<void> _loadRealtimeReminderKeys() async {
    final preferences = await SharedPreferences.getInstance();
    _realtimeReminderKeys
      ..clear()
      ..addAll(
        preferences.getStringList(_realtimeReminderKeysPreference) ?? const [],
      );
  }

  Future<void> _saveRealtimeReminderKeys() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList(
      _realtimeReminderKeysPreference,
      _realtimeReminderKeys.toList(),
    );
  }

  Future<void> _pruneRealtimeReminderKeys() async {
    final validKeys = <String>{};
    final oldestDeadlineToKeep = DateTime.now().subtract(
      const Duration(days: 2),
    );

    for (final task in activeTasks) {
      if (task.id == null || task.deadline.isBefore(oldestDeadlineToKeep)) {
        continue;
      }

      for (final offset in NotificationService.reminderOffsets) {
        validKeys.add(_realtimeReminderKey(task, offset));
      }
    }

    final previousLength = _realtimeReminderKeys.length;
    _realtimeReminderKeys.removeWhere((key) => !validKeys.contains(key));
    if (_realtimeReminderKeys.length != previousLength) {
      await _saveRealtimeReminderKeys();
    }
  }

  String _realtimeReminderKey(TaskModel task, Duration offset) {
    return '${task.id}:${task.deadline.millisecondsSinceEpoch}:${offset.inMinutes}';
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }
}
