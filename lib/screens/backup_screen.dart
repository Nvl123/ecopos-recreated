import 'package:flutter/material.dart';

import '../state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/artwork.dart';
import '../widgets/common.dart';

/// Cadangkan screen: Google Drive backup status and actions.
class BackupScreen extends StatelessWidget {
  const BackupScreen({super.key});

  Future<void> _turnOff(BuildContext context, EcoState state) async {
    if (!state.autoBackup) {
      showEcoSnack(context, 'Pencadangan otomatis sudah nonaktif');
      return;
    }
    final ok = await showEcoConfirmDialog(
      context,
      title: 'Matikan Pencadangan',
      message:
          'Pencadangan otomatis ke Google Drive akan dihentikan. Data yang sudah tersimpan tetap aman.',
      confirmLabel: 'Matikan',
      confirmColor: const Color(0xFFD9534F),
    );
    if (ok != true || !context.mounted) return;
    state.setSetting(() => state.autoBackup = false);
    showEcoSnack(context, 'Pencadangan otomatis dimatikan');
  }

  Future<void> _backupNow(BuildContext context, EcoState state) async {
    final ok = await showEcoConfirmDialog(
      context,
      title: 'Cadangkan Sekarang',
      message:
          'Cadangkan seluruh data produk dan transaksi ke Google Drive ${state.backupEmail}?',
      confirmLabel: 'Cadangkan',
    );
    if (ok != true || !context.mounted) return;
    state.setSetting(() {
      state.lastBackup = DateTime.now();
      state.autoBackup = true;
    });
    showEcoSnack(context, 'Pencadangan ke Google Drive selesai (demo)');
  }

  Future<void> _restore(BuildContext context) async {
    final ok = await showEcoConfirmDialog(
      context,
      title: 'Pulihkan Data',
      message:
          'Data terbaru dari Google Drive akan menggantikan data di perangkat ini. Lanjutkan?',
      confirmLabel: 'Pulihkan',
    );
    if (ok != true || !context.mounted) return;
    showEcoSnack(context, 'Pemulihan data dari Google Drive selesai (demo)');
  }

  @override
  Widget build(BuildContext context) {
    final state = EcoScope.of(context);
    const bodyColor = Color(0xFF6F6F6F);

    return EcoScaffold(
      header: EcoAppBar(
        title: 'Cadangkan',
        leading: EcoIconButton(
          icon: Icons.arrow_back_rounded,
          tooltip: 'Kembali',
          onTap: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: EcoColors.blueLight,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const GoogleDriveLogo(size: 74),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'PENCADANGAN',
                          style: ecoText(
                            size: 20,
                            weight: FontWeight.w700,
                            color: const Color(0xFF5A6B86),
                            height: 1.15,
                          ),
                        ),
                        Text(
                          state.autoBackup ? 'SELESAI' : 'MATI',
                          style: ecoText(
                            size: 20.5,
                            weight: FontWeight.w700,
                            color: const Color(0xFF5A6B86),
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          formatTanggalWaktu(state.lastBackup),
                          style: ecoText(
                            size: 14.2,
                            weight: FontWeight.w700,
                            color: const Color(0xFF5A6B86),
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          state.backupEmail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ecoText(
                            size: 12.2,
                            color: const Color(0xFF5A6B86),
                            height: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 23),
            Row(
              children: [
                const Icon(
                  Icons.help_rounded,
                  size: 27,
                  color: Color(0xFF666666),
                ),
                const SizedBox(width: 10),
                Text(
                  'CARA KERJA',
                  style: ecoText(
                    size: 20.5,
                    weight: FontWeight.w700,
                    color: const Color(0xFF666666),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Data kamu akan terunggah secara otomatis ke Google Drive kamu setiap hari. Data yang tersimpan dapat dipulihkan jika perangkat kamu hilang atau setelah instalasi ulang.',
              style: ecoText(
                size: 13.6,
                color: bodyColor,
                height: 1.36,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Gambar pada produk tidak termasuk dalam pencadangan data. Untuk mencadangkan data kamu secara utuh, kamu dapat menyalinnya secara manual pada folder berikut: Pictures/ECO POS',
              style: ecoText(
                size: 13.6,
                color: bodyColor,
                height: 1.36,
              ),
            ),
            const SizedBox(height: 26),
            EcoActionRow(
              children: [
                EcoActionTile(
                  icon: Icons.cancel_rounded,
                  iconSize: 31,
                  label: 'Matikan',
                  onTap: () => _turnOff(context, state),
                ),
                EcoActionTile(
                  icon: Icons.cloud_upload_rounded,
                  label: 'Cadangkan Sekarang',
                  onTap: () => _backupNow(context, state),
                ),
                EcoActionTile(
                  icon: Icons.restore_rounded,
                  iconSize: 29,
                  label: 'Pulihkan',
                  onTap: () => _restore(context),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
