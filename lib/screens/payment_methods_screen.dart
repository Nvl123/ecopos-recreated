import 'package:flutter/material.dart';

import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Jenis Pembayaran screen synced with [EcoState.paymentMethods].
class PaymentMethodsScreen extends StatelessWidget {
  const PaymentMethodsScreen({super.key});

  Future<void> _addMethod(BuildContext context) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _AddPaymentMethodDialog(),
    );
    if (name == null || name.isEmpty || !context.mounted) return;
    final state = EcoScope.read(context);
    if (state.paymentMethods
        .any((m) => m.toLowerCase() == name.toLowerCase())) {
      showEcoSnack(context, 'Jenis pembayaran "$name" sudah ada');
      return;
    }
    state.addPaymentMethod(name);
    showEcoSnack(context, 'Jenis pembayaran "$name" ditambahkan');
  }

  Future<void> _confirmDelete(BuildContext context, String method) async {
    final ok = await showEcoConfirmDialog(
      context,
      title: 'Hapus Jenis Pembayaran',
      message: 'Hapus "$method"?',
      confirmLabel: 'Hapus',
      confirmColor: const Color(0xFFD9534F),
    );
    if (ok != true || !context.mounted) return;
    EcoScope.read(context).removePaymentMethod(method);
    showEcoSnack(context, 'Jenis pembayaran "$method" dihapus');
  }

  @override
  Widget build(BuildContext context) {
    final state = EcoScope.of(context);
    final methods = state.paymentMethods;

    return EcoScaffold(
      bodyColor: Colors.white,
      header: EcoAppBar(
        title: 'Jenis Pembayaran',
        leading: EcoIconButton(
          icon: Icons.arrow_back_rounded,
          tooltip: 'Kembali',
          onTap: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: Stack(
        children: [
          ListView.builder(
            padding: const EdgeInsets.only(top: 6, bottom: 90),
            itemCount: methods.length,
            itemBuilder: (context, index) {
              final method = methods[index];
              final isCash = method == 'Cash';
              return SizedBox(
                height: 54,
                child: Padding(
                  padding: const EdgeInsets.only(left: 16, right: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          method,
                          style: ecoText(
                            size: 16,
                            weight: FontWeight.w500,
                            color: const Color(0xFF666666),
                          ),
                        ),
                      ),
                      if (!isCash)
                        EcoIconButton(
                          icon: Icons.delete_forever_rounded,
                          size: 23,
                          color: const Color(0xFF757575),
                          boxSize: 40,
                          tooltip: 'Hapus $method',
                          onTap: () => _confirmDelete(context, method),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          Positioned(
            right: 16,
            bottom: 16,
            child: EcoFab(onTap: () => _addMethod(context)),
          ),
        ],
      ),
    );
  }
}

class _AddPaymentMethodDialog extends StatefulWidget {
  const _AddPaymentMethodDialog();

  @override
  State<_AddPaymentMethodDialog> createState() =>
      _AddPaymentMethodDialogState();
}

class _AddPaymentMethodDialogState extends State<_AddPaymentMethodDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 30, vertical: 24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Tambah Jenis Pembayaran',
              style: ecoText(
                size: 21,
                weight: FontWeight.w700,
                color: const Color(0xFF757575),
                height: 1.22,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Nama',
              style: ecoText(
                size: 14.5,
                weight: FontWeight.w700,
                color: const Color(0xFF666666),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: EcoColors.header, width: 1.8),
              ),
              child: TextField(
                controller: _controller,
                autofocus: true,
                style: ecoText(size: 15.5, color: const Color(0xFF555555)),
                cursorColor: EcoColors.greenDeep,
                decoration: const InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    'BATAL',
                    style: ecoText(
                      size: 14,
                      weight: FontWeight.w700,
                      color: const Color(0xFF7FD075),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                TextButton(
                  onPressed: () {
                    final trimmed = _controller.text.trim();
                    if (trimmed.isEmpty) return;
                    Navigator.of(context).pop(trimmed);
                  },
                  child: Text(
                    'TAMBAH',
                    style: ecoText(
                      size: 14,
                      weight: FontWeight.w700,
                      color: const Color(0xFF7FD075),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
