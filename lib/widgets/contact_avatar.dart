import 'dart:io';

import 'package:flutter/material.dart';

import '../services/contact_photo_store.dart';
import '../utils/avatar.dart';
import 'avatar_view.dart';
import 'ui/components.dart';

/// Photo du contact si elle existe sur l'appareil, son avatar 3D, ou son
/// initiale.
class ContactAvatar extends StatelessWidget {
  final String name;
  final String? imagePath;
  final double size;
  final bool animated;

  const ContactAvatar(
      {super.key, required this.name, this.imagePath, this.size = 44, this.animated = false});

  @override
  Widget build(BuildContext context) {
    final fallback = InitialsAvatar(name: name, size: size);
    final path = imagePath;
    if (path == null || path.isEmpty) return fallback;
    if (Avatar.isContactImage(path)) {
      final avatar = Avatar.fromContactImage(path);
      return avatar == null
          ? fallback
          : AvatarView(avatar: avatar, size: size, animated: animated);
    }
    return ClipOval(
      child: Image.file(
        File(ContactPhotoStore.locate(path)),
        width: size,
        height: size,
        fit: BoxFit.cover,
        cacheWidth: (size * 3).round(),
        gaplessPlayback: true,
        // Fichier supprimé par le système : on retombe sur l'initiale.
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}
