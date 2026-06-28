import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_profile_model.dart';

class UserProfileException implements Exception {
  const UserProfileException(this.message);

  final String message;

  @override
  String toString() => message;
}

class UserProfileService {
  UserProfileService({
    GoogleSignIn? googleSignIn,
    FirebaseAuth? firebaseAuth,
  }) : _googleSignIn = googleSignIn ?? GoogleSignIn(scopes: _profileScopes),
       _firebaseAuth = firebaseAuth;

  static const _profilePreferenceKey = 'campusflow_user_profile';
  static const _profileScopes = ['email', 'profile'];

  final GoogleSignIn _googleSignIn;
  final FirebaseAuth? _firebaseAuth;

  FirebaseAuth? get _auth {
    if (_firebaseAuth != null) {
      return _firebaseAuth;
    }

    if (Firebase.apps.isEmpty) {
      return null;
    }

    return FirebaseAuth.instance;
  }

  String? get currentFirebaseUid {
    final uid = _auth?.currentUser?.uid.trim() ?? '';
    return uid.isEmpty ? null : uid;
  }

  Future<UserProfile> loadProfile() async {
    final preferences = await SharedPreferences.getInstance();
    final accountKey = currentFirebaseUid;
    final encodedProfile = preferences.getString(
      _profilePreferenceKeyFor(accountKey),
    );
    var profile = _decodeProfile(encodedProfile);
    if (profile == null && accountKey != null) {
      profile = _legacyProfileForCurrentAccount(preferences, accountKey);
      if (profile != null) {
        await preferences.setString(
          _profilePreferenceKeyFor(accountKey),
          jsonEncode(profile.toJson()),
        );
      }
    }
    return _mergeCurrentFirebaseUser(profile ?? const UserProfile());
  }

  Future<void> saveProfile(UserProfile profile) async {
    final preferences = await SharedPreferences.getInstance();
    final accountKey = _profileAccountKey(profile);
    await preferences.setString(
      _profilePreferenceKeyFor(accountKey),
      jsonEncode(profile.toJson()),
    );
  }

  Future<UserProfile?> signInWithGoogle(UserProfile currentProfile) async {
    final account = await _googleSignIn.signIn();
    if (account == null) {
      return null;
    }

    final auth = _auth;
    if (auth == null) {
      await _googleSignIn.signOut();
      throw const UserProfileException(
        'Firebase belum dikonfigurasi. Tambahkan konfigurasi Firebase sebelum '
        'memakai backup Firestore.',
      );
    }

    final authentication = await account.authentication;
    if (authentication.idToken == null && authentication.accessToken == null) {
      await _googleSignIn.signOut();
      throw const UserProfileException(
        'Token Google belum tersedia untuk login Firebase.',
      );
    }

    final credential = GoogleAuthProvider.credential(
      accessToken: authentication.accessToken,
      idToken: authentication.idToken,
    );
    final userCredential = await auth.signInWithCredential(credential);
    final firebaseUser = userCredential.user;
    if (firebaseUser == null) {
      await _googleSignIn.signOut();
      await auth.signOut();
      throw const UserProfileException(
        'Firebase Auth belum mengembalikan data pengguna.',
      );
    }

    final preferences = await SharedPreferences.getInstance();
    final savedProfile =
        _decodeProfile(
          preferences.getString(_profilePreferenceKeyFor(firebaseUser.uid)),
        ) ??
        _legacyProfileForCurrentAccount(preferences, firebaseUser.uid);
    final baseProfile = savedProfile ?? _anonymousFallbackProfile(currentProfile);
    final googleName = account.displayName?.trim() ?? '';
    final firebaseName = firebaseUser.displayName?.trim() ?? '';
    final profileName = baseProfile.name.trim().isEmpty
        ? (firebaseName.isEmpty ? googleName : firebaseName)
        : baseProfile.name;

    return baseProfile.copyWith(
      name: profileName,
      firebaseUid: firebaseUser.uid,
      googleId: account.id,
      googleEmail: firebaseUser.email ?? account.email,
      googlePhotoUrl: firebaseUser.photoURL ?? account.photoUrl ?? '',
    );
  }

  Future<UserProfile> signOutFromGoogle(UserProfile currentProfile) async {
    if (currentProfile.firebaseUid.trim().isNotEmpty ||
        currentProfile.googleEmail.trim().isNotEmpty) {
      await saveProfile(currentProfile);
    }

    await _googleSignIn.signOut();
    final auth = _auth;
    if (auth != null) {
      await auth.signOut();
    }
    return const UserProfile();
  }

  Future<bool> legacyProfileBelongsToCurrentAccount() async {
    final accountKey = currentFirebaseUid;
    if (accountKey == null) {
      return false;
    }

    final preferences = await SharedPreferences.getInstance();
    return _legacyProfileForCurrentAccount(preferences, accountKey) != null;
  }

  UserProfile? _decodeProfile(String? encodedProfile) {
    if (encodedProfile == null || encodedProfile.trim().isEmpty) {
      return null;
    }

    try {
      final decoded = jsonDecode(encodedProfile);
      if (decoded is Map<String, Object?>) {
        return UserProfile.fromJson(decoded);
      }

      if (decoded is Map) {
        return UserProfile.fromJson(Map<String, Object?>.from(decoded));
      }
    } catch (_) {
      return null;
    }

    return null;
  }

  UserProfile _anonymousFallbackProfile(UserProfile currentProfile) {
    if (currentProfile.isGoogleConnected ||
        currentProfile.firebaseUid.trim().isNotEmpty) {
      return const UserProfile();
    }

    return currentProfile;
  }

  UserProfile? _legacyProfileForCurrentAccount(
    SharedPreferences preferences,
    String accountKey,
  ) {
    final legacyProfile = _decodeProfile(
      preferences.getString(_profilePreferenceKey),
    );
    if (legacyProfile == null) {
      return null;
    }

    final legacyUid = legacyProfile.firebaseUid.trim();
    if (legacyUid == accountKey) {
      return legacyProfile;
    }

    final legacyEmail = legacyProfile.googleEmail.trim().toLowerCase();
    final currentEmail = _auth?.currentUser?.email?.trim().toLowerCase() ?? '';
    if (legacyUid.isEmpty &&
        legacyEmail.isNotEmpty &&
        legacyEmail == currentEmail) {
      return legacyProfile.copyWith(firebaseUid: accountKey);
    }

    return null;
  }

  String? _profileAccountKey(UserProfile profile) {
    final profileUid = profile.firebaseUid.trim();
    if (profileUid.isNotEmpty) {
      return profileUid;
    }

    return currentFirebaseUid;
  }

  String _profilePreferenceKeyFor(String? accountKey) {
    final normalizedAccountKey = accountKey?.trim() ?? '';
    if (normalizedAccountKey.isEmpty) {
      return _profilePreferenceKey;
    }

    final suffix = base64Url
        .encode(utf8.encode(normalizedAccountKey))
        .replaceAll('=', '');
    return '$_profilePreferenceKey.$suffix';
  }

  UserProfile _mergeCurrentFirebaseUser(UserProfile profile) {
    final user = _auth?.currentUser;
    if (user == null) {
      return profile;
    }

    final displayName = user.displayName?.trim() ?? '';
    final email = user.email?.trim() ?? '';
    final photoUrl = user.photoURL?.trim() ?? '';
    final profileName = profile.name.trim().isEmpty && displayName.isNotEmpty
        ? displayName
        : profile.name;

    return profile.copyWith(
      name: profileName,
      firebaseUid: user.uid,
      googleEmail: email.isNotEmpty ? email : profile.googleEmail,
      googlePhotoUrl: photoUrl.isNotEmpty ? photoUrl : profile.googlePhotoUrl,
    );
  }
}
