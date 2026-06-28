import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PremiumException implements Exception {
  const PremiumException(this.message);

  final String message;

  @override
  String toString() => message;
}

class PremiumService {
  PremiumService({FirebaseAuth? firebaseAuth, FirebaseFirestore? firestore})
    : _firebaseAuth = firebaseAuth,
      _firestore = firestore;

  static const isPremiumKey = 'isPremium';
  static const _premiumOwnerUidKey = 'premiumOwnerUid';
  static const _premiumType = 'lifetime';

  final FirebaseAuth? _firebaseAuth;
  final FirebaseFirestore? _firestore;

  FirebaseAuth? get _auth {
    final auth = _firebaseAuth;
    if (auth != null) {
      return auth;
    }

    if (Firebase.apps.isEmpty) {
      return null;
    }

    return FirebaseAuth.instance;
  }

  FirebaseFirestore? get _db {
    final firestore = _firestore;
    if (firestore != null) {
      return firestore;
    }

    if (Firebase.apps.isEmpty) {
      return null;
    }

    return FirebaseFirestore.instance;
  }

  Future<bool> checkPremiumStatus() {
    return syncPremiumStatus();
  }

  Future<bool> restorePremiumOnLogin() {
    return syncPremiumStatus();
  }

  Future<bool> syncPremiumStatus() async {
    final preferences = await SharedPreferences.getInstance();
    final localPremium = preferences.getBool(isPremiumKey) ?? false;
    final localOwnerUid = preferences.getString(_premiumOwnerUidKey);
    final uid = _currentUid;
    if (uid == null) {
      await preferences.setBool(isPremiumKey, false);
      await preferences.remove(_premiumOwnerUidKey);
      return false;
    }

    final firestore = _db;
    if (firestore == null) {
      return localPremium && localOwnerUid == uid;
    }

    try {
      final snapshot = await firestore.collection('users').doc(uid).get();
      final data = snapshot.data();
      final remotePremium = data?['isPremium'] == true;

      if (remotePremium) {
        await preferences.setBool(isPremiumKey, true);
        await preferences.setString(_premiumOwnerUidKey, uid);
        return true;
      }

      await preferences.setBool(isPremiumKey, false);
      await preferences.remove(_premiumOwnerUidKey);
      return false;
    } catch (error) {
      debugPrint('Premium sync error: $error');
      return localPremium && localOwnerUid == uid;
    }
  }

  Future<void> activateLifetimePremium() async {
    final uid = _currentUid;
    if (uid == null) {
      throw const PremiumException(
        'Login Google diperlukan sebelum membuka Premium.',
      );
    }

    final firestore = _db;
    if (firestore == null) {
      throw const PremiumException(
        'Firebase belum dikonfigurasi untuk membuka Premium.',
      );
    }

    try {
      await _writePremiumToFirestore(firestore, uid);
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool(isPremiumKey, true);
      await preferences.setString(_premiumOwnerUidKey, uid);
    } on FirebaseException catch (error) {
      throw PremiumException(
        error.message?.trim().isNotEmpty == true
            ? error.message!
            : 'Status Premium belum berhasil disimpan.',
      );
    } catch (error) {
      debugPrint('Premium activation error: $error');
      throw const PremiumException('Status Premium belum berhasil disimpan.');
    }
  }

  Future<void> _writePremiumToFirestore(
    FirebaseFirestore firestore,
    String uid,
  ) {
    return firestore.collection('users').doc(uid).set({
      'isPremium': true,
      'premiumType': _premiumType,
    }, SetOptions(merge: true));
  }

  String? get _currentUid {
    final uid = _auth?.currentUser?.uid.trim() ?? '';
    return uid.isEmpty ? null : uid;
  }
}
