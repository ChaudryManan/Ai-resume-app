import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static Future<void>? _googleSignInInitialization;

  // SIGN UP
  Future<User?> signup(String name, String email, String password) async {
    UserCredential credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );

    User? user = credential.user;

    if (user != null) {
      try {
        // Save user's name in Firebase Authentication
        await user.updateDisplayName(name.trim());

        // Create user's profile in Firestore
        await _firestore.collection('users').doc(user.uid).set({
          'uid': user.uid,
          'name': name.trim(),
          'email': email.trim(),
          'role': 'user',
          'createdAt': FieldValue.serverTimestamp(),
        });
      } catch (e) {
        // Roll back account creation if profile creation fails
        try {
          await user.delete();
        } catch (_) {}

        rethrow;
      }
    }

    return user;
  }

  // LOGIN
  Future<User?> login(String email, String password) async {
    UserCredential credential = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );

    return credential.user;
  }

  Future<User?> signInWithGoogle() async {
    late final UserCredential credential;

    if (kIsWeb) {
      credential = await _auth.signInWithPopup(GoogleAuthProvider());
    } else {
      try {
        final initialization = _googleSignInInitialization ??= GoogleSignIn
            .instance
            .initialize();
        await initialization;

        final googleUser = await GoogleSignIn.instance.authenticate();
        final idToken = googleUser.authentication.idToken;
        if (idToken == null) {
          throw FirebaseAuthException(
            code: 'missing-google-id-token',
            message: 'Google did not provide an ID token.',
          );
        }

        credential = await _auth.signInWithCredential(
          GoogleAuthProvider.credential(idToken: idToken),
        );
      } on GoogleSignInException catch (error) {
        if (error.code == GoogleSignInExceptionCode.canceled) {
          return null;
        }
        rethrow;
      }
    }

    final user = credential.user;
    if (user != null) {
      await _ensureUserProfile(user);
    }

    return user;
  }

  Future<void> _ensureUserProfile(User user) async {
    final userDocument = _firestore.collection('users').doc(user.uid);

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(userDocument);
      if (!snapshot.exists) {
        transaction.set(userDocument, {
          'uid': user.uid,
          'name': user.displayName ?? '',
          'email': user.email ?? '',
          'role': 'user',
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  // LOGOUT
  Future<void> logout() async {
    await _auth.signOut();
  }

  // GET CURRENT USER
  User? get currentUser {
    return _auth.currentUser;
  }

  // LISTEN TO LOGIN/LOGOUT CHANGES
  Stream<User?> get authStateChanges {
    return _auth.authStateChanges();
  }

  // RESET PASSWORD
  Future<void> resetPassword(String email) async {
    await _auth.sendPasswordResetEmail(email: email.trim());
  }
}
