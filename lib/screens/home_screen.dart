import 'package:flutter/material.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/artwork.dart';
import '../widgets/common.dart';
import '../widgets/sync_status_badge.dart';
import 'account_screen.dart';
import 'add_transaction_screen.dart';
import 'manual_transaction_screen.dart';

/// Home tab: shortcut buttons, new order card and active cart section.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onOpenTab});

  final ValueChanged<int> onOpenTab;

  void _openOrder(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const AddTransactionScreen()),
    );
  }

  Future<void> _openManualEntry(
    BuildContext context, {
    required bool isExpense,
  }) async {
    final record = await Navigator.of(context).push<TransactionRecord>(
      MaterialPageRoute<TransactionRecord>(
        builder: (_) => ManualTransactionScreen(isExpense: isExpense),
      ),
    );
    if (record == null || !context.mounted) return;
    final label = isExpense ? 'Pengeluaran' : 'Pendapatan';
    showEcoSnack(context, '$label ${formatRupiah(record.total)} disimpan');
  }

  Future<void> _handleSyncBadgeTap(BuildContext context, EcoState state) async {
    if (!state.auth.isSignedIn) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const AccountScreen()),
      );
      return;
    }
    final result = await state.sync.syncNow(manual: true);
    if (!context.mounted) return;
    if (!result.success && result.errorMessage != null) {
      showEcoSnack(context, result.errorMessage!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = EcoScope.of(context);

    return ColoredBox(
      color: EcoColors.bg,
      child: RefreshIndicator(
        color: EcoColors.greenDeep,
        onRefresh: () async {
          if (!state.auth.isSignedIn) return;
          final result = await state.sync.syncNow(manual: true);
          if (!context.mounted) return;
          if (!result.success && result.errorMessage != null) {
            showEcoSnack(context, result.errorMessage!);
          }
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14.5, 16, 14.5, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(left: 1.5),
                          child: EcoLogo(width: 112),
                        ),
                        const Spacer(),
                        SyncStatusBadge(
                          key: const ValueKey('home-sync-badge'),
                          sync: state.sync,
                          onTap: () => _handleSyncBadgeTap(context, state),
                        ),
                      ],
                    ),
                    const SizedBox(height: 19),
                  Row(
                    children: [
                      Expanded(
                        child: _HomeShortcutButton(
                          label: 'Pengeluaran',
                          icon: Icons.receipt_long_rounded,
                          backgroundColor: EcoColors.red,
                          foregroundColor: EcoColors.redText,
                          onTap: () =>
                              _openManualEntry(context, isExpense: true),
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: _HomeShortcutButton(
                          label: 'Pendapatan',
                          icon: Icons.monetization_on_rounded,
                          backgroundColor: EcoColors.header,
                          foregroundColor: const Color(0xFF1E5C16),
                          onTap: () =>
                              _openManualEntry(context, isExpense: false),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _NewOrderCard(onTap: () => _openOrder(context)),
                ],
              ),
            ),
            const SizedBox(height: 15),
            _ActiveCartSection(
              cartCount: state.cartCount,
              cartTotal: state.cartTotal,
              items: state.cart,
              drafts: state.draftCarts,
              onResume: () => _openOrder(context),
              onResumeDraft: (draft) {
                state.loadDraftToCart(draft.id);
                _openOrder(context);
              },
              onDeleteDraft: (draft) {
                state.deleteDraftCart(draft.id);
                showEcoSnack(context, 'Draft "${draft.label}" dihapus');
              },
            ),
            const SizedBox(height: 28),
          ],
        ),
      ),
      ),
    );
  }
}

class _HomeShortcutButton extends StatelessWidget {
  const _HomeShortcutButton({
    required this.label,
    required this.icon,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color backgroundColor;
  final Color foregroundColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 42,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 21, color: foregroundColor),
              const SizedBox(width: 10),
              Text(
                label,
                style: ecoText(
                  size: 15.5,
                  weight: FontWeight.w700,
                  color: foregroundColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NewOrderCard extends StatelessWidget {
  const _NewOrderCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: EcoColors.blue,
      borderRadius: BorderRadius.circular(6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 70,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                const Icon(
                  Icons.add_shopping_cart_rounded,
                  size: 26,
                  color: EcoColors.blueDark,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pesanan Baru',
                        style: ecoText(
                          size: 17,
                          weight: FontWeight.w700,
                          color: EcoColors.blueDark,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Buat transaksi baru dengan produk',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ecoText(
                          size: 12.5,
                          color: EcoColors.blueDark.withValues(alpha: 0.92),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ActiveCartSection extends StatelessWidget {
  const _ActiveCartSection({
    required this.cartCount,
    required this.cartTotal,
    required this.items,
    required this.drafts,
    required this.onResume,
    required this.onResumeDraft,
    required this.onDeleteDraft,
  });

  final double cartCount;
  final int cartTotal;
  final List<CartItem> items;
  final List<ActiveCartRecord> drafts;
  final VoidCallback onResume;
  final ValueChanged<ActiveCartRecord> onResumeDraft;
  final ValueChanged<ActiveCartRecord> onDeleteDraft;

  @override
  Widget build(BuildContext context) {
    final hasItems = items.isNotEmpty;
    final hasAny = hasItems || drafts.isNotEmpty;
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 179),
      color: EcoColors.blueLight,
      padding: const EdgeInsets.fromLTRB(15, 14, 15, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'KERANJANG AKTIF',
            style: ecoText(
              size: 20,
              weight: FontWeight.w700,
              color: EcoColors.blueGray,
            ),
          ),
          if (!hasAny) ...[
            const SizedBox(height: 14),
            const Center(
              child: Icon(
                Icons.shopping_bag_rounded,
                size: 38,
                color: Color(0xFF6F6F6F),
              ),
            ),
            const SizedBox(height: 15),
            Center(
              child: Text(
                'Tidak ada keranjang yang aktif',
                style: ecoText(size: 15, color: EcoColors.blueGray),
              ),
            ),
            const SizedBox(height: 22),
          ] else ...[
            if (hasItems) ...[
              const SizedBox(height: 10),
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onResume,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: EcoColors.greenPale,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.shopping_bag_rounded,
                            size: 24,
                            color: EcoColors.greenDeep,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${formatQty(cartCount)} item di keranjang',
                                style: ecoText(
                                  size: 14.5,
                                  weight: FontWeight.w700,
                                  color: const Color(0xFF666666),
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Total ${formatRupiah(cartTotal)}',
                                style: ecoText(
                                  size: 13,
                                  weight: FontWeight.w700,
                                  color: EcoColors.cyan,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _itemsSummary(items),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ecoText(
                                  size: 12,
                                  color: EcoColors.textSoft,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(
                          Icons.arrow_forward_rounded,
                          size: 24,
                          color: EcoColors.blueGray,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            for (final draft in drafts) ...[
              const SizedBox(height: 10),
              _DraftCartCard(
                draft: draft,
                summary: _itemsSummary(draft.items),
                onResume: () => onResumeDraft(draft),
                onDelete: () => onDeleteDraft(draft),
              ),
            ],
            const SizedBox(height: 6),
          ],
        ],
      ),
    );
  }

  String _itemsSummary(List<CartItem> list) {
    final names = list
        .take(2)
        .map((item) => '${formatQty(item.qty)} ${item.displayName}')
        .join(', ');
    final remaining = list.length - 2;
    return remaining > 0 ? '$names +$remaining lainnya' : names;
  }
}

class _DraftCartCard extends StatelessWidget {
  const _DraftCartCard({
    required this.draft,
    required this.summary,
    required this.onResume,
    required this.onDelete,
  });

  final ActiveCartRecord draft;
  final String summary;
  final VoidCallback onResume;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final label = draft.label.trim().isEmpty ? 'Draft' : draft.label.trim();
    final detailText = draft.note.trim().isEmpty
        ? summary
        : '$summary · ${draft.note.trim()}';
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onResume,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 6, 12),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF4D6),
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.save_rounded,
                  size: 22,
                  color: Color(0xFFB7791F),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ecoText(
                              size: 14.5,
                              weight: FontWeight.w700,
                              color: const Color(0xFF666666),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '· ${formatQty(draft.itemCount)} item',
                          style: ecoText(size: 12, color: EcoColors.textSoft),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Total ${formatRupiah(draft.total)}',
                      style: ecoText(
                        size: 13,
                        weight: FontWeight.w700,
                        color: EcoColors.cyan,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      detailText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ecoText(size: 12, color: EcoColors.textSoft),
                    ),
                  ],
                ),
              ),
              EcoIconButton(
                icon: Icons.delete_outline_rounded,
                tooltip: 'Hapus draft',
                color: EcoColors.textSoft,
                size: 22,
                boxSize: 38,
                onTap: onDelete,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
