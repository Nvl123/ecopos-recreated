import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import 'categories_screen.dart';
import 'edit_product_screen.dart';

/// Produk tab: searchable catalogue with Mode Stok toggle, Kategori manager,
/// and edit/add product navigation.
class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  bool _stockMode = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openEditProduct([Product? product]) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EditProductScreen(product: product),
      ),
    );
  }

  void _openCategories() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const CategoriesScreen()),
    );
  }

  Future<void> _editStock(Product product) async {
    int draft = product.stock;
    final controller = TextEditingController(text: draft.toString());

    final newStock = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          void setVal(int v) {
            draft = v;
            controller.text = v.toString();
            controller.selection = TextSelection.collapsed(
              offset: controller.text.length,
            );
            setDialogState(() {});
          }

          return AlertDialog(
            title: const Text('Ubah Stok'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  style: ecoText(
                    size: 14.5,
                    weight: FontWeight.w700,
                    color: const Color(0xFF555555),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _StockStepButton(
                      icon: Icons.remove_rounded,
                      onTap: () => setVal(draft - 1),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: EcoOutlinedField(
                        height: 44,
                        child: TextField(
                          controller: controller,
                          textAlign: TextAlign.center,
                          keyboardType: const TextInputType.numberWithOptions(
                            signed: true,
                          ),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'-?[0-9]*'),
                            ),
                          ],
                          onChanged: (value) {
                            draft = int.tryParse(value.trim()) ?? draft;
                          },
                          style: ecoText(
                            size: 16,
                            weight: FontWeight.w700,
                            color: const Color(0xFF555555),
                          ),
                          cursorColor: EcoColors.greenDeep,
                          decoration: const InputDecoration(
                            isCollapsed: true,
                            border: InputBorder.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    _StockStepButton(
                      icon: Icons.add_rounded,
                      onTap: () => setVal(draft + 1),
                    ),
                  ],
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(
                  'Batal',
                  style: ecoText(
                    size: 14.5,
                    weight: FontWeight.w700,
                    color: EcoColors.text,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(
                  int.tryParse(controller.text.trim()) ?? draft,
                ),
                child: Text(
                  'Simpan',
                  style: ecoText(
                    size: 14.5,
                    weight: FontWeight.w700,
                    color: EcoColors.greenDeep,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
    controller.dispose();
    if (newStock != null && mounted) {
      EcoScope.read(context).updateProductStock(product.id, newStock);
      showEcoSnack(
        context,
        'Stok ${product.name} diubah menjadi $newStock ${product.unit}',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = EcoScope.of(context);
    final query = _query.trim().toLowerCase();
    final products = state.sortedProducts.where((product) {
      if (_stockMode && !product.trackStock) return false;
      if (query.isEmpty) return true;
      return product.name.toLowerCase().contains(query) ||
          product.sku.toLowerCase().contains(query) ||
          product.barcode.toLowerCase().contains(query);
    }).toList();

    return Column(
      children: [
        ColoredBox(
          color: EcoColors.header,
          child: Column(
            children: [
              EcoAppBar(
                title: _stockMode
                    ? 'Produk - Mode Stok'
                    : 'Produk (${state.productCount})',
                actions: [
                  _stockMode
                      ? Padding(
                          padding: const EdgeInsets.only(right: 2),
                          child: Semantics(
                            button: true,
                            label: 'Mode stok aktif',
                            child: Material(
                              color: const Color(0xFFEAF8E8),
                              shape: const CircleBorder(),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () =>
                                    setState(() => _stockMode = !_stockMode),
                                child: const SizedBox(
                                  width: 42,
                                  height: 42,
                                  child: Icon(
                                    Icons.unarchive_rounded,
                                    size: 25,
                                    color: EcoColors.greenDeep,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        )
                      : EcoIconButton(
                          icon: Icons.unarchive_rounded,
                          tooltip: 'Mode stok',
                          onTap: () =>
                              setState(() => _stockMode = !_stockMode),
                        ),
                  EcoIconButton(
                    icon: Icons.category_rounded,
                    tooltip: 'Kategori produk',
                    onTap: _openCategories,
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                child: EcoSearchField(
                  controller: _searchController,
                  hint: 'Nama / SKU / Barcode',
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ColoredBox(
            color: _stockMode ? Colors.white : EcoColors.bg,
            child: Stack(
              children: [
                if (products.isEmpty)
                  EcoEmptyPlaceholder(
                    icon: _stockMode
                        ? Icons.inventory_2_outlined
                        : Icons.search_off_rounded,
                    title: _stockMode
                        ? 'Tidak ada produk berstok'
                        : 'Produk tidak ditemukan',
                    message: _stockMode
                        ? 'Aktifkan perhitungan stok pada halaman Ubah Produk.'
                        : 'Coba kata kunci lain atau periksa SKU produk.',
                  )
                else
                  ListView.builder(
                    padding: EdgeInsets.only(bottom: _stockMode ? 24 : 88),
                    itemCount: products.length,
                    itemBuilder: (context, index) {
                      final product = products[index];
                      final isLast = index == products.length - 1;
                      final chipColor =
                          state.colorForCategory(product.category);
                      if (_stockMode) {
                        return _StockProductRow(
                          product: product,
                          chipColor: chipColor,
                          showDivider: !isLast,
                          onTap: () => _editStock(product),
                        );
                      }
                      return _ProductRow(
                        product: product,
                        chipColor: chipColor,
                        showDivider: !isLast,
                        onTap: () => _openEditProduct(product),
                      );
                    },
                  ),
                if (!_stockMode)
                  Positioned(
                    right: 16,
                    bottom: 16,
                    child: EcoFab(onTap: () => _openEditProduct()),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ProductRow extends StatelessWidget {
  const _ProductRow({
    required this.product,
    required this.chipColor,
    required this.showDivider,
    required this.onTap,
  });

  final Product product;
  final Color chipColor;
  final bool showDivider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: 63,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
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
                        product.initials,
                        style: ecoText(
                          size: 16,
                          color: const Color(0xFF757575),
                        ),
                      ),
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
                              EcoCategoryChip(
                                category: product.category,
                                color: chipColor,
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
        ),
        if (showDivider)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Container(height: 1, color: const Color(0xFFEAEAEA)),
          ),
      ],
    );
  }
}

class _StockProductRow extends StatelessWidget {
  const _StockProductRow({
    required this.product,
    required this.chipColor,
    required this.showDivider,
    required this.onTap,
  });

  final Product product;
  final Color chipColor;
  final bool showDivider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isLow = product.stock <= product.warningLimit;
    return Column(
      children: [
        Material(
          color: Colors.white,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: 68,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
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
                        product.initials,
                        style: ecoText(
                          size: 15,
                          weight: FontWeight.w500,
                          color: const Color(0xFF666666),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            product.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ecoText(
                              size: 15,
                              weight: FontWeight.w700,
                              color: const Color(0xFF666666),
                            ),
                          ),
                          const SizedBox(height: 5),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                EcoCategoryChip(
                                  category: product.category,
                                  color: chipColor,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${product.stock} ${product.unit}',
                          style: ecoText(
                            size: 15.5,
                            weight: FontWeight.w500,
                            color: const Color(0xFF666666),
                          ),
                        ),
                        if (isLow) ...[
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.warning_rounded,
                            size: 20,
                            color: Color(0xFFF3C623),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (showDivider)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Container(height: 1, color: const Color(0xFFEAEAEA)),
          ),
      ],
    );
  }
}

class _StockStepButton extends StatelessWidget {
  const _StockStepButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: EcoColors.header,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 42,
          height: 42,
          child: Icon(icon, size: 22, color: EcoColors.greenDeep),
        ),
      ),
    );
  }
}
