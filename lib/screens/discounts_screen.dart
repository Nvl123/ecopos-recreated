import 'package:flutter/material.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import 'add_discount_screen.dart';

/// Diskon screen: empty state or list of discounts with add FAB.
class DiscountsScreen extends StatelessWidget {
  const DiscountsScreen({super.key});

  void _openAddDiscount(BuildContext context, [DiscountItem? discount]) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AddDiscountScreen(discount: discount),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, DiscountItem item) async {
    final ok = await showEcoConfirmDialog(
      context,
      title: 'Hapus Diskon',
      message: 'Hapus diskon "${item.name}"?',
      confirmLabel: 'Hapus',
      confirmColor: const Color(0xFFD9534F),
    );
    if (ok != true || !context.mounted) return;
    EcoScope.read(context).removeDiscount(item.id);
    showEcoSnack(context, 'Diskon "${item.name}" dihapus');
  }

  @override
  Widget build(BuildContext context) {
    final state = EcoScope.of(context);
    final items = state.discounts;

    return EcoScaffold(
      bodyColor: Colors.white,
      header: EcoAppBar(
        title: 'Diskon',
        leading: EcoIconButton(
          icon: Icons.arrow_back_rounded,
          tooltip: 'Kembali',
          onTap: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: Stack(
        children: [
          if (items.isEmpty)
            Center(
              child: Text(
                'Tidak ada diskon',
                style: ecoText(size: 16, color: EcoColors.text),
              ),
            )
          else
            ListView.separated(
              padding: const EdgeInsets.only(bottom: 88),
              itemCount: items.length,
              separatorBuilder: (_, _) => const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Divider(height: 1, color: Color(0xFFEAEAEA)),
              ),
              itemBuilder: (context, index) {
                final item = items[index];
                final valueLabel = item.isPercent
                    ? '${item.value}%'
                    : formatRupiah(item.value);
                return Material(
                  color: Colors.white,
                  child: InkWell(
                    onTap: () => _openAddDiscount(context, item),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: ecoText(
                                    size: 15.5,
                                    weight: FontWeight.w700,
                                    color: const Color(0xFF555555),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  item.promoCode.isEmpty
                                      ? valueLabel
                                      : '$valueLabel · ${item.promoCode}',
                                  style: ecoText(
                                    size: 13.5,
                                    color: EcoColors.cyan,
                                    weight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          EcoIconButton(
                            icon: Icons.delete_forever_rounded,
                            size: 22,
                            color: const Color(0xFF8A8A8A),
                            boxSize: 40,
                            tooltip: 'Hapus ${item.name}',
                            onTap: () => _confirmDelete(context, item),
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
            child: EcoFab(onTap: () => _openAddDiscount(context)),
          ),
        ],
      ),
    );
  }
}
