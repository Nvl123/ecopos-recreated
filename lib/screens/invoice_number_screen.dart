import 'package:flutter/material.dart';

import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Nomor Invoice settings screen with green-bordered dropdown and previews.
class InvoiceNumberScreen extends StatefulWidget {
  const InvoiceNumberScreen({super.key});

  @override
  State<InvoiceNumberScreen> createState() => _InvoiceNumberScreenState();
}

class _InvoiceNumberScreenState extends State<InvoiceNumberScreen> {
  bool _initialized = false;
  late String _type;

  static const List<String> _types = [
    'Bawaan',
    'Tanggal + Urutan',
    'Angka Urut',
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _type = EcoScope.read(context).invoiceType;
    }
  }

  String get _expenseExample {
    switch (_type) {
      case 'Tanggal + Urutan':
        return 'EX/20201231/0001';
      case 'Angka Urut':
        return 'EX-000001';
      default:
        return 'EX/20201231/ABC-DEF';
    }
  }

  String get _transactionExample {
    switch (_type) {
      case 'Tanggal + Urutan':
        return 'IN/20201231/0001';
      case 'Angka Urut':
        return 'IN-000001';
      default:
        return 'IN/20201231/ABC-DEF';
    }
  }

  Future<void> _pickType() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => EcoSheetShell(
        padding: const EdgeInsets.fromLTRB(18, 2, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tipe Nomor Invoice',
              style: ecoText(
                size: 17,
                weight: FontWeight.w700,
                color: const Color(0xFF4D4D4D),
              ),
            ),
            const SizedBox(height: 6),
            for (final option in _types)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  option == _type
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: option == _type
                      ? EcoColors.greenDeep
                      : EcoColors.textSoft,
                ),
                title: Text(
                  option,
                  style: ecoText(
                    size: 15,
                    weight:
                        option == _type ? FontWeight.w700 : FontWeight.w400,
                    color: EcoColors.textDark,
                  ),
                ),
                onTap: () => Navigator.of(ctx).pop(option),
              ),
          ],
        ),
      ),
    );
    if (picked != null && mounted) {
      setState(() => _type = picked);
    }
  }

  void _save() {
    EcoScope.read(context).setSetting(() => EcoScope.read(context).invoiceType = _type);
    Navigator.of(context).pop();
    showEcoSnack(context, 'Pengaturan nomor invoice disimpan');
  }

  @override
  Widget build(BuildContext context) {
    return EcoScaffold(
      bodyColor: Colors.white,
      bottomColor: Colors.white,
      header: EcoAppBar(
        title: 'Nomor Invoice',
        leading: EcoIconButton(
          icon: Icons.arrow_back_rounded,
          tooltip: 'Kembali',
          onTap: () => Navigator.of(context).maybePop(),
        ),
      ),
      bottom: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        child: EcoPillButton(
          label: 'SIMPAN',
          onTap: _save,
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: EcoColors.greenPale,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.live_help_rounded,
                    size: 38,
                    color: Color(0xFF2E5E2A),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'Mengubah pengaturan ini tidak akan berdampak kepada invoice lama.',
                      style: ecoText(
                        size: 14,
                        color: const Color(0xFF2E5E2A),
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Tipe',
              style: ecoText(
                size: 15,
                weight: FontWeight.w700,
                color: const Color(0xFF555555),
              ),
            ),
            const SizedBox(height: 8),
            Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(25),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _pickType,
                child: Container(
                  height: 50,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(25),
                    border: Border.all(color: EcoColors.header, width: 1.8),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _type,
                          style: ecoText(
                            size: 16,
                            color: const Color(0xFF666666),
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 25,
                        color: Color(0xFF666666),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Contoh untuk Invoice Pengeluaran',
              style: ecoText(
                size: 15,
                weight: FontWeight.w700,
                color: const Color(0xFF555555),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _expenseExample,
              style: ecoText(
                size: 23,
                weight: FontWeight.w700,
                color: const Color(0xFF757575),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Contoh untuk Invoice Transaksi',
              style: ecoText(
                size: 15,
                weight: FontWeight.w700,
                color: const Color(0xFF555555),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _transactionExample,
              style: ecoText(
                size: 23,
                weight: FontWeight.w700,
                color: const Color(0xFF757575),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
