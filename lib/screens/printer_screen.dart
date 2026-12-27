import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/common.dart';

class _PrinterEntry {
  const _PrinterEntry(this.name, this.address);

  final String name;
  final String address;

  String get subtitle => '58mm \u00B7 $address';
}

/// Printer screen: paired bluetooth printers list.
class PrinterScreen extends StatelessWidget {
  const PrinterScreen({super.key});

  static const List<_PrinterEntry> _printers = [
    _PrinterEntry('RPP02N', 'DC:0D:51:C0:46:DA'),
    _PrinterEntry('RPP02N', 'DC:0D:51:C0:46:DA'),
    _PrinterEntry('ici', '70:5E:55:C3:F3:B0'),
    _PrinterEntry('RPP02N', '86:67:7A:F7:0F:27'),
    _PrinterEntry('RPP02N', '86:67:7A:F7:0F:27'),
    _PrinterEntry('RPP02N', '66:32:C1:4F:CE:0A'),
  ];

  void _showAddPrinter(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => EcoSheetShell(
        padding: const EdgeInsets.fromLTRB(18, 2, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Tambah Printer',
              style: ecoText(
                size: 17,
                weight: FontWeight.w700,
                color: const Color(0xFF4D4D4D),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.print_rounded,
                  size: 26,
                  color: EcoColors.blueGray,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Pastikan printer Bluetooth 58mm sudah dalam mode pairing, lalu ketuk Cari Printer.',
                    style: ecoText(
                      size: 13.5,
                      color: EcoColors.text,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            EcoPillButton(
              label: 'CARI PRINTER',
              onTap: () {
                Navigator.of(ctx).pop();
                showEcoSnack(
                  context,
                  'Pencarian printer Bluetooth hanya tersedia di perangkat Android',
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return EcoScaffold(
      header: EcoAppBar(
        title: 'Printer',
        leading: EcoIconButton(
          icon: Icons.arrow_back_rounded,
          tooltip: 'Kembali',
          onTap: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: Stack(
        children: [
          ListView.builder(
            padding: const EdgeInsets.only(top: 10, bottom: 90),
            itemCount: _printers.length,
            itemBuilder: (context, index) {
              final printer = _printers[index];
              return InkWell(
                onTap: () => showEcoSnack(
                  context,
                  '${printer.name} \u00B7 ${printer.address} dipilih',
                ),
                child: SizedBox(
                  height: 64,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 17, right: 17, top: 9),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          printer.name,
                          style: ecoText(
                            size: 14.2,
                            weight: FontWeight.w700,
                            color: const Color(0xFF757575),
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          printer.subtitle,
                          style: ecoText(
                            size: 12.5,
                            color: const Color(0xFF757575),
                            height: 1.15,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          Positioned(
            right: 16,
            bottom: 16,
            child: EcoFab(onTap: () => _showAddPrinter(context)),
          ),
        ],
      ),
    );
  }
}
