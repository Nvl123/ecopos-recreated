import 'package:flutter/material.dart';

import '../data/hardware/barcode_scan_service.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Tambah Pelanggan / Ubah Pelanggan form screen.
class AddCustomerScreen extends StatefulWidget {
  const AddCustomerScreen({super.key, this.customer, this.scanHandler});

  final Customer? customer;

  /// Optional override for barcode scanning (used by tests).
  final BarcodeScanHandler? scanHandler;

  @override
  State<AddCustomerScreen> createState() => _AddCustomerScreenState();
}

class _AddCustomerScreenState extends State<AddCustomerScreen> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _barcodeCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _addressCtrl;

  bool get _isEdit => widget.customer != null;

  @override
  void initState() {
    super.initState();
    final c = widget.customer;
    _nameCtrl = TextEditingController(text: c?.name ?? '');
    _phoneCtrl = TextEditingController(text: c?.phone ?? '');
    _barcodeCtrl = TextEditingController(text: c?.barcode ?? '');
    _emailCtrl = TextEditingController(text: c?.email ?? '');
    _addressCtrl = TextEditingController(text: c?.address ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _barcodeCtrl.dispose();
    _emailCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirmDelete() async {
    final c = widget.customer;
    if (c == null) return;
    final ok = await showEcoConfirmDialog(
      context,
      title: 'Hapus Pelanggan',
      message: 'Hapus "${c.name}" dari daftar pelanggan?',
      confirmLabel: 'Hapus',
      confirmColor: const Color(0xFFD9534F),
    );
    if (ok != true || !mounted) return;
    EcoScope.read(context).removeCustomer(c.id);
    Navigator.of(context).pop();
    showEcoSnack(context, 'Pelanggan "${c.name}" dihapus');
  }

  Future<void> _scanBarcode() async {
    final state = EcoScope.read(context);
    final handler = widget.scanHandler ?? const CameraBarcodeScanHandler();
    final code = await handler.scanBarcode(
      context,
      title: 'Pindai Barcode Pelanggan',
      playSound: state.scanSound,
    );
    if (code == null || code.trim().isEmpty || !mounted) return;
    final trimmed = code.trim();
    setState(() => _barcodeCtrl.text = trimmed);
    showEcoSnack(context, 'Barcode "$trimmed" dipindai');
  }

  void _save() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      showEcoSnack(context, 'Nama pelanggan wajib diisi');
      return;
    }
    final state = EcoScope.read(context);
    final saved = Customer(
      id: widget.customer?.id ?? 'cust-${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      phone: _phoneCtrl.text.trim(),
      barcode: _barcodeCtrl.text.trim(),
      email: _emailCtrl.text.trim(),
      address: _addressCtrl.text.trim(),
    );
    if (_isEdit) {
      state.updateCustomer(saved);
      Navigator.of(context).pop();
      showEcoSnack(context, 'Pelanggan "$name" diperbarui');
    } else {
      state.addCustomer(saved);
      Navigator.of(context).pop();
      showEcoSnack(context, 'Pelanggan "$name" ditambahkan');
    }
  }

  @override
  Widget build(BuildContext context) {
    return EcoScaffold(
      bodyColor: Colors.white,
      bottomColor: Colors.white,
      header: EcoAppBar(
        title: _isEdit ? 'Ubah Pelanggan' : 'Tambah Pelanggan',
        leading: EcoIconButton(
          icon: Icons.close_rounded,
          tooltip: 'Tutup',
          onTap: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          if (_isEdit)
            EcoIconButton(
              icon: Icons.delete_forever_rounded,
              tooltip: 'Hapus pelanggan',
              onTap: _confirmDelete,
            ),
        ],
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
            const _CustomerLabel('Nama'),
            const SizedBox(height: 8),
            EcoOutlinedField(
              child: TextField(
                controller: _nameCtrl,
                style: ecoText(size: 15.5, color: const Color(0xFF555555)),
                cursorColor: EcoColors.greenDeep,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                ),
              ),
            ),
            const SizedBox(height: 16),
            const _CustomerLabel('Nomor Telepon (Opsional)'),
            const SizedBox(height: 8),
            EcoOutlinedField(
              child: TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                style: ecoText(size: 15.5, color: const Color(0xFF555555)),
                cursorColor: EcoColors.greenDeep,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                ),
              ),
            ),
            const SizedBox(height: 16),
            const _CustomerLabel('Barcode (Opsional)'),
            const SizedBox(height: 8),
            EcoOutlinedField(
              padding: const EdgeInsets.only(left: 16, right: 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _barcodeCtrl,
                      style: ecoText(size: 15.5, color: const Color(0xFF555555)),
                      cursorColor: EcoColors.greenDeep,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        isCollapsed: true,
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    key: const ValueKey('scan-customer-barcode'),
                    borderRadius: BorderRadius.circular(14),
                    onTap: _scanBarcode,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.qr_code_scanner_rounded,
                            size: 20,
                            color: Color(0xFF7FD075),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Pindai',
                            style: ecoText(
                              size: 14.5,
                              weight: FontWeight.w700,
                              color: const Color(0xFF7FD075),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 14, top: 8),
              child: Text(
                'Fitur pindai kode pelanggan tersedia saat checkout.',
                style: ecoText(size: 13, color: const Color(0xFF666666)),
              ),
            ),
            const SizedBox(height: 16),
            const _CustomerLabel('Email (Opsional)'),
            const SizedBox(height: 8),
            EcoOutlinedField(
              child: TextField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                style: ecoText(size: 15.5, color: const Color(0xFF555555)),
                cursorColor: EcoColors.greenDeep,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                ),
              ),
            ),
            const SizedBox(height: 16),
            const _CustomerLabel('Alamat (Opsional)'),
            const SizedBox(height: 8),
            Container(
              height: 112,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFC6C6C6), width: 1.1),
              ),
              child: TextField(
                controller: _addressCtrl,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                style: ecoText(size: 15, color: const Color(0xFF555555)),
                cursorColor: EcoColors.greenDeep,
                decoration: const InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CustomerLabel extends StatelessWidget {
  const _CustomerLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: ecoText(
        size: 15,
        weight: FontWeight.w700,
        color: const Color(0xFF555555),
      ),
    );
  }
}
