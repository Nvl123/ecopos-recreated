import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../data/hardware/barcode_scan_service.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Camera barcode & QR scanner screen powered by `mobile_scanner`.
///
/// Pass [scannerViewBuilder] in widget tests to simulate barcode detection
/// without initializing native camera channels.
class BarcodeScannerScreen extends StatefulWidget {
  const BarcodeScannerScreen({
    super.key,
    this.title = 'Pindai Barcode',
    this.subtitle,
    this.playSound = true,
    this.feedbackPlayer = const SystemScanFeedbackPlayer(),
    this.scannerViewBuilder,
  });

  final String title;
  final String? subtitle;
  final bool playSound;
  final ScanFeedbackPlayer feedbackPlayer;
  final Widget Function(
    BuildContext context,
    ValueChanged<String> onCodeDetected,
  )?
  scannerViewBuilder;

  @override
  State<BarcodeScannerScreen> createState() => _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends State<BarcodeScannerScreen> {
  MobileScannerController? _controller;
  bool _torchOn = false;
  bool _handled = false;

  bool get _usesNativeCamera => widget.scannerViewBuilder == null;

  @override
  void initState() {
    super.initState();
    if (_usesNativeCamera) {
      _controller = MobileScannerController(
        detectionSpeed: DetectionSpeed.noDuplicates,
      );
    }
  }

  @override
  void dispose() {
    final controller = _controller;
    if (controller != null) {
      unawaited(controller.dispose());
    }
    super.dispose();
  }

  Future<void> _onCodeDetected(String rawCode) async {
    if (_handled) return;
    final code = rawCode.trim();
    if (code.isEmpty) return;
    _handled = true;

    if (widget.playSound) {
      await widget.feedbackPlayer.playSuccessBeep();
    }
    if (!mounted) return;
    Navigator.of(context).pop(code);
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw != null && raw.trim().isNotEmpty) {
        unawaited(_onCodeDetected(raw));
        return;
      }
    }
  }

  Future<void> _toggleTorch() async {
    final controller = _controller;
    if (controller == null) return;
    try {
      await controller.toggleTorch();
      if (mounted) {
        setState(() => _torchOn = !_torchOn);
      }
    } catch (_) {
      if (mounted) {
        showEcoSnack(context, 'Flash tidak tersedia pada perangkat ini');
      }
    }
  }

  Future<void> _switchCamera() async {
    final controller = _controller;
    if (controller == null) return;
    try {
      await controller.switchCamera();
    } catch (_) {
      if (mounted) {
        showEcoSnack(context, 'Kamera lain tidak tersedia');
      }
    }
  }

  Future<void> _promptManualInput() async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => const _ManualBarcodeDialog(),
    );
    if (result == null || !mounted) return;
    await _onCodeDetected(result);
  }

  String _errorMessage(MobileScannerException error) {
    if (error.errorCode == MobileScannerErrorCode.permissionDenied) {
      return 'Izin kamera ditolak. Aktifkan izin kamera pada Pengaturan HP atau gunakan Input Manual.';
    }
    return 'Kamera tidak tersedia. Gunakan tombol Input Manual di bawah.';
  }

  @override
  Widget build(BuildContext context) {
    return EcoScaffold(
      statusColor: Colors.black,
      bodyColor: Colors.black,
      bottomColor: Colors.black,
      header: EcoAppBar(
        title: widget.title,
        leading: EcoIconButton(
          icon: Icons.close_rounded,
          tooltip: 'Tutup',
          onTap: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Tooltip(
              message: widget.playSound
                  ? 'Suara pindai aktif'
                  : 'Suara pindai nonaktif',
              child: Icon(
                widget.playSound
                    ? Icons.volume_up_rounded
                    : Icons.volume_off_rounded,
                size: 22,
                color: EcoColors.greenDeep,
              ),
            ),
          ),
          if (_usesNativeCamera) ...[
            EcoIconButton(
              icon: _torchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
              tooltip: _torchOn ? 'Matikan lampu' : 'Nyalakan lampu',
              onTap: _toggleTorch,
            ),
            EcoIconButton(
              icon: Icons.cameraswitch_rounded,
              tooltip: 'Ganti kamera',
              onTap: _switchCamera,
            ),
          ],
        ],
      ),
      bottom: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        child: EcoPillButton(
          key: const ValueKey('scanner-manual-input'),
          label: 'INPUT MANUAL',
          backgroundColor: EcoColors.header,
          foregroundColor: EcoColors.greenDeep,
          onTap: _promptManualInput,
        ),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (widget.scannerViewBuilder != null)
            widget.scannerViewBuilder!(context, (code) {
              unawaited(_onCodeDetected(code));
            })
          else
            MobileScanner(
              controller: _controller!,
              onDetect: _onDetect,
              errorBuilder: (context, error) => Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.videocam_off_rounded,
                        size: 52,
                        color: Colors.white70,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _errorMessage(error),
                        textAlign: TextAlign.center,
                        style: ecoText(
                          size: 14,
                          color: Colors.white,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          IgnorePointer(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 248,
                  height: 168,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: EcoColors.header,
                      width: 3,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 28),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    widget.subtitle ??
                        'Arahkan kamera ke barcode atau QR code',
                    textAlign: TextAlign.center,
                    style: ecoText(size: 12.8, color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ManualBarcodeDialog extends StatefulWidget {
  const _ManualBarcodeDialog();

  @override
  State<_ManualBarcodeDialog> createState() => _ManualBarcodeDialogState();
}

class _ManualBarcodeDialogState extends State<_ManualBarcodeDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final code = _controller.text.trim();
    if (code.isEmpty) return;
    Navigator.of(context).pop(code);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: Text(
        'Input Barcode Manual',
        style: ecoText(
          size: 18,
          weight: FontWeight.w700,
          color: const Color(0xFF4F4F4F),
        ),
      ),
      content: EcoOutlinedField(
        child: TextField(
          key: const ValueKey('scanner-manual-field'),
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
          style: ecoText(size: 15, color: const Color(0xFF444444)),
          cursorColor: EcoColors.greenDeep,
          decoration: const InputDecoration(
            isCollapsed: true,
            border: InputBorder.none,
            hintText: 'Masukkan kode barcode / SKU',
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        TextButton(
          key: const ValueKey('scanner-manual-submit'),
          onPressed: _submit,
          child: Text(
            'Gunakan',
            style: ecoText(
              size: 14.5,
              weight: FontWeight.w700,
              color: EcoColors.greenDeep,
            ),
          ),
        ),
      ],
    );
  }
}
