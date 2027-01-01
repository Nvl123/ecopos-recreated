import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

/// Form pencatatan pengeluaran atau pendapatan manual dari Beranda.
class ManualTransactionScreen extends StatefulWidget {
  const ManualTransactionScreen({super.key, required this.isExpense});

  final bool isExpense;

  @override
  State<ManualTransactionScreen> createState() =>
      _ManualTransactionScreenState();
}

class _ManualTransactionScreenState extends State<ManualTransactionScreen> {
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  DateTime _date = DateTime.now();

  int get _amount => parseFormattedInt(_amountController.text);
  bool get _canSave => _amount > 0;

  @override
  void initState() {
    super.initState();
    _amountController.addListener(_onAmountChanged);
  }

  void _onAmountChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _amountController.removeListener(_onAmountChanged);
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 2, 12, 31),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: EcoColors.greenDeep,
            onPrimary: Colors.white,
            surface: Colors.white,
          ),
        ),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _date = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _date.hour,
        _date.minute,
        _date.second,
      );
    });
  }

  void _save() {
    if (!_canSave) return;
    final state = EcoScope.read(context);
    final record = state.addManualTransaction(
      type: widget.isExpense ? 'EXPENSE' : 'INCOME',
      amount: _amount,
      note: _noteController.text,
      createdAt: _date,
    );
    Navigator.of(context).pop(record);
  }

  @override
  Widget build(BuildContext context) {
    final isExpense = widget.isExpense;
    final title = isExpense ? 'Pengeluaran' : 'Pendapatan';
    final accent = isExpense ? EcoColors.redText : EcoColors.greenDeep;
    final pale = isExpense ? const Color(0xFFFDE3E3) : EcoColors.greenPale;

    return EcoScaffold(
      bodyColor: Colors.white,
      bottomColor: Colors.white,
      header: EcoAppBar(
        title: title,
        subtitle: isExpense
            ? 'Catat pengeluaran manual'
            : 'Catat pendapatan manual',
        leading: EcoIconButton(
          icon: Icons.arrow_back_rounded,
          tooltip: 'Kembali',
          onTap: () => Navigator.of(context).maybePop(),
        ),
      ),
      bottom: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        child: EcoPillButton(
          key: const ValueKey('manual-save'),
          label: isExpense ? 'SIMPAN PENGELUARAN' : 'SIMPAN PENDAPATAN',
          backgroundColor: isExpense ? EcoColors.red : EcoColors.header,
          foregroundColor: accent,
          onTap: _canSave ? _save : null,
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: pale,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      isExpense
                          ? Icons.receipt_long_rounded
                          : Icons.monetization_on_rounded,
                      size: 30,
                      color: accent,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      isExpense
                          ? 'Pengeluaran manual akan tercatat di Hari Ini dan mengurangi laba pada Laporan.'
                          : 'Pendapatan manual akan tercatat di Hari Ini dan menambah pendapatan pada Laporan.',
                      style: ecoText(size: 13.5, color: accent, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Nominal',
              style: ecoText(
                size: 14.5,
                weight: FontWeight.w700,
                color: const Color(0xFF555555),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('manual-amount'),
              controller: _amountController,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: ecoText(
                size: 24,
                weight: FontWeight.w700,
                color: const Color(0xFF444444),
              ),
              cursorColor: EcoColors.greenDeep,
              decoration: InputDecoration(
                hintText: '0',
                hintStyle: ecoText(
                  size: 24,
                  weight: FontWeight.w700,
                  color: EcoColors.textFaint,
                ),
                prefixText: 'Rp ',
                prefixStyle: ecoText(
                  size: 20,
                  weight: FontWeight.w700,
                  color: const Color(0xFF666666),
                ),
                filled: true,
                fillColor: const Color(0xFFFAFAFA),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: EcoColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(
                    color: EcoColors.greenDeep,
                    width: 1.4,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Catatan (Opsional)',
              style: ecoText(
                size: 14.5,
                weight: FontWeight.w700,
                color: const Color(0xFF555555),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('manual-note'),
              controller: _noteController,
              maxLines: 3,
              minLines: 2,
              textCapitalization: TextCapitalization.sentences,
              style: ecoText(size: 14.5, color: EcoColors.textDark),
              cursorColor: EcoColors.greenDeep,
              decoration: InputDecoration(
                hintText: isExpense
                    ? 'Contoh: Beli plastik dan kantong'
                    : 'Contoh: Penjualan jasa antar',
                hintStyle: ecoText(size: 14, color: const Color(0xFFADADAD)),
                filled: true,
                fillColor: const Color(0xFFFAFAFA),
                contentPadding: const EdgeInsets.all(14),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: EcoColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(
                    color: EcoColors.greenDeep,
                    width: 1.4,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Tanggal',
              style: ecoText(
                size: 14.5,
                weight: FontWeight.w700,
                color: const Color(0xFF555555),
              ),
            ),
            const SizedBox(height: 8),
            Material(
              color: const Color(0xFFFAFAFA),
              borderRadius: BorderRadius.circular(10),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const ValueKey('manual-date'),
                onTap: _pickDate,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: EcoColors.border),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.calendar_today_rounded,
                        size: 20,
                        color: Color(0xFF757575),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          formatTanggal(_date),
                          style: ecoText(
                            size: 14.5,
                            weight: FontWeight.w700,
                            color: const Color(0xFF555555),
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 24,
                        color: Color(0xFF757575),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
