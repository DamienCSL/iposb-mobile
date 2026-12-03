import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Result of handling one scanned code.
class ScanFeedback {
  const ScanFeedback(this.message, {this.ok = true});

  final String message;
  final bool ok;
}

/// Camera + manual-entry scanner. With [onCode] it stays open and logs each result
/// (bulk scanning); without it, it pops the first code.
class ScannerPage extends StatefulWidget {
  const ScannerPage({
    super.key,
    required this.title,
    this.hint = 'Point at a barcode',
    this.onCode,
    this.footer,
  });

  final String title;
  final String hint;
  final Future<ScanFeedback> Function(String code)? onCode;
  final Widget? footer;

  @override
  State<ScannerPage> createState() => _ScannerPageState();
}

/// Opens a single-shot scanner and returns the code (or null).
Future<String?> scanOnce(BuildContext context, {String title = 'Scan'}) {
  return Navigator.of(
    context,
  ).push<String>(MaterialPageRoute(builder: (_) => ScannerPage(title: title)));
}

class _ScannerPageState extends State<ScannerPage> {
  final _manual = TextEditingController();
  final _log = <ScanFeedback>[];
  MobileScannerController? _camera;
  bool _busy = false;
  bool _torch = false;
  String? _lastCode;
  DateTime? _lastAt;

  @override
  void initState() {
    super.initState();
    try {
      _camera = MobileScannerController(
        detectionSpeed: DetectionSpeed.normal,
        facing: CameraFacing.back,
      );
    } catch (_) {
      _camera = null;
    }
  }

  @override
  void dispose() {
    _manual.dispose();
    _camera?.dispose();
    super.dispose();
  }

  Future<void> _handle(String raw) async {
    final code = raw.trim().toUpperCase();
    if (code.isEmpty || _busy) return;
    final now = DateTime.now();
    if (_lastCode == code &&
        _lastAt != null &&
        now.difference(_lastAt!) < const Duration(seconds: 2)) {
      return;
    }
    _lastCode = code;
    _lastAt = now;
    HapticFeedback.mediumImpact();

    final onCode = widget.onCode;
    if (onCode == null) {
      Navigator.of(context).pop(code);
      return;
    }
    setState(() => _busy = true);
    ScanFeedback fb;
    try {
      fb = await onCode(code);
    } catch (e) {
      fb = ScanFeedback('$code: $e', ok: false);
    }
    if (!mounted) return;
    if (!fb.ok) HapticFeedback.heavyImpact();
    setState(() {
      _busy = false;
      _log.insert(0, fb);
      _manual.clear();
    });
  }

  void _onDetect(BarcodeCapture capture) {
    final raw = capture.barcodes
        .map((b) => b.rawValue)
        .whereType<String>()
        .firstWhere((s) => s.trim().isNotEmpty, orElse: () => '');
    if (raw.isNotEmpty) _handle(raw);
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    final scheme = Theme.of(context).colorScheme;
    final okCount = _log.where((l) => l.ok).length;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          if (camera != null)
            IconButton(
              onPressed: () async {
                await camera.toggleTorch();
                setState(() => _torch = !_torch);
              },
              icon: Icon(_torch ? Icons.flash_on : Icons.flash_off),
            ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) => Column(
          children: [
            if (camera != null)
              SizedBox(
                height: (constraints.maxHeight * 0.4).clamp(0.0, 260.0),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MobileScanner(controller: camera, onDetect: _onDetect),
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: Container(
                        width: double.infinity,
                        color: Colors.black54,
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          _busy ? 'Submitting…' : widget.hint,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _manual,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'Type or use a hardware scanner',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onSubmitted: _handle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _busy ? null : () => _handle(_manual.text),
                    child: const Text('Enter'),
                  ),
                ],
              ),
            ),
            if (widget.onCode != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '$okCount OK · ${_log.length - okCount} failed',
                        style: Theme.of(context).textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Done'),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: ListView.builder(
                itemCount: _log.length,
                itemBuilder: (_, i) {
                  final l = _log[i];
                  return ListTile(
                    dense: true,
                    leading: Icon(
                      l.ok ? Icons.check_circle : Icons.error,
                      color: l.ok ? scheme.primary : scheme.error,
                    ),
                    title: Text(l.message),
                  );
                },
              ),
            ),
            if (widget.footer != null) widget.footer!,
          ],
        ),
      ),
    );
  }
}
