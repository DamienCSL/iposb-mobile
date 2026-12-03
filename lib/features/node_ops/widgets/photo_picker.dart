import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

/// Optional photo for a dialog: camera / gallery buttons, thumbnail, remove.
/// Read [PhotoPickerController.dataUrl] when submitting.
class PhotoPickerController {
  Uint8List? bytes;

  String? get dataUrl =>
      bytes == null ? null : 'data:image/jpeg;base64,${base64Encode(bytes!)}';
}

class PhotoPickerField extends StatefulWidget {
  const PhotoPickerField({
    super.key,
    required this.controller,
    this.label = 'Photo (optional)',
  });

  final PhotoPickerController controller;
  final String label;

  @override
  State<PhotoPickerField> createState() => _PhotoPickerFieldState();
}

class _PhotoPickerFieldState extends State<PhotoPickerField> {
  final _picker = ImagePicker();

  Future<void> _pick(ImageSource source) async {
    final x = await _picker.pickImage(
      source: source,
      imageQuality: 60,
      maxWidth: 1600,
      maxHeight: 1600,
    );
    if (x == null) return;
    final bytes = await x.readAsBytes();
    setState(() => widget.controller.bytes = bytes);
  }

  @override
  Widget build(BuildContext context) {
    final bytes = widget.controller.bytes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        if (bytes != null)
          Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(
                  bytes,
                  height: 140,
                  width: double.infinity,
                  fit: BoxFit.cover,
                ),
              ),
              Positioned(
                right: 4,
                top: 4,
                child: IconButton.filledTonal(
                  icon: const Icon(Icons.close),
                  onPressed: () =>
                      setState(() => widget.controller.bytes = null),
                ),
              ),
            ],
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _pick(ImageSource.camera),
                icon: const Icon(Icons.photo_camera),
                label: const Text('Camera'),
              ),
              OutlinedButton.icon(
                onPressed: () => _pick(ImageSource.gallery),
                icon: const Icon(Icons.photo_library),
                label: const Text('Gallery'),
              ),
            ],
          ),
      ],
    );
  }
}
