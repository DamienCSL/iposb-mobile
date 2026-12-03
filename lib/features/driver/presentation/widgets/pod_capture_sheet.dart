import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

class PodCaptureResult {
  const PodCaptureResult({
    required this.photoBase64,
    required this.recipientName,
    this.note,
    this.codAmount,
  });

  final String photoBase64;
  final String recipientName;
  final String? note;
  final double? codAmount;
}

/// J&T-style delivery closure: photo + recipient name before POD.
Future<PodCaptureResult?> showPodCaptureSheet(
  BuildContext context, {
  required String cnNo,
  String? defaultRecipientName,
  bool requireCodAmount = false,
  double? expectedCodAmt,
}) {
  return showModalBottomSheet<PodCaptureResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => PodCaptureSheet(
      cnNo: cnNo,
      defaultRecipientName: defaultRecipientName,
      requireCodAmount: requireCodAmount,
      expectedCodAmt: expectedCodAmt,
    ),
  );
}

class PodCaptureSheet extends StatefulWidget {
  const PodCaptureSheet({
    super.key,
    required this.cnNo,
    this.defaultRecipientName,
    this.requireCodAmount = false,
    this.expectedCodAmt,
  });

  final String cnNo;
  final String? defaultRecipientName;
  final bool requireCodAmount;
  final double? expectedCodAmt;

  @override
  State<PodCaptureSheet> createState() => _PodCaptureSheetState();
}

class _PodCaptureSheetState extends State<PodCaptureSheet> {
  final _recipientController = TextEditingController();
  final _noteController = TextEditingController();
  final _codController = TextEditingController();
  final _picker = ImagePicker();
  XFile? _photo;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.defaultRecipientName != null &&
        widget.defaultRecipientName!.trim().isNotEmpty) {
      _recipientController.text = widget.defaultRecipientName!.trim();
    }
    if (widget.requireCodAmount &&
        widget.expectedCodAmt != null &&
        widget.expectedCodAmt! > 0) {
      _codController.text = widget.expectedCodAmt!.toStringAsFixed(2);
    }
  }

  @override
  void dispose() {
    _recipientController.dispose();
    _noteController.dispose();
    _codController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    setState(() {
      _error = null;
    });
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
      );
      if (!mounted || file == null) return;
      setState(() => _photo = file);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not open camera/gallery: $e');
    }
  }

  Future<void> _submit() async {
    final recipient = _recipientController.text.trim();
    if (_photo == null) {
      setState(() => _error = 'Take a delivery photo before confirming POD.');
      return;
    }
    if (recipient.isEmpty) {
      setState(() => _error = 'Enter the name of the person who received the parcel.');
      return;
    }
    double? codAmount;
    if (widget.requireCodAmount) {
      codAmount = double.tryParse(_codController.text.trim().replaceAll(',', ''));
      if (codAmount == null || codAmount <= 0) {
        setState(() => _error = 'Enter the COD amount collected (must be greater than zero).');
        return;
      }
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final bytes = await _photo!.readAsBytes();
      final result = PodCaptureResult(
        photoBase64: base64Encode(bytes),
        recipientName: recipient,
        note: _noteController.text.trim().isEmpty
            ? null
            : _noteController.text.trim(),
        codAmount: codAmount,
      );
      if (!mounted) return;
      Navigator.pop(context, result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final expected = widget.expectedCodAmt;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Proof of delivery',
              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              widget.requireCodAmount
                  ? 'CN ${widget.cnNo} · Photo, recipient, and COD amount are required.'
                  : 'CN ${widget.cnNo} · Photo and recipient name are required before marking delivered.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            if (_photo != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: kIsWeb
                    ? Image.network(_photo!.path, height: 180, fit: BoxFit.cover)
                    : Image.file(File(_photo!.path), height: 180, fit: BoxFit.cover),
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _submitting ? null : () => _pickPhoto(ImageSource.camera),
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: const Text('Take photo'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _submitting ? null : () => _pickPhoto(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Gallery'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _recipientController,
              decoration: const InputDecoration(
                labelText: 'Received by',
                hintText: 'Customer / receiver name',
              ),
              textCapitalization: TextCapitalization.words,
            ),
            if (widget.requireCodAmount) ...[
              const SizedBox(height: 8),
              TextField(
                controller: _codController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                decoration: InputDecoration(
                  labelText: 'COD amount collected (RM)',
                  hintText: expected != null && expected > 0
                      ? 'Expected ${expected.toStringAsFixed(2)}'
                      : 'Enter cash collected',
                  helperText: expected != null && expected > 0
                      ? 'Expected: RM ${expected.toStringAsFixed(2)}'
                      : null,
                  prefixText: 'RM ',
                ),
              ),
            ],
            const SizedBox(height: 8),
            TextField(
              controller: _noteController,
              minLines: 2,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Delivery note (optional)',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _submitting ? null : _submit,
              child: _submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      widget.requireCodAmount
                          ? 'Confirm delivered + COD'
                          : 'Confirm delivered (POD)',
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
