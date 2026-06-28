import 'package:flutter/services.dart';

class ProfilePhotoSelection {
  const ProfilePhotoSelection({
    required this.path,
    required this.name,
  });

  final String path;
  final String name;
}

class ProfilePhotoService {
  static const _channel = MethodChannel('campusflow_notes/profile_photo');

  Future<ProfilePhotoSelection?> pickProfilePhoto() async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'pickProfilePhoto',
    );
    if (result == null) {
      return null;
    }

    final path = result['path'] as String?;
    final name = result['name'] as String?;
    if (path == null || path.trim().isEmpty) {
      return null;
    }

    return ProfilePhotoSelection(
      path: path,
      name: (name == null || name.trim().isEmpty) ? 'Foto profil' : name,
    );
  }
}
