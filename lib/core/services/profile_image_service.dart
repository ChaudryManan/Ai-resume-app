import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

import '../network/api_config.dart';

/// Profile picture for the signed-in user (candidate or admin).
///
/// The image is sent to the backend, which stores it on ImageKit and saves
/// the URL in Firestore (users/{uid}.photoUrl). Reading that field is what
/// makes the picture survive closing and re-opening the app.
class ProfileImageService {
  ProfileImageService._();

  static final ProfileImageService instance = ProfileImageService._();

  static const int maxBytes = 2 * 1024 * 1024;

  /// True while an upload is running.
  final ValueNotifier<bool> uploading = ValueNotifier(false);

  /// The picture just chosen, shown instantly until the saved one loads.
  final ValueNotifier<Uint8List?> pendingBytes = ValueNotifier(null);
  String? _pendingUid;

  /// Pending picture only counts for the user who chose it.
  Uint8List? pendingFor(String? uid) =>
      (uid != null && uid == _pendingUid) ? pendingBytes.value : null;

  /// Saved picture URL of the current user; emits again whenever it changes.
  Stream<String?> photoUrlStream() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return Stream.value(null);

    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .snapshots()
        .map((doc) {
      final url = doc.data()?['photoUrl'];
      return (url is String && url.isNotEmpty) ? url : null;
    });
  }

  /// Opens the file picker, uploads the choice and reports problems with a
  /// snackbar. Safe to call from any widget.
  Future<void> pickAndUpload(BuildContext context) async {
    if (uploading.value) return;

    final messenger = ScaffoldMessenger.of(context);
    final uid = FirebaseAuth.instance.currentUser?.uid;

    if (uid == null) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Please log in first.')),
      );
      return;
    }

    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
      );

      if (file == null) return;

      final size = await file.length();
      if (size == null || size > maxBytes) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Profile picture must not exceed 2 MB.'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('The selected image is empty.'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      uploading.value = true;
      _pendingUid = uid;
      pendingBytes.value = bytes;

      await _upload(bytes, file.name);

      messenger.showSnackBar(
        const SnackBar(content: Text('Profile picture updated.')),
      );
    } catch (e) {
      debugPrint('PROFILE IMAGE ERROR: $e');
      pendingBytes.value = null;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Could not update profile picture: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      uploading.value = false;
    }
  }

  Future<void> _upload(Uint8List bytes, String fileName) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Please log in first.');

    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw StateError('Could not obtain a Firebase authentication token.');
    }

    final response = await http
        .post(
          ApiConfig.profileImageEndpoint,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': _contentType(fileName),
          },
          body: bytes,
        )
        .timeout(const Duration(seconds: 60));

    if (response.statusCode != 200) {
      var message = 'Upload failed (HTTP ${response.statusCode}).';
      try {
        final body = jsonDecode(response.body);
        if (body is Map<String, dynamic> && body['detail'] is String) {
          message = body['detail'] as String;
        }
      } on FormatException {
        // Keep the generic message.
      }
      throw StateError(message);
    }
  }

  String _contentType(String fileName) {
    final name = fileName.toLowerCase();
    if (name.endsWith('.png')) return 'image/png';
    if (name.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }
}
