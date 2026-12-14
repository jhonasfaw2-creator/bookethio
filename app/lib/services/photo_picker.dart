import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../design_system/bota_icons.dart';

/// A photo the person chose, ready to upload.
typedef PickedPhoto = ({List<int> bytes, String filename});

/// Asks camera or gallery, then returns the chosen photo, or null.
/// The phone shrinks it first (2000 px, quality 85) so uploads stay small on
/// mobile data; the server still re-checks and re-encodes everything.
Future<PickedPhoto?> pickPhoto(BuildContext context) async {
  final ImageSource? source = await showModalBottomSheet<ImageSource>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ListTile(
            leading: const Icon(BotaIcons.camera),
            title: const Text('Take a photo'),
            onTap: () => Navigator.of(context).pop(ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(BotaIcons.imageFill),
            title: const Text('Choose from your photos'),
            onTap: () => Navigator.of(context).pop(ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
  if (source == null) return null;
  final XFile? file = await ImagePicker().pickImage(
    source: source,
    maxWidth: 2000,
    maxHeight: 2000,
    imageQuality: 85,
  );
  if (file == null) return null;
  return (bytes: await file.readAsBytes(), filename: file.name);
}
