class UserProfile {
  const UserProfile({
    this.name = '',
    this.nim = '',
    this.faculty = '',
    this.major = '',
    this.campus = '',
    this.photoPath = '',
    this.firebaseUid = '',
    this.googleId = '',
    this.googleEmail = '',
    this.googlePhotoUrl = '',
  });

  final String name;
  final String nim;
  final String faculty;
  final String major;
  final String campus;
  final String photoPath;
  final String firebaseUid;
  final String googleId;
  final String googleEmail;
  final String googlePhotoUrl;

  bool get isGoogleConnected => googleEmail.trim().isNotEmpty;
  bool get hasLocalPhoto => photoPath.trim().isNotEmpty;
  bool get hasGooglePhoto => googlePhotoUrl.trim().isNotEmpty;

  String get displayName {
    final trimmedName = name.trim();
    return trimmedName.isEmpty ? 'Mahasiswa' : trimmedName;
  }

  String get subtitle {
    final trimmedNim = nim.trim();
    if (trimmedNim.isNotEmpty) {
      return 'NIM $trimmedNim';
    }

    final trimmedEmail = googleEmail.trim();
    if (trimmedEmail.isNotEmpty) {
      return trimmedEmail;
    }

    final trimmedCampus = campus.trim();
    if (trimmedCampus.isNotEmpty) {
      return trimmedCampus;
    }

    return 'Pengguna CampusFlow Notes';
  }

  UserProfile copyWith({
    String? name,
    String? nim,
    String? faculty,
    String? major,
    String? campus,
    String? photoPath,
    String? firebaseUid,
    String? googleId,
    String? googleEmail,
    String? googlePhotoUrl,
  }) {
    return UserProfile(
      name: name ?? this.name,
      nim: nim ?? this.nim,
      faculty: faculty ?? this.faculty,
      major: major ?? this.major,
      campus: campus ?? this.campus,
      photoPath: photoPath ?? this.photoPath,
      firebaseUid: firebaseUid ?? this.firebaseUid,
      googleId: googleId ?? this.googleId,
      googleEmail: googleEmail ?? this.googleEmail,
      googlePhotoUrl: googlePhotoUrl ?? this.googlePhotoUrl,
    );
  }

  UserProfile disconnectGoogle() {
    return copyWith(
      firebaseUid: '',
      googleId: '',
      googleEmail: '',
      googlePhotoUrl: '',
    );
  }

  Map<String, Object?> toJson() {
    return {
      'name': name,
      'nim': nim,
      'faculty': faculty,
      'major': major,
      'campus': campus,
      'photoPath': photoPath,
      'firebaseUid': firebaseUid,
      'googleId': googleId,
      'googleEmail': googleEmail,
      'googlePhotoUrl': googlePhotoUrl,
    };
  }

  factory UserProfile.fromJson(Map<String, Object?> json) {
    return UserProfile(
      name: (json['name'] as String?) ?? '',
      nim: (json['nim'] as String?) ?? '',
      faculty: (json['faculty'] as String?) ?? '',
      major: (json['major'] as String?) ?? '',
      campus: (json['campus'] as String?) ?? '',
      photoPath: (json['photoPath'] as String?) ?? '',
      firebaseUid: (json['firebaseUid'] as String?) ?? '',
      googleId: (json['googleId'] as String?) ?? '',
      googleEmail: (json['googleEmail'] as String?) ?? '',
      googlePhotoUrl: (json['googlePhotoUrl'] as String?) ?? '',
    );
  }
}
