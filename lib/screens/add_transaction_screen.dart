import 'package:flutter/material.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import 'checkout_screen.dart';

/// Tambah Transaksi: pick products, see the running cart and continue to
/// the checkout (Rincian) screen.
class AddTransactionScreen extends StatefulWidget {
  const AddTransactionScreen({super.key});

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String _selectedCategory = 'Semua';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openCartSheet() {
    final state = EcoScope.read(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final items = state.cart;
            return EcoSheetShell(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.64,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Keranjang',
                          style: ecoText(
                            size: 18,
                            weight: FontWeight.w700,
                            color: const Color(0xFF5C5C5C),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${state.cartCount} item',
                          style: ecoText(size: 12.5, color: EcoColors.textSoft),
                        ),
                        const Spacer(),
                        if (items.isNotEmpty)
                          TextButton(
                            onPressed: () {
                              state.clearCart();
                              setSheetState(() {});
                            },
                            style: TextButton.styleFrom(
                              foregroundColor: EcoColors.greenDeep,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              minimumSize: const Size(0, 34),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text(
                              'Hapus semua',
                              style: ecoText(
                                size: 13.5,
                                weight: FontWeight.w700,
                                color: EcoColors.greenDeep,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    if (items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 26),
                        child: Text(
                          'Keranjang masih kosong',
                          style: ecoText(size: 14.5, color: EcoColors.text),
                        ),
                      )
                    else
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          padding: const EdgeInsets.only(top: 6),
                          itemCount: items.length,
                          separatorBuilder: (_, _) =>
                              const Divider(height: 18, color: Color(0xFFEEEEEE)),
                          itemBuilder: (context, index) {
                            final item = items[index];
                            return _CartItemRow(
                              item: item,
                              onMinus: () {
                                state.decrementFromCart(item.product.id);
                                setSheetState(() {});
                              },
                              onPlus: () {
                                state.addToCart(item.product);
                                setSheetState(() {});
                              },
                            );
                          },
                        ),
                      ),
                    if (items.isNotEmpty) ...[
                      const Divider(height: 20, color: Color(0xFFE8E8E8)),
                      Row(
                        children: [
                          Text(
                            'Total',
                            style: ecoText(
                              size: 14.5,
                              weight: FontWeight.w700,
                              color: const Color(0xFF5C5C5C),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            formatRupiah(state.cartTotal),
                            style: ecoText(
                              size: 17,
                              weight: FontWeight.w700,
                              color: EcoColors.cyan,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _saveDraft() {
    final state = EcoScope.read(context);
    if (!state.hasCartItems) {
      showEcoSnack(
        context,
        'Keranjang masih kosong. Tambahkan produk terlebih dahulu.',
      );
      return;
    }
    final draft = state.saveCartAsDraft();
    if (draft == null) return;
    Navigator.of(context).maybePop();
    showEcoSnack(context, 'Draft "${draft.label}" disimpan');
  }

  void _goToCheckout() {
    final state = EcoScope.read(context);
    if (!state.hasCartItems) {
      showEcoSnack(context, 'Keranjang masih kosong. Tambahkan produk terlebih dahulu.');
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const CheckoutScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = EcoScope.of(context);
    final query = _query.trim().toLowerCase();
    final products = state.sortedProducts.where((product) {
      final categoryOk =
          _selectedCategory == 'Semua' || product.category == _selectedCategory;
      if (!categoryOk) return false;
      if (query.isEmpty) return true;
      return product.name.toLowerCase().contains(query) ||
          product.sku.toLowerCase().contains(query) ||
          product.category.toLowerCase().contains(query);
    }).toList();

    return EcoScaffold(
      header: ColoredBox(
        color: EcoColors.header,
        child: Column(
          children: [
            EcoAppBar(
              title: 'Tambah Transaksi',
              leading: EcoIconButton(
                icon: Icons.close_rounded,
                tooltip: 'Tutup',
                onTap: () => Navigator.of(context).maybePop(),
              ),
              actions: [
                EcoIconButton(
                  icon: Icons.qr_code_scanner_rounded,
                  tooltip: 'Pindai barcode',
                  onTap: () => showEcoSnack(
                    context,
                    'Pemindaian barcode belum tersedia pada demo UI ini',
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 10, 14),
              child: Row(
                children: [
                  Expanded(
                    child: EcoSearchField(
                      controller: _searchController,
                      hint: 'Nama / SKU / Barcode',
                      onChanged: (value) => setState(() => _query = value),
                    ),
                  ),
                  const SizedBox(width: 6),
                  EcoIconButton(
                    icon: Icons.edit_rounded,
                    tooltip: 'Ubah produk',
                    onTap: () => showEcoSnack(
                      context,
                      'Ubah produk cepat belum tersedia pada demo UI ini',
                    ),
                  ),
                  EcoIconButton(
                    icon: Icons.grid_view_rounded,
                    tooltip: 'Tampilan grid',
                    onTap: () => showEcoSnack(
                      context,
                      'Tampilan grid produk belum tersedia pada demo UI ini',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomColor: Colors.white,
      bottom: _CartBottomSheet(
        total: state.cartTotal,
        onOpenCart: _openCartSheet,
        onSave: _saveDraft,
        onCheckout: _goToCheckout,
      ),
      body: Column(
        children: [
          Container(
            height: 49,
            color: EcoColors.blueLight,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              itemCount: state.categories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final category = state.categories[index];
                return Center(
                  child: EcoFilterChip(
                    label: category,
                    selected: _selectedCategory == category,
                    onTap: () => setState(() => _selectedCategory = category),
                  ),
                );
              },
            ),
          ),
          Expanded(
            child: products.isEmpty
                ? const EcoEmptyPlaceholder(
                    icon: Icons.search_off_rounded,
                    title: 'Produk tidak ditemukan',
                    message: 'Coba kategori atau kata kunci lain.',
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(top: 2, bottom: 8),
                    itemCount: products.length,
                    itemBuilder: (context, index) {
                      final product = products[index];
                      return _AddProductRow(
                        product: product,
                        qty: state.cartQtyFor(product.id),
                        onTap: () => state.addToCart(product),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _AddProductRow extends StatelessWidget {
  const _AddProductRow({
    required this.product,
    required this.qty,
    required this.onTap,
  });

  final Product product;
  final int qty;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 64,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: EcoColors.cover,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '1',
                        style: ecoText(
                          size: 16,
                          color: const Color(0xFF757575),
                        ),
                      ),
                    ),
                    if (qty > 0)
                      Positioned(
                        top: -5,
                        right: -5,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 19),
                          height: 19,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF4C9847),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            qty > 99 ? '99+' : '$qty',
                            style: ecoText(
                              size: 10,
                              weight: FontWeight.w700,
                              color: Colors.white,
                              height: 1.05,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              product.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ecoText(
                                size: 14.5,
                                weight: FontWeight.w700,
                                color: const Color(0xFF6B6B6B),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            formatRupiah(product.price),
                            style: ecoText(
                              size: 14.5,
                              weight: FontWeight.w700,
                              color: const Color(0xFF6B6B6B),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          EcoCategoryChip(category: product.category),
                          const SizedBox(width: 8),
                          Text(
                            product.sku,
                            style: ecoText(
                              size: 12,
                              color: const Color(0xFF757575),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            product.stockLabel,
                            style: ecoText(
                              size: 9.8,
                              color: const Color(0xFF757575),
                            ),
                          ),
                        ],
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

class _CartItemRow extends StatelessWidget {
  const _CartItemRow({
    required this.item,
    required this.onMinus,
    required this.onPlus,
  });

  final CartItem item;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.product.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ecoText(
                  size: 14,
                  weight: FontWeight.w700,
                  color: const Color(0xFF5C5C5C),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${formatRupiah(item.product.price)} / ${item.product.unit}',
                style: ecoText(size: 12, color: EcoColors.text),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Container(
          height: 34,
          decoration: BoxDecoration(
            color: EcoColors.bg,
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: const Color(0xFFE3E3E3)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _QtyButton(icon: Icons.remove_rounded, onTap: onMinus),
              SizedBox(
                width: 26,
                child: Text(
                  '${item.qty}',
                  textAlign: TextAlign.center,
                  style: ecoText(
                    size: 14,
                    weight: FontWeight.w700,
                    color: const Color(0xFF5C5C5C),
                  ),
                ),
              ),
              _QtyButton(icon: Icons.add_rounded, onTap: onPlus),
            ],
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 72,
          child: Text(
            formatRupiah(item.subtotal),
            textAlign: TextAlign.right,
            style: ecoText(
              size: 13,
              weight: FontWeight.w700,
              color: const Color(0xFF5C5C5C),
            ),
          ),
        ),
      ],
    );
  }
}

class _QtyButton extends StatelessWidget {
  const _QtyButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 32,
          height: 32,
          child: Icon(icon, size: 19, color: EcoColors.greenDeep),
        ),
      ),
    );
  }
}

class _CartBottomSheet extends StatelessWidget {
  const _CartBottomSheet({
    required this.total,
    required this.onOpenCart,
    required this.onSave,
    required this.onCheckout,
  });

  final int total;
  final VoidCallback onOpenCart;
  final VoidCallback onSave;
  final VoidCallback onCheckout;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
        boxShadow: [
          BoxShadow(
            color: Color(0x24000000),
            blurRadius: 14,
            offset: Offset(0, -5),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 9),
          Container(
            width: 24,
            height: 3,
            decoration: BoxDecoration(
              color: const Color(0xFFC9C9C9),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 4),
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onOpenCart,
              child: SizedBox(
                height: 36,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.shopping_basket_rounded,
                        size: 24,
                        color: Color(0xFF707070),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'KERANJANG',
                        style: ecoText(
                          size: 20,
                          weight: FontWeight.w700,
                          color: const Color(0xFF757575),
                        ),
                      ),
                      const Spacer(),
                      const Icon(
                        Icons.keyboard_arrow_up_rounded,
                        size: 24,
                        color: Color(0xFF9A9A9A),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
            child: Row(
              children: [
                Material(
                  color: EcoColors.greenPale,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onSave,
                    child: const SizedBox(
                      width: 50,
                      height: 50,
                      child: Icon(
                        Icons.save_rounded,
                        size: 26,
                        color: EcoColors.greenDeep,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Material(
                    color: EcoColors.header,
                    borderRadius: BorderRadius.circular(23),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onCheckout,
                      child: SizedBox(
                        height: 46,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Text(
                              formatRupiah(total),
                              style: ecoText(
                                size: 18,
                                weight: FontWeight.w700,
                                color: const Color(0xFF2F622B),
                              ),
                            ),
                            const Positioned(
                              right: 22,
                              child: Icon(
                                Icons.arrow_forward_rounded,
                                size: 24,
                                color: Color(0xFF2F622B),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
