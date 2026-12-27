import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/common.dart';
import 'backup_screen.dart';
import 'import_screen.dart';
import 'printer_screen.dart';
import 'settings_screen.dart';
import 'units_screen.dart';

class _MoreEntry {
  const _MoreEntry(this.label, this.icon, {this.builder, this.placeholder});

  final String label;
  final IconData icon;
  final WidgetBuilder? builder;
  final String? placeholder;
}

/// Menu tab: grid of all secondary features.
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  static final List<_MoreEntry> _entries = [
    _MoreEntry(
      'Pengaturan',
      Icons.settings_rounded,
      builder: (_) => const SettingsScreen(),
    ),
    const _MoreEntry(
      'Pelanggan',
      Icons.people_rounded,
      placeholder: 'Kelola data pelanggan belum tersedia pada demo UI ini.',
    ),
    const _MoreEntry(
      'Diskon',
      Icons.local_offer_rounded,
      placeholder: 'Pengaturan diskon belum tersedia pada demo UI ini.',
    ),
    _MoreEntry(
      'Satuan',
      Icons.square_foot_rounded,
      builder: (_) => const UnitsScreen(),
    ),
    const _MoreEntry(
      'Jenis Pembayaran',
      Icons.credit_card_rounded,
      placeholder: 'Jenis pembayaran masih berupa pilihan bawaan Cash, QRIS, Transfer Bank, dan Kartu Debit.',
    ),
    _MoreEntry(
      'Cadangkan',
      Icons.cloud_upload_rounded,
      builder: (_) => const BackupScreen(),
    ),
    _MoreEntry(
      'Impor Produk',
      Icons.swap_vert_rounded,
      builder: (_) => const ImportScreen(),
    ),
    _MoreEntry(
      'Printer',
      Icons.print_rounded,
      builder: (_) => const PrinterScreen(),
    ),
    const _MoreEntry(
      'Kebijakan Privasi',
      Icons.shield_rounded,
      placeholder: 'Semua data pada demo ini hanya tersimpan di memori dan tidak dikirim ke server mana pun.',
    ),
    const _MoreEntry(
      'Hubungi Kami',
      Icons.email_rounded,
      placeholder: 'Butuh bantuan? Hubungi tim ECO POS melalui support@ecopos.id (contoh).',
    ),
  ];

  void _handleTap(BuildContext context, _MoreEntry entry) {
    if (entry.builder != null) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: entry.builder!),
      );
      return;
    }
    showEcoInfoDialog(
      context,
      title: entry.label,
      message: entry.placeholder ?? 'Menu ini belum tersedia pada demo UI.',
    );
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: EcoColors.bg,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 22),
        child: Column(
          children: [
            const SizedBox(height: 56),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              itemCount: _entries.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisExtent: 165,
                crossAxisSpacing: 0,
                mainAxisSpacing: 0,
              ),
              itemBuilder: (context, index) {
                final entry = _entries[index];
                return _MoreTile(
                  entry: entry,
                  onTap: () => _handleTap(context, entry),
                );
              },
            ),
            const SizedBox(height: 4),
            Center(
              child: Text(
                'v2.5.20',
                style: ecoText(size: 12, color: EcoColors.text),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MoreTile extends StatelessWidget {
  const _MoreTile({required this.entry, required this.onTap});

  final _MoreEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: entry.label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 0),
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFDADADA), width: 1),
                ),
                alignment: Alignment.center,
                child: Icon(entry.icon, size: 28, color: const Color(0xFF777777)),
              ),
              const SizedBox(height: 7),
              Text(
                entry.label,
                textAlign: TextAlign.center,
                style: ecoText(
                  size: 15,
                  weight: FontWeight.w500,
                  color: const Color(0xFF777777),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
