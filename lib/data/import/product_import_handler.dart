import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../domain/product_import.dart';

const String _xlsxMimeType =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// Selected file bytes returned by a platform picker.
class PickedProductImportFile {
  const PickedProductImportFile({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

/// Platform boundary for picking product import files and sharing the example
/// template. Injectable so widget tests never hit native channels.
abstract interface class ProductImportHandler {
  Future<PickedProductImportFile?> pickFile();

  Future<void> deliverTemplate(
    ProductImportTemplateFile template, {
    Rect? sharePositionOrigin,
  });

  void dispose();
}

class DeviceProductImportHandler implements ProductImportHandler {
  DeviceProductImportHandler({
    Future<PlatformFile?> Function()? pickFile,
    Future<Directory> Function()? directoryProvider,
    Future<void> Function(ShareParams params)? share,
  }) : _pickFile = pickFile ?? _defaultPickFile,
       _directoryProvider = directoryProvider ?? getTemporaryDirectory,
       _share = share ?? _defaultShare;

  final Future<PlatformFile?> Function() _pickFile;
  final Future<Directory> Function() _directoryProvider;
  final Future<void> Function(ShareParams params) _share;

  static Future<PlatformFile?> _defaultPickFile() {
    return FilePicker.pickFile(
      dialogTitle: 'Pilih berkas produk (.xlsx atau .csv)',
      type: FileType.custom,
      allowedExtensions: const ['xlsx', 'csv'],
    );
  }

  static Future<void> _defaultShare(ShareParams params) async {
    await SharePlus.instance.share(params);
  }

  @override
  Future<PickedProductImportFile?> pickFile() async {
    final file = await _pickFile();
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    return PickedProductImportFile(name: file.name, bytes: bytes);
  }

  @override
  Future<void> deliverTemplate(
    ProductImportTemplateFile template, {
    Rect? sharePositionOrigin,
  }) async {
    final directory = await _directoryProvider();
    final output = File(p.join(directory.path, template.fileName));
    await output.create(recursive: true);
    await output.writeAsBytes(template.bytes, flush: true);
    final xFile = XFile(
      output.path,
      mimeType: _xlsxMimeType,
      name: template.fileName,
    );
    await _share(
      ShareParams(
        files: [xFile],
        fileNameOverrides: [template.fileName],
        title: 'Template Impor Produk ECO POS',
        subject: 'Template Impor Produk ECO POS - ${template.fileName}',
        text: 'Template impor produk ECO POS (4 sheet XLSX).',
        sharePositionOrigin: sharePositionOrigin,
      ),
    );
  }

  @override
  void dispose() {}
}
