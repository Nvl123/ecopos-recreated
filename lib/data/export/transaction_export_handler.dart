import 'dart:io';
import 'dart:ui';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../domain/transaction_export.dart';
import '../cloud/cloud_auth_api.dart';
import '../cloud/cloud_export_api.dart';

/// Result of delivering an export file to the share sheet and optional R2
/// archive.
class TransactionExportOutcome {
  const TransactionExportOutcome({
    required this.file,
    this.archiveKey,
    this.archiveUrl,
    this.archiveError,
  });

  final TransactionExportFile file;
  final String? archiveKey;
  final String? archiveUrl;
  final String? archiveError;

  bool get archived => archiveKey != null && archiveError == null;
}

/// Persists the generated workbook to a temporary file, opens the native share
/// sheet, and optionally archives the workbook to R2.
abstract interface class TransactionExportHandler {
  Future<TransactionExportOutcome> deliver({
    required TransactionExportFile file,
    required bool archiveToCloud,
    String? token,
    Rect? sharePositionOrigin,
  });

  void dispose();
}

/// Production implementation backed by `path_provider`, `share_plus`, and the
/// Cloudflare R2 archive endpoint.
class DeviceTransactionExportHandler implements TransactionExportHandler {
  DeviceTransactionExportHandler({
    CloudExportApi? archiveApi,
    Future<Directory> Function()? directoryProvider,
    Future<ShareResult> Function(ShareParams params)? share,
  }) : _archiveApi = archiveApi ?? CloudExportApi(),
       _ownsArchiveApi = archiveApi == null,
       _directoryProvider = directoryProvider ?? getTemporaryDirectory,
       _share = share ?? ((params) => SharePlus.instance.share(params));

  final CloudExportApi _archiveApi;
  final bool _ownsArchiveApi;
  final Future<Directory> Function() _directoryProvider;
  final Future<ShareResult> Function(ShareParams params) _share;

  @override
  Future<TransactionExportOutcome> deliver({
    required TransactionExportFile file,
    required bool archiveToCloud,
    String? token,
    Rect? sharePositionOrigin,
  }) async {
    final directory = await _directoryProvider();
    final output = File(p.join(directory.path, file.fileName));
    await output.create(recursive: true);
    await output.writeAsBytes(file.bytes, flush: true);

    final xFile = XFile(
      output.path,
      mimeType: transactionExportMimeType,
      name: file.fileName,
    );
    await _share(
      ShareParams(
        files: [xFile],
        fileNameOverrides: [file.fileName],
        title: 'Ekspor Data ECO POS',
        subject: 'Ekspor Data ECO POS - ${file.fileName}',
        text: 'Ekspor transaksi ECO POS (${file.transactionCount} transaksi).',
        sharePositionOrigin: sharePositionOrigin,
      ),
    );

    CloudExportArchive? archive;
    String? archiveError;
    if (archiveToCloud) {
      if (token == null || token.isEmpty) {
        archiveError = 'Sesi akun toko tidak tersedia.';
      } else {
        try {
          archive = await _archiveApi.archiveXlsx(
            token: token,
            bytes: file.bytes,
          );
        } on CloudApiException catch (error) {
          archiveError = error.message;
        } catch (_) {
          archiveError = 'Gagal mengarsipkan berkas ke Cloud.';
        }
      }
    }

    return TransactionExportOutcome(
      file: file,
      archiveKey: archive?.key,
      archiveUrl: archive?.url,
      archiveError: archiveError,
    );
  }

  @override
  void dispose() {
    if (_ownsArchiveApi) {
      _archiveApi.close();
    }
  }
}
