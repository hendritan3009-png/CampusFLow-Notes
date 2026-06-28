import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/database_helper.dart';
import '../models/course_model.dart';
import '../models/task_model.dart';
import '../models/user_profile_model.dart';
import '../services/data_backup_service.dart';
import '../services/notification_service.dart';
import '../services/premium_service.dart';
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
    PremiumService? premiumService,
  }) : _databaseHelper = databaseHelper ?? DatabaseHelper.instance,
       _notificationService = notificationService ?? NotificationService(),
       _reminderSoundService = reminderSoundService ?? ReminderSoundService(),
       _userProfileService = userProfileService ?? UserProfileService(),
       _voiceReminderService = voiceReminderService ?? VoiceReminderService(),
       _dataBackupService = dataBackupService ?? DataBackupService(),
       _premiumService = premiumService ?? PremiumService();

  final DatabaseHelper _databaseHelper;
  final NotificationService _notificationService;
  final ReminderSoundService _reminderSoundService;
  final UserProfileService _userProfileService;
  final VoiceReminderService _voiceReminderService;
  final DataBackupService _dataBackupService;
  final PremiumService _premiumService;

  static const _realtimeReminderKeysPreference =
      'realtime_deadline_reminder_keys';
  static const _androidApplicationId = 'com.example.projectuastaskmanagement';
  static const _realtimeReminderWindow = Duration(seconds: 90);
  static const _maxRealtimeReminderTimerDelay = Duration(days: 1);
  static const _backupSyncInterval = Duration(minutes: 5);
  static const _localDataChangedAtPreference =
      'campusflow_local_data_changed_at';

  final List<TaskModel> _tasks = [];
  final List<CourseModel> _courses = [];
  final Set<String> _realtimeReminderKeys = {};
  UserProfile _userProfile = const UserProfile();
  DataBackupState _backupState = const DataBackupState.signedOut();

  bool _isLoading = true;
  bool _isRealtimeReminderCheckRunning = false;
  bool _isBackupSyncRunning = false;
  bool _isAccountSwitchInProgress = false;
  bool _isPremium = false;
  bool _voiceReminderEnabled = true;
  String? _customReminderSoundName;
  String? _errorMessage;
  DateTime? _localDataChangedAt;
  TaskSortOption _sortOption = TaskSortOption.deadlineNearest;
  Timer? _realtimeReminderTimer;
  Timer? _backupSyncTimer;

  List<TaskModel> get tasks => List.unmodifiable(_tasks);
  List<CourseModel> get courses => List.unmodifiable(_courses);
  UserProfile get userProfile => _userProfile;
  bool get isLoading => _isLoading;
  bool get isPremium => _isPremium;
  bool get voiceReminderEnabled => _isPremium && _voiceReminderEnabled;
  String? get customReminderSoundName =>
      _isPremium ? _customReminderSoundName : null;
  bool get hasCustomReminderSound =>
      _isPremium &&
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
      await _restorePremiumStatus();
      await _activateLocalAccountStorage(_localAccountKey);
      await _migrateLegacyDataForCurrentAccount();
      await _loadLocalDataChangedAt();
      await _loadRealtimeReminderKeys();
      await _loadBackupState();
      await loadData();
      final restoredBackup = await _restoreLatestBackupIfNeeded();
      if (!restoredBackup) {
        await _rescheduleActiveTasks();
      }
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
    _scheduleNextRealtimeReminderTimer();
    notifyListeners();
  }

  Future<void> createTask(TaskModel task) async {
    final savedTask = await _databaseHelper.insertTask(task);
    if (!savedTask.statusSelesai) {
      await _scheduleRemindersSafely(savedTask);
    }
    await loadData();
    await _markLocalDataChanged();
    await _queueBackupForCurrentData();
    unawaited(_refreshRealtimeReminderMonitor());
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
    await _markLocalDataChanged();
    await _queueBackupForCurrentData();
    unawaited(_refreshRealtimeReminderMonitor());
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
    await _markLocalDataChanged();
    await _queueBackupForCurrentData();
    _scheduleNextRealtimeReminderTimer();
  }

  Future<void> createCourse(CourseModel course) async {
    await _databaseHelper.insertCourse(course);
    await loadData();
    await _markLocalDataChanged();
    await _queueBackupForCurrentData();
  }

  Future<void> updateCourse(
    CourseModel course, {
    required String previousName,
  }) async {
    await _databaseHelper.updateCourse(course, previousName: previousName);
    await loadData();
    await _markLocalDataChanged();
    await _queueBackupForCurrentData();
  }

  Future<void> deleteCourse(CourseModel course) async {
    final courseId = course.id;
    if (courseId == null) {
      return;
    }

    await _databaseHelper.deleteCourse(courseId);
    await loadData();
    await _markLocalDataChanged();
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
      await _markLocalDataChanged();
      await _queueBackupForCurrentData();
    }
  }

  Future<bool> signInWithGoogle() async {
    _isAccountSwitchInProgress = true;
    try {
      final profile = await _userProfileService.signInWithGoogle(_userProfile);
      if (profile == null) {
        _isAccountSwitchInProgress = false;
        _errorMessage = null;
        return false;
      }

      await _cancelActiveTaskReminders();
      _userProfile = profile;
      await _userProfileService.saveProfile(profile);
      await _activateLocalAccountStorage(profile.firebaseUid);
      await _restorePremiumStatus();
      await _migrateLegacyDataForCurrentAccount();
      await _loadLocalDataChangedAt();
      await _loadRealtimeReminderKeys();
      await loadData();
      _isAccountSwitchInProgress = false;
      await _loadBackupState();
      final restoredBackup = await _restoreLatestBackupIfNeeded();
      if (!restoredBackup) {
        await _rescheduleActiveTasks();
      }
      await _queueBackupForCurrentData();
      _errorMessage = null;
      notifyListeners();
      return true;
    } catch (error) {
      _isAccountSwitchInProgress = false;
      _errorMessage = _googleSignInErrorMessage(error);
      debugPrint('Google sign-in error: $error');
      notifyListeners();
      return false;
    }
  }

  Future<void> signOutFromGoogle() async {
    _isAccountSwitchInProgress = true;
    try {
      await _cancelActiveTaskReminders();
      final profile = await _userProfileService.signOutFromGoogle(_userProfile);
      _userProfile = profile;
      await _userProfileService.saveProfile(profile);
      await _activateLocalAccountStorage(null);
      await _restorePremiumStatus();
      await _loadLocalDataChangedAt();
      await _loadRealtimeReminderKeys();
      await loadData();
      _isAccountSwitchInProgress = false;
      await _rescheduleActiveTasks();
      _backupState = const DataBackupState.signedOut();
      _errorMessage = null;
      notifyListeners();
    } catch (error) {
      _isAccountSwitchInProgress = false;
      _errorMessage = 'Akun Google belum bisa dilepas.';
      debugPrint('Google sign-out error: $error');
      notifyListeners();
    }
  }

  String _googleSignInErrorMessage(Object error) {
    if (error is UserProfileException) {
      return error.message;
    }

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

  Future<void> restorePremiumStatus() async {
    await _restorePremiumStatus();
  }

  Future<void> activateLifetimePremium() async {
    try {
      await _premiumService.activateLifetimePremium();
      await _setPremiumStatus(true, rescheduleReminders: true);
      _errorMessage = null;
    } on PremiumException catch (error) {
      _errorMessage = error.message;
      notifyListeners();
      rethrow;
    } catch (error) {
      _errorMessage = 'Premium belum berhasil diaktifkan.';
      debugPrint('Activate premium error: $error');
      notifyListeners();
      throw const PremiumException('Premium belum berhasil diaktifkan.');
    }
  }

  Future<void> setVoiceReminderEnabled(bool value) async {
    if (!_isPremium) {
      _errorMessage = 'Text To Speech tersedia untuk pengguna Premium.';
      notifyListeners();
      return;
    }

    _voiceReminderEnabled = value;
    notifyListeners();
    await _voiceReminderService.setEnabled(value);
    if (value) {
      unawaited(_refreshRealtimeReminderMonitor());
      unawaited(runVoiceReminderCheck());
    }
    await _markLocalDataChanged();
    await _queueBackupForCurrentData();
  }

  Future<bool> pickCustomReminderSound() async {
    if (!_isPremium) {
      _errorMessage = 'Add Sound tersedia untuk pengguna Premium.';
      notifyListeners();
      return false;
    }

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
      await _markLocalDataChanged();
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
      await _markLocalDataChanged();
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

    await _restoreLatestBackupIfNeeded();
    await _queueBackupForCurrentData(tryNow: false);
    await _syncPendingBackup();
  }

  Future<void> runVoiceReminderCheck() async {
    if (!_isPremium || !_voiceReminderEnabled) {
      return;
    }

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
  }

  Future<void> _loadUserProfile() async {
    try {
      _userProfile = await _userProfileService.loadProfile();
    } catch (error) {
      _userProfile = const UserProfile();
      debugPrint('Load user profile error: $error');
    }
  }

  Future<void> _restorePremiumStatus() async {
    try {
      final isPremium = await _premiumService.restorePremiumOnLogin();
      await _setPremiumStatus(isPremium);
    } catch (error) {
      debugPrint('Restore premium status error: $error');
    }
  }

  Future<void> _setPremiumStatus(
    bool value, {
    bool rescheduleReminders = false,
  }) async {
    final changed = _isPremium != value;
    _isPremium = value;
    _notificationService.setCustomSoundEnabled(value);
    if (!value) {
      unawaited(_voiceReminderService.stop());
    }

    if (rescheduleReminders) {
      await _rescheduleActiveTasks();
    }

    if (changed || rescheduleReminders) {
      notifyListeners();
    }
  }

  Future<void> _loadBackupState() async {
    try {
      _backupState = await _dataBackupService.loadState(_backupAccountKey);
    } catch (error) {
      _backupState = const DataBackupState.signedOut();
      debugPrint('Load backup state error: $error');
    }
  }

  Future<void> _activateLocalAccountStorage(String? accountKey) async {
    await _databaseHelper.setActiveAccountKey(accountKey);
    _localDataChangedAt = null;
    _realtimeReminderKeys.clear();
  }

  Future<void> _migrateLegacyDataForCurrentAccount() async {
    try {
      final canMigrate =
          await _userProfileService.legacyProfileBelongsToCurrentAccount();
      if (!canMigrate) {
        return;
      }

      await _databaseHelper.migrateLegacyDatabaseToActiveAccountIfEmpty();
    } catch (error) {
      debugPrint('Legacy account data migration skipped: $error');
    }
  }

  Future<void> _rescheduleActiveTasks() async {
    for (final task in activeTasks) {
      await _scheduleRemindersSafely(task);
    }
  }

  Future<void> _cancelActiveTaskReminders() async {
    for (final task in activeTasks) {
      final taskId = task.id;
      if (taskId != null) {
        await _cancelRemindersSafely(taskId);
      }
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
    unawaited(_refreshRealtimeReminderMonitor());
  }

  Future<void> _refreshRealtimeReminderMonitor() async {
    await _runRealtimeReminderCheck();
    _scheduleNextRealtimeReminderTimer();
  }

  void _scheduleNextRealtimeReminderTimer() {
    _realtimeReminderTimer?.cancel();

    if (_isAccountSwitchInProgress || _isRealtimeReminderCheckRunning) {
      return;
    }

    final now = DateTime.now();
    final nextDueAt = _nextRealtimeReminderDueAt(now);
    if (nextDueAt == null) {
      return;
    }

    var delay = nextDueAt.difference(now);
    if (delay.isNegative) {
      delay = Duration.zero;
    } else if (delay > _maxRealtimeReminderTimerDelay) {
      delay = _maxRealtimeReminderTimerDelay;
    }

    _realtimeReminderTimer = Timer(
      delay,
      () => unawaited(_refreshRealtimeReminderMonitor()),
    );
  }

  void _startBackupSyncMonitor() {
    _backupSyncTimer?.cancel();
    _backupSyncTimer = Timer.periodic(_backupSyncInterval, (_) {
      unawaited(_runBackupSyncCycle());
    });
  }

  Future<void> _runBackupSyncCycle() async {
    if (_isAccountSwitchInProgress || _backupAccountKey == null) {
      return;
    }

    if (_backupState.lastSyncedAt == null &&
        !_backupState.hasPendingChanges &&
        !_backupState.isSyncing) {
      await _restoreLatestBackupIfNeeded();
      await _queueBackupForCurrentData(tryNow: false);
    }

    if (_backupState.hasPendingChanges) {
      await _syncPendingBackup();
    }
  }

  Future<bool> _restoreLatestBackupIfNeeded({bool? localHadUserData}) async {
    if (_isAccountSwitchInProgress) {
      return false;
    }

    final accountKey = _backupAccountKey;
    if (accountKey == null) {
      return false;
    }

    try {
      final remoteBackup = await _dataBackupService.fetchLatestBackup(
        accountKey: accountKey,
      );
      if (remoteBackup == null) {
        debugPrint('Restore backup skipped: no remote backup for $accountKey.');
        return false;
      }

      final remoteSnapshot = _backupSnapshotFromPayload(
        remoteBackup.payload,
        fallbackUpdatedAt: remoteBackup.modifiedTime,
      );
      final localSnapshot = await _currentBackupSnapshot(
        hasUserDataOverride: localHadUserData,
      );

      debugPrint(
        'Restore backup check for $accountKey: '
        'remoteTasks=${remoteSnapshot.tasks.length}, '
        'remoteCourses=${remoteSnapshot.courses.length}, '
        'localTasks=${localSnapshot.tasks.length}, '
        'localCourses=${localSnapshot.courses.length}.',
      );

      if (!_shouldRestoreRemoteBackup(remoteSnapshot, localSnapshot)) {
        debugPrint('Restore backup skipped: local data is newer or equivalent.');
        return false;
      }

      await _applyBackupSnapshot(remoteSnapshot, firebaseUid: accountKey);
      _backupState = _backupState.copyWith(
        status: DataBackupStatus.synced,
        hasPendingChanges: false,
        lastSyncedAt: remoteBackup.modifiedTime ?? remoteSnapshot.dataUpdatedAt,
        clearLastError: true,
      );
      notifyListeners();
      return true;
    } catch (error) {
      debugPrint('Restore latest backup error: $error');
      return false;
    }
  }

  Future<_BackupSnapshot> _currentBackupSnapshot({
    bool? hasUserDataOverride,
  }) async {
    final loadedTasks = await _databaseHelper.getTasks();
    final loadedCourses = await _databaseHelper.getCourses();
    if (_localDataChangedAt == null) {
      await _loadLocalDataChangedAt();
    }

    final hasTrackedUpdateTime = _localDataChangedAt != null;
    final dataUpdatedAt =
        _localDataChangedAt ??
        _inferLocalDataUpdatedAt(tasks: loadedTasks, courses: loadedCourses);

    return _BackupSnapshot(
      profile: _userProfile,
      tasks: loadedTasks,
      courses: loadedCourses,
      dataUpdatedAt: dataUpdatedAt,
      hasTrackedUpdateTime: hasTrackedUpdateTime,
      hasUserData:
          hasUserDataOverride ??
          _hasMeaningfulUserData(
            profile: _userProfile,
            tasks: loadedTasks,
            courses: loadedCourses,
          ),
    );
  }

  _BackupSnapshot _backupSnapshotFromPayload(
    Map<String, Object?> payload, {
    DateTime? fallbackUpdatedAt,
  }) {
    final tasks = _tasksFromPayload(payload['tasks']);
    final courses = _normalizeBackupCourses(
      _coursesFromPayload(payload['courses']),
      tasks,
    );
    final profileMap = _jsonObject(payload['profile']);
    final profile = profileMap == null
        ? const UserProfile()
        : UserProfile.fromJson(profileMap);
    final settings = _jsonObject(payload['settings']);

    final voiceReminderEnabled = settings?['voiceReminderEnabled'];
    final dataUpdatedAt =
        _parseDateTime(payload['dataUpdatedAt']) ??
        _parseDateTime(payload['generatedAt']) ??
        fallbackUpdatedAt;

    return _BackupSnapshot(
      profile: profile,
      tasks: tasks,
      courses: courses,
      dataUpdatedAt: dataUpdatedAt,
      hasTrackedUpdateTime: dataUpdatedAt != null,
      hasUserData: _hasMeaningfulUserData(
        profile: profile,
        tasks: tasks,
        courses: courses,
      ),
      voiceReminderEnabled: voiceReminderEnabled is bool
          ? voiceReminderEnabled
          : null,
    );
  }

  bool _shouldRestoreRemoteBackup(
    _BackupSnapshot remoteSnapshot,
    _BackupSnapshot localSnapshot,
  ) {
    if (!remoteSnapshot.hasUserData) {
      return false;
    }

    if (!localSnapshot.hasUserData) {
      return true;
    }

    final remoteUpdatedAt = remoteSnapshot.dataUpdatedAt;
    final localUpdatedAt = localSnapshot.dataUpdatedAt;
    if (remoteUpdatedAt == null ||
        localUpdatedAt == null ||
        !localSnapshot.hasTrackedUpdateTime) {
      return false;
    }

    return remoteUpdatedAt.isAfter(localUpdatedAt);
  }

  Future<void> _applyBackupSnapshot(
    _BackupSnapshot snapshot, {
    required String firebaseUid,
  }) async {
    await _databaseHelper.replaceBackupData(
      tasks: snapshot.tasks,
      courses: snapshot.courses,
    );

    final currentGooglePhoto = _userProfile.googlePhotoUrl.trim();
    final restoredProfile = snapshot.profile.copyWith(
      firebaseUid: firebaseUid,
      googleId: _userProfile.googleId,
      googleEmail: _userProfile.googleEmail,
      googlePhotoUrl: currentGooglePhoto.isNotEmpty
          ? currentGooglePhoto
          : snapshot.profile.googlePhotoUrl,
    );
    _userProfile = restoredProfile;
    await _userProfileService.saveProfile(restoredProfile);

    final restoredVoiceReminderEnabled = snapshot.voiceReminderEnabled;
    if (restoredVoiceReminderEnabled != null) {
      _voiceReminderEnabled = restoredVoiceReminderEnabled;
      await _voiceReminderService.setEnabled(restoredVoiceReminderEnabled);
    }

    await _setLocalDataChangedAt(snapshot.dataUpdatedAt ?? DateTime.now());
    await loadData();
    await _rescheduleActiveTasks();
    debugPrint(
      'Applied backup for $firebaseUid: '
      'tasks=${snapshot.tasks.length}, courses=${snapshot.courses.length}.',
    );
  }

  Future<void> _queueBackupForCurrentData({bool tryNow = true}) async {
    if (_isAccountSwitchInProgress) {
      return;
    }

    final accountKey = _backupAccountKey;
    if (accountKey == null) {
      _backupState = const DataBackupState.signedOut();
      notifyListeners();
      return;
    }

    try {
      final payload = await _buildBackupPayload();
      final taskCount = _listLength(payload['tasks']);
      final courseCount = _listLength(payload['courses']);
      debugPrint(
        'Queue backup for $accountKey: '
        'tasks=$taskCount, courses=$courseCount.',
      );
      _backupState = await _dataBackupService.queueBackup(
        accountKey: accountKey,
        payload: payload,
      );
      notifyListeners();

      if (tryNow) {
        unawaited(_syncPendingBackup());
      }
    } catch (error) {
      _backupState = _backupState.copyWith(
        status: DataBackupStatus.failed,
        hasPendingChanges: true,
        lastError: error is DataBackupException
            ? error.message
            : 'Backup belum bisa disiapkan.',
      );
      debugPrint('Queue backup error: $error');
      notifyListeners();
    }
  }

  Future<void> _syncPendingBackup() async {
    if (_isAccountSwitchInProgress || _isBackupSyncRunning) {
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
      final currentSqliteTasks = await _databaseHelper.getTasks();
      final currentCompletedTaskCount = currentSqliteTasks
          .where((task) => task.statusSelesai)
          .length;
      final currentActiveTaskCount =
          currentSqliteTasks.length - currentCompletedTaskCount;
      debugPrint(
        'BackupAudit before Firestore sync: uid=$accountKey, '
        'sqliteTasks=${currentSqliteTasks.length}, '
        'activeTasks=$currentActiveTaskCount, '
        'completedTasks=$currentCompletedTaskCount.',
      );
      _backupState = await _dataBackupService.syncPendingBackup(
        accountKey: accountKey,
      );
    } catch (error) {
      _backupState = _backupState.copyWith(
        status: DataBackupStatus.failed,
        hasPendingChanges: true,
        lastAttemptAt: DateTime.now(),
        lastError: error is DataBackupException
            ? error.message
            : 'Backup belum berhasil disimpan.',
      );
      debugPrint('Sync backup error: $error');
    } finally {
      _isBackupSyncRunning = false;
      final shouldSyncAgain =
          _backupAccountKey == accountKey &&
          _backupState.status == DataBackupStatus.pending &&
          _backupState.hasPendingChanges;
      notifyListeners();
      if (shouldSyncAgain) {
        unawaited(_syncPendingBackup());
      }
    }
  }

  Future<Map<String, Object?>> _buildBackupPayload() async {
    final loadedTasks = await _databaseHelper.getTasks();
    final loadedCourses = await _databaseHelper.getCourses();
    final backupUid = _backupAccountKey;
    final completedTaskCount = loadedTasks
        .where((task) => task.statusSelesai)
        .length;
    final activeTaskCount = loadedTasks.length - completedTaskCount;
    debugPrint(
      'BackupAudit build payload: uid=$backupUid, '
      'sqliteTasks=${loadedTasks.length}, activeTasks=$activeTaskCount, '
      'completedTasks=$completedTaskCount.',
    );
    final sortedTasks = List<TaskModel>.from(loadedTasks)
      ..sort((a, b) => (a.id ?? 0).compareTo(b.id ?? 0));
    final sortedCourses = List<CourseModel>.from(loadedCourses)
      ..sort((a, b) => (a.id ?? 0).compareTo(b.id ?? 0));
    final dataUpdatedAt =
        await _effectiveLocalDataUpdatedAt(
          tasks: loadedTasks,
          courses: loadedCourses,
        ) ??
        DateTime.now();
    final backupProfile = backupUid == null
        ? _userProfile
        : _userProfile.copyWith(firebaseUid: backupUid);
    final payloadTasks = sortedTasks.map((task) => task.toMap()).toList();
    final payloadCourses = sortedCourses
        .map((course) => course.toMap())
        .toList();
    debugPrint(
      'BackupAudit payload ready: uid=$backupUid, '
      'payloadTasks=${payloadTasks.length}, payloadCourses=${payloadCourses.length}.',
    );

    return {
      'schemaVersion': 1,
      'generatedAt': DateTime.now().toUtc().toIso8601String(),
      'dataUpdatedAt': dataUpdatedAt.toUtc().toIso8601String(),
      'source': 'CampusFlow Notes',
      'summary': {
        'taskCount': sortedTasks.length,
        'courseCount': sortedCourses.length,
      },
      'profile': backupProfile.toJson(),
      'tasks': payloadTasks,
      'courses': payloadCourses,
      'settings': {
        'voiceReminderEnabled': _voiceReminderEnabled,
        'customReminderSoundName': _customReminderSoundName,
      },
    };
  }

  String? get _backupAccountKey {
    return _userProfileService.currentFirebaseUid;
  }

  String? get _localAccountKey {
    final currentUid = _userProfileService.currentFirebaseUid;
    if (currentUid != null) {
      return currentUid;
    }

    final profileUid = _userProfile.firebaseUid.trim();
    return profileUid.isEmpty ? null : profileUid;
  }

  int _listLength(Object? value) {
    return value is List ? value.length : 0;
  }

  Future<void> _loadLocalDataChangedAt() async {
    final preferences = await SharedPreferences.getInstance();
    final savedMilliseconds = preferences.getInt(
      _accountScopedPreferenceKey(_localDataChangedAtPreference),
    );
    _localDataChangedAt = _dateTimeFromMilliseconds(savedMilliseconds);
  }

  Future<void> _markLocalDataChanged() async {
    await _setLocalDataChangedAt(DateTime.now());
  }

  Future<void> _setLocalDataChangedAt(DateTime value) async {
    _localDataChangedAt = value;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setInt(
      _accountScopedPreferenceKey(_localDataChangedAtPreference),
      value.millisecondsSinceEpoch,
    );
  }

  Future<DateTime?> _effectiveLocalDataUpdatedAt({
    required List<TaskModel> tasks,
    required List<CourseModel> courses,
  }) async {
    if (_localDataChangedAt == null) {
      await _loadLocalDataChangedAt();
    }

    return _localDataChangedAt ??
        _inferLocalDataUpdatedAt(tasks: tasks, courses: courses);
  }

  DateTime? _inferLocalDataUpdatedAt({
    required List<TaskModel> tasks,
    required List<CourseModel> courses,
  }) {
    DateTime? latest;

    void useIfLater(DateTime value) {
      if (latest == null || value.isAfter(latest!)) {
        latest = value;
      }
    }

    for (final task in tasks) {
      useIfLater(task.createdAt);
    }

    for (final course in courses.where(_isCustomCourse)) {
      useIfLater(course.createdAt);
    }

    return latest;
  }

  List<TaskModel> _tasksFromPayload(Object? value) {
    if (value is! List) {
      return const [];
    }

    final tasks = <TaskModel>[];
    for (final item in value) {
      final map = _jsonObject(item);
      if (map == null) {
        continue;
      }

      try {
        tasks.add(TaskModel.fromMap(map));
      } catch (error) {
        debugPrint('Skip invalid backup task: $error');
      }
    }

    return tasks;
  }

  List<CourseModel> _coursesFromPayload(Object? value) {
    if (value is! List) {
      return const [];
    }

    final courses = <CourseModel>[];
    for (final item in value) {
      final map = _jsonObject(item);
      if (map == null) {
        continue;
      }

      try {
        courses.add(CourseModel.fromMap(map));
      } catch (error) {
        debugPrint('Skip invalid backup course: $error');
      }
    }

    return courses;
  }

  List<CourseModel> _normalizeBackupCourses(
    List<CourseModel> courses,
    List<TaskModel> tasks,
  ) {
    final normalized = <CourseModel>[];
    final seenNames = <String>{};

    void addCourse(CourseModel course) {
      final name = course.name.trim();
      if (name.isEmpty) {
        return;
      }

      final key = name.toLowerCase();
      if (!seenNames.add(key)) {
        return;
      }

      normalized.add(
        course.copyWith(name: name, lecturer: course.lecturer.trim()),
      );
    }

    for (final course in courses) {
      addCourse(course);
    }

    for (final task in tasks) {
      final courseName = task.mataKuliah.trim();
      if (courseName.isEmpty) {
        continue;
      }

      addCourse(CourseModel(name: courseName, createdAt: task.createdAt));
    }

    if (normalized.isEmpty) {
      for (final courseName in DatabaseHelper.defaultCourseNames) {
        addCourse(CourseModel(name: courseName));
      }
    }

    return normalized;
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

  DateTime? _parseDateTime(Object? value) {
    if (value is String && value.trim().isNotEmpty) {
      return DateTime.tryParse(value)?.toLocal();
    }

    if (value is int) {
      return _dateTimeFromMilliseconds(value);
    }

    return null;
  }

  DateTime? _dateTimeFromMilliseconds(int? value) {
    if (value == null || value <= 0) {
      return null;
    }

    return DateTime.fromMillisecondsSinceEpoch(value);
  }

  bool _hasMeaningfulUserData({
    required UserProfile profile,
    required List<TaskModel> tasks,
    required List<CourseModel> courses,
  }) {
    return tasks.isNotEmpty ||
        _hasStudentProfileData(profile) ||
        courses.any(_isCustomCourse);
  }

  bool _hasStudentProfileData(UserProfile profile) {
    final academicFields = [
      profile.nim,
      profile.faculty,
      profile.major,
      profile.campus,
      profile.photoPath,
    ];

    if (academicFields.any((value) => value.trim().isNotEmpty)) {
      return true;
    }

    return profile.name.trim().isNotEmpty;
  }

  bool _isCustomCourse(CourseModel course) {
    final name = course.name.trim();
    if (name.isEmpty) {
      return false;
    }

    if (course.lecturer.trim().isNotEmpty) {
      return true;
    }

    return !DatabaseHelper.defaultCourseNames.any(
      (defaultName) => defaultName.toLowerCase() == name.toLowerCase(),
    );
  }

  Future<void> _runRealtimeReminderCheck() async {
    if (_isAccountSwitchInProgress || _isRealtimeReminderCheckRunning) {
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
        await _speakRealtimeReminder(task, offset);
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
      _scheduleNextRealtimeReminderTimer();
    }
  }

  Future<void> _speakRealtimeReminder(
    TaskModel task,
    Duration offset,
  ) async {
    if (!_isPremium || !_voiceReminderEnabled) {
      return;
    }

    try {
      await _notificationService.waitForNotificationSoundBeforeTts();
      await _voiceReminderService.speakNotification(
        NotificationService.buildSpokenReminder(task, offset),
        taskId: task.id,
      );
    } catch (error) {
      debugPrint('Realtime voice reminder error for task ${task.id}: $error');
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

  DateTime? _nextRealtimeReminderDueAt(DateTime now) {
    DateTime? nearestDueAt;

    for (final task in activeTasks) {
      if (task.id == null || task.statusSelesai) {
        continue;
      }

      for (final offset in NotificationService.reminderOffsets) {
        final reminderKey = _realtimeReminderKey(task, offset);
        if (_realtimeReminderKeys.contains(reminderKey)) {
          continue;
        }

        final dueAt = task.deadline.subtract(offset);
        if (dueAt.isBefore(now.subtract(_realtimeReminderWindow))) {
          continue;
        }

        if (nearestDueAt == null || dueAt.isBefore(nearestDueAt)) {
          nearestDueAt = dueAt;
        }
      }
    }

    return nearestDueAt;
  }

  Future<void> _loadRealtimeReminderKeys() async {
    final preferences = await SharedPreferences.getInstance();
    _realtimeReminderKeys
      ..clear()
      ..addAll(
        preferences.getStringList(
              _accountScopedPreferenceKey(_realtimeReminderKeysPreference),
            ) ??
            const [],
      );
  }

  Future<void> _saveRealtimeReminderKeys() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList(
      _accountScopedPreferenceKey(_realtimeReminderKeysPreference),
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

  String _accountScopedPreferenceKey(String preferenceKey) {
    final accountKey = _localAccountKey;
    if (accountKey == null) {
      return '$preferenceKey.local';
    }

    final suffix = base64Url
        .encode(utf8.encode(accountKey))
        .replaceAll('=', '');
    return '$preferenceKey.$suffix';
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }
}

class _BackupSnapshot {
  const _BackupSnapshot({
    required this.profile,
    required this.tasks,
    required this.courses,
    required this.hasUserData,
    required this.hasTrackedUpdateTime,
    this.dataUpdatedAt,
    this.voiceReminderEnabled,
  });

  final UserProfile profile;
  final List<TaskModel> tasks;
  final List<CourseModel> courses;
  final DateTime? dataUpdatedAt;
  final bool hasUserData;
  final bool hasTrackedUpdateTime;
  final bool? voiceReminderEnabled;
}
