import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/course_model.dart';
import '../models/user_profile_model.dart';
import '../providers/task_provider.dart';
import '../services/data_backup_service.dart';
import '../services/profile_photo_service.dart';
import '../theme/app_theme.dart';
import '../utils/profile_image_provider.dart';
import '../widgets/premium_gate.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<TaskProvider>(
      builder: (context, provider, _) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
          children: [
            _ProfileHeader(
              profile: provider.userProfile,
              onEdit: () => _showProfileForm(context, provider.userProfile),
            ),
            const SizedBox(height: 16),
            _GoogleAccountPanel(provider: provider),
            const SizedBox(height: 16),
            _BackupPanel(provider: provider),
            const SizedBox(height: 16),
            _ProfileDetailPanel(profile: provider.userProfile),
            const SizedBox(height: 16),
            _CoursePanel(provider: provider),
            const SizedBox(height: 16),
            if (!provider.isPremium) ...[
              PremiumUpgradeCard(
                onOpenPremium: () => showPremiumPurchaseFlow(context),
              ),
              const SizedBox(height: 16),
            ],
            provider.isPremium
                ? _ReminderSoundPanel(provider: provider)
                : PremiumPreview(
                    child: _ReminderSoundPanel(provider: provider),
                  ),
            const SizedBox(height: 16),
            provider.isPremium
                ? _VoiceReminderSettingsPanel(provider: provider)
                : PremiumPreview(
                    child: _VoiceReminderSettingsPanel(provider: provider),
                  ),
            const SizedBox(height: 16),
            const _InfoTile(
              icon: Icons.notifications_active_rounded,
              title: 'Smart Deadline Reminder',
              subtitle:
                  'Notifikasi otomatis dijadwalkan saat deadline tiba, H-1, '
                  '12 jam, 6 jam, 5 jam, 3 jam, 2 jam, 1 jam, 50 menit, '
                  '40 menit, 30 menit, 20 menit, 10 menit, 5 menit, 4 menit, '
                  '3 menit, 2 menit, dan 1 menit sebelum deadline.',
            ),
          ],
        );
      },
    );
  }

  Future<void> _showProfileForm(
    BuildContext context,
    UserProfile profile,
  ) async {
    final result = await showModalBottomSheet<UserProfile>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ProfileFormSheet(initialProfile: profile),
    );

    if (result == null || !context.mounted) {
      return;
    }

    await context.read<TaskProvider>().saveUserProfile(result);
    if (!context.mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Profil berhasil disimpan.')),
      );
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({required this.profile, required this.onEdit});

  final UserProfile profile;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final imageProvider = buildProfileImageProvider(
      localPath: profile.photoPath,
      networkUrl: profile.googlePhotoUrl,
    );
    final initials = _profileInitials(profile.displayName);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.cardDecoration(),
      child: Row(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              gradient: imageProvider == null ? AppTheme.primaryGradient : null,
              image: imageProvider == null
                  ? null
                  : DecorationImage(image: imageProvider, fit: BoxFit.cover),
              borderRadius: BorderRadius.circular(18),
            ),
            alignment: Alignment.center,
            child: imageProvider == null
                ? Text(
                    initials,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.foreground,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  profile.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.mutedForeground,
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
          IconButton.filledTonal(
            tooltip: 'Edit profil',
            onPressed: onEdit,
            style: IconButton.styleFrom(
              backgroundColor: AppColors.muted,
              foregroundColor: AppColors.mutedForeground,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadii.control),
              ),
            ),
            icon: const Icon(Icons.edit_rounded),
          ),
        ],
      ),
    );
  }
}

String _profileInitials(String value) {
  final words = value
      .trim()
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .toList();
  if (words.isEmpty) {
    return 'CF';
  }
  if (words.length == 1) {
    final word = words.first;
    return word.substring(0, word.length < 2 ? word.length : 2).toUpperCase();
  }
  return '${words.first[0]}${words.last[0]}'.toUpperCase();
}

class _PanelIcon extends StatelessWidget {
  const _PanelIcon({
    required this.icon,
    required this.color,
    required this.backgroundColor,
  });

  final IconData icon;
  final Color color;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: AppTheme.softIconDecoration(color: backgroundColor),
      child: Icon(icon, color: color, size: 18),
    );
  }
}

class _GoogleAccountPanel extends StatelessWidget {
  const _GoogleAccountPanel({required this.provider});

  final TaskProvider provider;

  @override
  Widget build(BuildContext context) {
    final profile = provider.userProfile;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _PanelIcon(
                icon: Icons.mail_rounded,
                color: AppColors.blue,
                backgroundColor: AppColors.blueSoft,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.isGoogleConnected
                          ? 'Google terhubung'
                          : 'Login Google',
                      style: const TextStyle(
                        color: AppColors.foreground,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      profile.isGoogleConnected
                          ? profile.googleEmail
                          : 'Hubungkan akun untuk backup Firestore dan '
                                'restore otomatis.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.mutedForeground,
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (profile.isGoogleConnected)
            OutlinedButton.icon(
              onPressed: () => _signOut(context),
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Keluar dari Google'),
            )
          else
            FilledButton.icon(
              onPressed: () => _signIn(context),
              icon: const Icon(Icons.login_rounded),
              label: const Text('Login dengan Google'),
            ),
        ],
      ),
    );
  }

  Future<void> _signIn(BuildContext context) async {
    final success = await context.read<TaskProvider>().signInWithGoogle();
    if (!context.mounted) {
      return;
    }

    _showProfileMessage(
      context,
      success
          ? 'Akun Google berhasil terhubung.'
          : provider.errorMessage ?? 'Login Google dibatalkan.',
    );
  }

  Future<void> _signOut(BuildContext context) async {
    await context.read<TaskProvider>().signOutFromGoogle();
    if (!context.mounted) {
      return;
    }

    _showProfileMessage(context, 'Akun Google dilepas dari profil.');
  }

  void _showProfileMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _BackupPanel extends StatelessWidget {
  const _BackupPanel({required this.provider});

  final TaskProvider provider;

  @override
  Widget build(BuildContext context) {
    final state = provider.backupState;
    final isConnected = provider.isBackupAvailable;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _PanelIcon(
                icon: _backupIcon(state.status, isConnected),
                color: isConnected
                    ? AppColors.green
                    : AppColors.mutedForeground,
                backgroundColor: isConnected
                    ? AppColors.greenSoft
                    : AppColors.muted,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _backupTitle(state.status, isConnected),
                      style: const TextStyle(
                        color: AppColors.foreground,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _backupSubtitle(state, isConnected),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.mutedForeground,
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (isConnected)
            FilledButton.icon(
              onPressed: !state.isSyncing ? () => _syncNow(context) : null,
              icon: Icon(
                state.isSyncing
                    ? Icons.sync_rounded
                    : Icons.cloud_upload_rounded,
              ),
              label: Text(
                state.isSyncing ? 'Menyimpan backup' : 'Backup Firestore',
              ),
            )
          else
            FilledButton.icon(
              onPressed: () => _signInForBackup(context),
              icon: const Icon(Icons.login_rounded),
              label: const Text('Login untuk backup'),
            ),
        ],
      ),
    );
  }

  Future<void> _signInForBackup(BuildContext context) async {
    final success = await context.read<TaskProvider>().signInWithGoogle();
    if (!context.mounted) {
      return;
    }

    final provider = context.read<TaskProvider>();
    final message = success
        ? 'Login berhasil. Backup dan restore Firestore berjalan otomatis.'
        : provider.errorMessage ?? 'Login Google dibatalkan.';

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _syncNow(BuildContext context) async {
    await context.read<TaskProvider>().syncBackupNow();
    if (!context.mounted) {
      return;
    }

    final state = context.read<TaskProvider>().backupState;
    final message = switch (state.status) {
      DataBackupStatus.synced => 'Backup Firestore berhasil disimpan.',
      DataBackupStatus.offline =>
        'Jaringan belum memadai. Backup akan dicoba lagi otomatis.',
      DataBackupStatus.failed =>
        state.lastError ?? 'Backup belum berhasil disimpan.',
      _ => 'Backup disiapkan.',
    };

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  IconData _backupIcon(DataBackupStatus status, bool isConnected) {
    if (!isConnected) {
      return Icons.cloud_off_rounded;
    }

    return switch (status) {
      DataBackupStatus.synced => Icons.cloud_done_rounded,
      DataBackupStatus.syncing => Icons.sync_rounded,
      DataBackupStatus.offline => Icons.signal_wifi_connected_no_internet_4,
      DataBackupStatus.failed => Icons.error_outline_rounded,
      _ => Icons.cloud_upload_rounded,
    };
  }

  String _backupTitle(DataBackupStatus status, bool isConnected) {
    if (!isConnected) {
      return 'Backup Firestore belum aktif';
    }

    return switch (status) {
      DataBackupStatus.synced => 'Backup Firestore tersimpan',
      DataBackupStatus.syncing => 'Backup Firestore berjalan',
      DataBackupStatus.offline => 'Menunggu jaringan',
      DataBackupStatus.failed => 'Backup tertunda',
      _ => 'Backup Firestore siap',
    };
  }

  String _backupSubtitle(DataBackupState state, bool isConnected) {
    if (!isConnected) {
      return 'Login Google untuk backup Firestore dan restore otomatis di '
          'perangkat baru.';
    }

    final lastSynced = _formatBackupTime(state.lastSyncedAt);
    return switch (state.status) {
      DataBackupStatus.synced =>
        lastSynced == null
            ? 'Data terbaru sudah tersimpan di Firestore.'
            : 'Terakhir backup Firestore $lastSynced.',
      DataBackupStatus.syncing => 'Data sedang diunggah ke Firestore.',
      DataBackupStatus.offline =>
        'Backup akan diperbarui otomatis saat jaringan memadai.',
      DataBackupStatus.failed =>
        state.lastError ?? 'Backup belum berhasil disimpan.',
      _ =>
        state.hasPendingChanges
            ? 'Ada perubahan data yang menunggu backup.'
            : 'Backup siap dipakai untuk restore otomatis.',
    };
  }

  String? _formatBackupTime(DateTime? value) {
    if (value == null) {
      return null;
    }

    return DateFormat('dd/MM/yyyy HH:mm').format(value.toLocal());
  }
}

class _ProfileDetailPanel extends StatelessWidget {
  const _ProfileDetailPanel({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Data Mahasiswa', style: AppTheme.sectionTitleStyle),
          const SizedBox(height: 12),
          _ProfileInfoRow(
            icon: Icons.badge_outlined,
            label: 'Nama',
            value: profile.name,
          ),
          _ProfileInfoRow(
            icon: Icons.confirmation_number_outlined,
            label: 'NIM',
            value: profile.nim,
          ),
          _ProfileInfoRow(
            icon: Icons.account_balance_outlined,
            label: 'Fakultas',
            value: profile.faculty,
          ),
          _ProfileInfoRow(
            icon: Icons.menu_book_outlined,
            label: 'Jurusan',
            value: profile.major,
          ),
          _ProfileInfoRow(
            icon: Icons.location_city_outlined,
            label: 'Kampus',
            value: profile.campus,
          ),
        ],
      ),
    );
  }
}

class _ProfileInfoRow extends StatelessWidget {
  const _ProfileInfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final normalizedValue = value.trim();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.mutedForeground),
          const SizedBox(width: 12),
          SizedBox(
            width: 82,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.mutedForeground,
                fontSize: 13,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
          Expanded(
            child: Text(
              normalizedValue.isEmpty ? 'Belum diisi' : normalizedValue,
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: normalizedValue.isEmpty
                    ? AppColors.mutedForeground
                    : AppColors.foreground,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileFormSheet extends StatefulWidget {
  const _ProfileFormSheet({required this.initialProfile});

  final UserProfile initialProfile;

  @override
  State<_ProfileFormSheet> createState() => _ProfileFormSheetState();
}

class _ProfileFormSheetState extends State<_ProfileFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _photoService = ProfilePhotoService();

  late final TextEditingController _nameController;
  late final TextEditingController _nimController;
  late final TextEditingController _facultyController;
  late final TextEditingController _majorController;
  late final TextEditingController _campusController;
  late String _photoPath;
  bool _isPickingPhoto = false;

  @override
  void initState() {
    super.initState();
    final profile = widget.initialProfile;
    _nameController = TextEditingController(text: profile.name);
    _nimController = TextEditingController(text: profile.nim);
    _facultyController = TextEditingController(text: profile.faculty);
    _majorController = TextEditingController(text: profile.major);
    _campusController = TextEditingController(text: profile.campus);
    _photoPath = profile.photoPath;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _nimController.dispose();
    _facultyController.dispose();
    _majorController.dispose();
    _campusController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    setState(() => _isPickingPhoto = true);
    try {
      final selection = await _photoService.pickProfilePhoto();
      if (!mounted || selection == null) {
        return;
      }

      setState(() => _photoPath = selection.path);
    } on MissingPluginException {
      _showMessage('Pemilih foto belum tersedia di perangkat ini.');
    } on PlatformException catch (error) {
      _showMessage(error.message ?? 'Foto profil belum bisa dipilih.');
    } catch (_) {
      _showMessage('Foto profil belum bisa dipilih.');
    } finally {
      if (mounted) {
        setState(() => _isPickingPhoto = false);
      }
    }
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    Navigator.of(context).pop(
      widget.initialProfile.copyWith(
        name: _nameController.text,
        nim: _nimController.text,
        faculty: _facultyController.text,
        major: _majorController.text,
        campus: _campusController.text,
        photoPath: _photoPath,
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final imageProvider = buildProfileImageProvider(
      localPath: _photoPath,
      networkUrl: widget.initialProfile.googlePhotoUrl,
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD0D5DD),
                    borderRadius: BorderRadius.circular(AppRadii.control),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Edit profil',
                style: TextStyle(
                  color: AppColors.foreground,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 18),
              Center(
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 42,
                      backgroundColor: Theme.of(
                        context,
                      ).colorScheme.primary.withValues(alpha: 0.12),
                      backgroundImage: imageProvider,
                      child: imageProvider == null
                          ? Icon(
                              Icons.person_rounded,
                              size: 40,
                              color: AppColors.primary,
                            )
                          : null,
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      alignment: WrapAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _isPickingPhoto ? null : _pickPhoto,
                          icon: const Icon(Icons.photo_camera_rounded),
                          label: Text(
                            _isPickingPhoto ? 'Memilih foto' : 'Pilih foto',
                          ),
                        ),
                        if (_photoPath.trim().isNotEmpty)
                          OutlinedButton.icon(
                            onPressed: () => setState(() => _photoPath = ''),
                            icon: const Icon(Icons.delete_outline_rounded),
                            label: const Text('Hapus foto'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Nama',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Nama wajib diisi';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _nimController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'NIM',
                  prefixIcon: Icon(Icons.confirmation_number_outlined),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _facultyController,
                decoration: const InputDecoration(
                  labelText: 'Fakultas',
                  prefixIcon: Icon(Icons.account_balance_outlined),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _majorController,
                decoration: const InputDecoration(
                  labelText: 'Jurusan',
                  prefixIcon: Icon(Icons.menu_book_outlined),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _campusController,
                decoration: const InputDecoration(
                  labelText: 'Nama kampus',
                  prefixIcon: Icon(Icons.location_city_outlined),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.save_rounded),
                label: const Text('Simpan profil'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadii.card),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReminderSoundPanel extends StatelessWidget {
  const _ReminderSoundPanel({required this.provider});

  final TaskProvider provider;

  @override
  Widget build(BuildContext context) {
    final soundName =
        provider.customReminderSoundName ?? 'Suara bawaan sistem aktif';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _PanelIcon(
                icon: Icons.music_note_rounded,
                color: AppColors.violet,
                backgroundColor: AppColors.violetSoft,
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Suara Notifikasi',
                  style: TextStyle(
                    color: AppColors.foreground,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            soundName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.mutedForeground,
              fontSize: 12,
              fontWeight: FontWeight.w400,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: provider.isPremium
                    ? () => _pickCustomReminderSound(context)
                    : () => _showPremiumFeatureMessage(context),
                icon: const Icon(Icons.audio_file_rounded),
                label: const Text('Pilih MP3 perangkat'),
              ),
              if (provider.hasCustomReminderSound)
                OutlinedButton.icon(
                  onPressed: () async {
                    await provider.clearCustomReminderSound();
                    if (!context.mounted) {
                      return;
                    }

                    _showSoundMessage(context, 'Suara bawaan sistem aktif.');
                  },
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: const Text('Pakai bawaan'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _pickCustomReminderSound(BuildContext context) async {
    final selected = await provider.pickCustomReminderSound();
    if (!context.mounted) {
      return;
    }

    _showSoundMessage(
      context,
      selected
          ? 'Suara notifikasi berhasil dipilih.'
          : provider.errorMessage ?? 'Pemilihan suara dibatalkan.',
    );
  }

  void _showSoundMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _showPremiumFeatureMessage(BuildContext context) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Add Sound tersedia untuk pengguna Premium.'),
        ),
      );
  }
}

class _VoiceReminderSettingsPanel extends StatelessWidget {
  const _VoiceReminderSettingsPanel({required this.provider});

  final TaskProvider provider;

  @override
  Widget build(BuildContext context) {
    final isPremium = provider.isPremium;
    final isVoiceEnabled = provider.voiceReminderEnabled;
    final title = isPremium && isVoiceEnabled
        ? 'Voice Reminder aktif'
        : 'Voice Reminder nonaktif';
    final String subtitle;
    if (!isPremium) {
      subtitle = 'Text To Speech tersedia untuk pengguna Premium.';
    } else if (isVoiceEnabled) {
      subtitle = 'Teks to speech menyala, sound notifikasi tetap aktif.';
    } else {
      subtitle = 'Teks to speech mati, sound notifikasi tetap aktif.';
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.cardDecoration(),
      child: Row(
        children: [
          const _PanelIcon(
            icon: Icons.record_voice_over_rounded,
            color: AppColors.primary,
            backgroundColor: AppColors.primarySoft,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.foreground,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: AppColors.mutedForeground,
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: isVoiceEnabled,
            onChanged: isPremium
                ? (value) => _toggleVoiceReminder(context, value)
                : null,
          ),
        ],
      ),
    );
  }

  Future<void> _toggleVoiceReminder(BuildContext context, bool value) async {
    final provider = context.read<TaskProvider>();
    await provider.setVoiceReminderEnabled(value);
    if (value) {
      await provider.runVoiceReminderCheck();
    }
    if (!context.mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            value
                ? 'Voice Reminder aktif.'
                : 'Voice Reminder dimatikan. Sound tetap aktif.',
          ),
        ),
      );
  }
}

class _CoursePanel extends StatelessWidget {
  const _CoursePanel({required this.provider});

  final TaskProvider provider;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Mata Kuliah', style: AppTheme.sectionTitleStyle),
              ),
              SizedBox(
                width: 34,
                height: 34,
                child: IconButton.filled(
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadii.control),
                    ),
                  ),
                  tooltip: 'Tambah mata kuliah',
                  onPressed: () => _showCourseForm(context),
                  icon: const Icon(Icons.add_rounded),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (provider.courses.isEmpty)
            const Text('Belum ada mata kuliah.')
          else
            ...provider.courses.map(
              (course) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _CourseTile(
                  course: course,
                  taskCount: provider.tasks
                      .where((task) => task.mataKuliah == course.name)
                      .length,
                  onEdit: () => _showCourseForm(context, course: course),
                  onDelete: () => provider.deleteCourse(course),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _showCourseForm(
    BuildContext context, {
    CourseModel? course,
  }) async {
    final result = await showModalBottomSheet<CourseModel>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _CourseFormSheet(initialCourse: course),
    );

    if (result == null || !context.mounted) {
      return;
    }

    if (result.id == null) {
      await context.read<TaskProvider>().createCourse(result);
    } else {
      await context.read<TaskProvider>().updateCourse(
        result,
        previousName: course?.name ?? result.name,
      );
    }
  }
}

class _CourseTile extends StatelessWidget {
  const _CourseTile({
    required this.course,
    required this.taskCount,
    required this.onEdit,
    required this.onDelete,
  });

  final CourseModel course;
  final int taskCount;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: AppColors.muted,
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: AppTheme.softIconDecoration(
              color: AppColors.primarySoft,
            ),
            child: const Icon(
              Icons.book_rounded,
              color: AppColors.primary,
              size: 17,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  course.name,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.foreground,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  course.lecturer.trim().isEmpty
                      ? '$taskCount tugas'
                      : '${course.lecturer} - $taskCount tugas',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.mutedForeground,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 32,
            height: 32,
            child: IconButton(
              tooltip: 'Edit',
              onPressed: onEdit,
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.edit_rounded, size: 17),
            ),
          ),
          SizedBox(
            width: 32,
            height: 32,
            child: IconButton(
              tooltip: 'Hapus',
              onPressed: onDelete,
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.delete_outline_rounded, size: 17),
            ),
          ),
        ],
      ),
    );
  }
}

class _CourseFormSheet extends StatefulWidget {
  const _CourseFormSheet({this.initialCourse});

  final CourseModel? initialCourse;

  @override
  State<_CourseFormSheet> createState() => _CourseFormSheetState();
}

class _CourseFormSheetState extends State<_CourseFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _lecturerController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.initialCourse?.name ?? '',
    );
    _lecturerController = TextEditingController(
      text: widget.initialCourse?.lecturer ?? '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _lecturerController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final initial = widget.initialCourse;
    Navigator.of(context).pop(
      CourseModel(
        id: initial?.id,
        name: _nameController.text.trim(),
        lecturer: _lecturerController.text.trim(),
        createdAt: initial?.createdAt,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final isEditing = widget.initialCourse != null;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isEditing ? 'Edit mata kuliah' : 'Tambah mata kuliah',
                style: const TextStyle(
                  color: AppColors.foreground,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Nama mata kuliah',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Nama mata kuliah wajib diisi';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _lecturerController,
                decoration: const InputDecoration(
                  labelText: 'Dosen pengampu',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _submit,
                icon: Icon(isEditing ? Icons.save_rounded : Icons.add_rounded),
                label: Text(
                  isEditing ? 'Simpan mata kuliah' : 'Tambah mata kuliah',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.cardDecoration(),
      child: Row(
        children: [
          _PanelIcon(
            icon: icon,
            color: AppColors.amber,
            backgroundColor: AppColors.amberSoft,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.foreground,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: AppColors.mutedForeground,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
