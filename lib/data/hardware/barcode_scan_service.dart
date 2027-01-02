import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models.dart';
import '../../screens/barcode_scanner_screen.dart';

/// Feedback hook triggered when a barcode is successfully scanned.
abstract interface class ScanFeedbackPlayer {
  Future<void> playSuccessBeep();
}

/// Default audio/haptic feedback using built-in platform services.
class SystemScanFeedbackPlayer implements ScanFeedbackPlayer {
  const SystemScanFeedbackPlayer();

  @override
  Future<void> playSuccessBeep() async {
    try {
      await SystemSound.play(SystemSoundType.click);
    } on MissingPluginException {
      // Ignore on platforms/tests without audio channel.
    } on PlatformException {
      // Ignore audio errors.
    }
    try {
      await HapticFeedback.mediumImpact();
    } on MissingPluginException {
      // Ignore on platforms/tests without haptic channel.
    } on PlatformException {
      // Ignore haptic errors.
    }
  }
}

/// Result of matching a scanned barcode against products and variants.
class BarcodeLookupResult {
  const BarcodeLookupResult({required this.product, this.variant});

  final Product product;
  final ProductVariant? variant;
}

/// Lookup helpers for matching scanned codes to catalog records.
class BarcodeMatcher {
  const BarcodeMatcher._();

  static BarcodeLookupResult? findProduct(
    Iterable<Product> products,
    String rawCode,
  ) {
    final code = rawCode.trim().toLowerCase();
    if (code.isEmpty) return null;

    // 1. Exact product barcode match.
    for (final product in products) {
      if (product.barcode.trim().toLowerCase() == code) {
        return BarcodeLookupResult(product: product);
      }
    }

    // 2. Exact variant barcode match.
    for (final product in products) {
      for (final variant in product.variants) {
        if (variant.barcode.trim().toLowerCase() == code) {
          return BarcodeLookupResult(product: product, variant: variant);
        }
      }
    }

    // 3. Fallback to exact product/variant SKU match.
    for (final product in products) {
      if (product.sku.trim().toLowerCase() == code) {
        return BarcodeLookupResult(product: product);
      }
      for (final variant in product.variants) {
        if (variant.sku.trim().toLowerCase() == code) {
          return BarcodeLookupResult(product: product, variant: variant);
        }
      }
    }

    return null;
  }

  static Customer? findCustomer(Iterable<Customer> customers, String rawCode) {
    final code = rawCode.trim().toLowerCase();
    if (code.isEmpty) return null;
    for (final customer in customers) {
      if (customer.barcode.trim().toLowerCase() == code) {
        return customer;
      }
    }
    return null;
  }
}

/// Injectable abstraction for launching the barcode scanner UI.
abstract interface class BarcodeScanHandler {
  Future<String?> scanBarcode(
    BuildContext context, {
    required String title,
    String? subtitle,
    required bool playSound,
  });
}

/// Production handler opening [BarcodeScannerScreen] using `mobile_scanner`.
class CameraBarcodeScanHandler implements BarcodeScanHandler {
  const CameraBarcodeScanHandler({
    this.feedbackPlayer = const SystemScanFeedbackPlayer(),
  });

  final ScanFeedbackPlayer feedbackPlayer;

  @override
  Future<String?> scanBarcode(
    BuildContext context, {
    required String title,
    String? subtitle,
    required bool playSound,
  }) {
    return Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => BarcodeScannerScreen(
          title: title,
          subtitle: subtitle,
          playSound: playSound,
          feedbackPlayer: feedbackPlayer,
        ),
      ),
    );
  }
}
