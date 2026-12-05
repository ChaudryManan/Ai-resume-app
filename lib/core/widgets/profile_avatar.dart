import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/profile_image_service.dart';

/// Round profile picture. Tap it to choose and upload a new image.
/// Shows the saved picture from Firestore, so it is still there after the
/// app is closed and opened again.
class ProfileAvatar extends StatelessWidget {
  final double radius;
  final Color backgroundColor;
  final Color accentColor;

  /// Letter shown when there is no picture (falls back to a person icon).
  final String? initial;

  /// Set to false when something else (like a menu) starts the upload.
  final bool tappable;

  const ProfileAvatar({
    super.key,
    this.radius = 18,
    required this.backgroundColor,
    required this.accentColor,
    this.initial,
    this.tappable = true,
  });

  @override
  Widget build(BuildContext context) {
    final service = ProfileImageService.instance;
    final uid = FirebaseAuth.instance.currentUser?.uid;

    return StreamBuilder<String?>(
      stream: service.photoUrlStream(),
      builder: (context, urlSnapshot) {
        return ValueListenableBuilder<Uint8List?>(
          valueListenable: service.pendingBytes,
          builder: (context, _, _) {
            return ValueListenableBuilder<bool>(
              valueListenable: service.uploading,
              builder: (context, uploading, _) {
                final pending = service.pendingFor(uid);
                final url = urlSnapshot.data;

                final ImageProvider? image = pending != null
                    ? MemoryImage(pending)
                    : (url != null ? NetworkImage(url) : null);

                final avatar = CircleAvatar(
                  radius: radius,
                  backgroundColor: backgroundColor,
                  backgroundImage: image,
                  onBackgroundImageError: image == null ? null : (_, _) {},
                  child: uploading
                      ? SizedBox(
                          width: radius,
                          height: radius,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: accentColor,
                          ),
                        )
                      : (image != null ? null : _placeholder()),
                );

                if (!tappable) return avatar;

                return Tooltip(
                  message: 'Change profile picture',
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: uploading
                        ? null
                        : () => service.pickAndUpload(context),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        avatar,
                        Positioned(
                          right: -2,
                          bottom: -2,
                          child: Container(
                            padding: EdgeInsets.all(radius * 0.16),
                            decoration: BoxDecoration(
                              color: accentColor,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 1.5),
                            ),
                            child: Icon(
                              Icons.camera_alt,
                              size: radius * 0.5,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _placeholder() {
    final letter = (initial ?? '').trim();

    if (letter.isEmpty) {
      return Icon(Icons.person, color: accentColor, size: radius * 1.1);
    }

    return Text(
      letter[0].toUpperCase(),
      style: TextStyle(
        color: accentColor,
        fontWeight: FontWeight.w800,
        fontSize: radius * 0.85,
      ),
    );
  }
}
