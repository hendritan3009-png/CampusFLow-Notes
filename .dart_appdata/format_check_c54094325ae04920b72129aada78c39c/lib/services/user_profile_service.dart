import 'dart:convert';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_profile_model.dart';

class UserProfileService {
  UserProfileService({GoogleSignIn? googleSignIn})
    : _googleSignIn = googleSignIn ?? GoogleSignIn(scopes: _profileScopes);

  static const _profilePreferenceKey = 'campusflow_user_profile';
  static const _backupScope = 'https://www.googleapis.com/auth/drive.appdata';
  static const _profileScopes = ['email', 'profile'];

  final GoogleSignIn _googleSignIn;

  Future<UserProfile> loadProfile() async {
    final preferences = await SharedPreferences.getInstance();
    final encodedProfile = preferences.getString(_profilePreferenceKey);
    if (encodedProfile == null || encodedProfile.trim().isEmpty) {
      return const UserProfile();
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
      return const UserProfile();
    }

    return const UserProfile();
  }

  Future<void> saveProfile(UserProfile profile) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _profilePreferenceKey,
      jsonEncode(profile.toJson()),
    );
  }

  Future<UserProfile?> signInWithGoogle(UserProfile currentProfile) async {
    final account = await _googleSignIn.signIn();
    if (account == null) {
      return null;
    }

    final googleName = account.displayName?.trim() ?? '';
    return currentProfile.copyWith(
      name: currentProfile.name.trim().isEmpty
          ? googleName
          : currentProfile.name,
      googleId: account.id,
      googleEmail: account.email,
      googlePhotoUrl: account.photoUrl ?? '',
    );
  }

  Future<UserProfile> signOutFromGoogle(UserProfile currentProfile) async {
    await _googleSignIn.signOut();
    return currentProfile.disconnectGoogle();
  }

  Future<Map<String, String>?> backupAuthHeaders() async {
    var account =
        _googleSignIn.currentUser ?? await _googleSignIn.signInSilently();
    if (account == null) {
      return null;
    }

    try {
      final granted = await _googleSignIn.requestScopes([_backupScope]);
      if (!granted) {
        return null;
      }
      account = _googleSignIn.currentUser ?? account;
    } catch (_) {
      // Older sessions may already have the Drive scope from initial sign-in.
    }

    return account.authHeaders;
  }
}
