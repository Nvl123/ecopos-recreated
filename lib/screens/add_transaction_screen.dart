import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/hardware/barcode_scan_service.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/eco_media_image.dart';
import 'checkout_screen.dart';

/// Computes up to 2 uppercase initials from the first word of [name]
/// (e.g. "Lilin 2500" -> "LI", "1p Teh Poci" -> "1P", "1 Ds ABC" -> "1").
String _productInitials(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return '?';
  final firstWord = trimmed.split(RegExp(r'\s+')).first;
  return firstWord.substring(0, math.min(2, firstWord.length)).toUpperCase();
}

/// Tambah Transaksi: pick products, swipe up the lightweight GPU-translated
/// cart sheet to inspect/edit items, and continue to checkout (Rincian).
class AddTransactionScreen extends StatefulWidget {
  const AddTransactionScreen({super.key, this.scanHandler});

  /// Optional override for barcode scanning (used by tests).
  final BarcodeScanHandler? scanHandler;

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _cartScrollController = ScrollController();
  late final AnimationController _expandController;

  String _query = '';
  String _selectedCategory = 'Semua';
  double _dragStartValue = 0;
  double _overscrollAccum = 0;

  @override
  void initState() {
    super.initState();
    _expandController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    _cartScrollController.dispose();
    _expandController.dispose();
    super.dispose();
  }

  void _expandSheet() {
    _overscrollAccum = 0;
    _expandController.animateTo(
      1.0,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  void _collapseSheet() {
    _overscrollAccum = 0;
    if (_cartScrollController.hasClients && _cartScrollController.offset > 0) {
      _cartScrollController.jumpTo(0);
    }
    _expandController.animateTo(
      0.0,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  void _toggleSheet() {
    if (_expandController.value >= 0.5) {
      _collapseSheet();
    } else {
      _expandSheet();
    }
  }

  void _onSheetDragStart(DragStartDetails _) {
    _dragStartValue = _expandController.value;
    _overscrollAccum = 0;
  }

  void _onSheetDragUpdate(DragUpdateDetails details, double dragRange) {
    if (dragRange <= 1) return;
    _expandController.value =
        (_expandController.value - details.delta.dy / dragRange).clamp(0.0, 1.0);
  }

  void _onSheetDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity < -120) {
      _expandSheet();
    } else if (velocity > 120) {
      _collapseSheet();
    } else if (_dragStartValue < 0.5) {
      if (_expandController.value > 0.15) {
        _expandSheet();
      } else {
        _collapseSheet();
      }
    } else {
      if (_expandController.value < 0.85) {
        _collapseSheet();
      } else {
        _expandSheet();
      }
    }
  }

  Future<double?> _promptQty(
    Product product, {
    ProductVariant? variant,
    double initialQty = 1,
    required bool isFraction,
    required bool useDecimal,
    bool showRemove = false,
  }) {
    return showModalBottomSheet<double>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _QtyInputSheet(
        product: product,
        variant: variant,
        initialQty: initialQty,
        isFraction: isFraction,
        useDecimal: useDecimal,
        showRemove: showRemove,
      ),
    );
  }

  Future<void> _onTapProduct(EcoState state, Product product) async {
    if (product.hasVariants && product.variants.isNotEmpty) {
      final pickedVariant = await showModalBottomSheet<ProductVariant>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _VariantPickerSheet(
          product: product,
          useDecimal: state.useDecimal,
          qtyForVariant: (vId) =>
              state.cartQtyFor(product.id, variantId: vId),
        ),
      );
      if (pickedVariant == null || !mounted) return;
      if (state.isFractionUnit(pickedVariant.unit)) {
        final qty = await _promptQty(
          product,
          variant: pickedVariant,
          isFraction: true,
          useDecimal: state.useDecimal,
        );
        if (qty != null && qty > 0 && mounted) {
          state.addToCart(product, variant: pickedVariant, qty: qty);
        }
      } else {
        state.addToCart(product, variant: pickedVariant);
      }
      return;
    }

    if (state.isFractionUnit(product.unit)) {
      final qty = await _promptQty(
        product,
        isFraction: true,
        useDecimal: state.useDecimal,
      );
      if (qty != null && qty > 0 && mounted) {
        state.addToCart(product, qty: qty);
      }
      return;
    }

    state.addToCart(product);
  }

  Future<void> _scanBarcode(EcoState state) async {
    final handler = widget.scanHandler ?? const CameraBarcodeScanHandler();
    final code = await handler.scanBarcode(
      context,
      title: 'Pindai Barcode Produk',
      subtitle: 'Arahkan kamera ke barcode produk untuk masuk keranjang',
      playSound: state.scanSound,
    );
    if (code == null || code.trim().isEmpty || !mounted) return;
    final trimmed = code.trim();
    final match = BarcodeMatcher.findProduct(state.products, trimmed);
    if (match == null) {
      setState(() {
        _searchController.text = trimmed;
        _query = trimmed;
      });
      showEcoSnack(
        context,
        'Produk dengan barcode "$trimmed" tidak ditemukan',
      );
      return;
    }

    final variant = match.variant;
    if (variant != null) {
      if (state.isFractionUnit(variant.unit)) {
        final qty = await _promptQty(
          match.product,
          variant: variant,
          isFraction: true,
          useDecimal: state.useDecimal,
        );
        if (qty != null && qty > 0 && mounted) {
          state.addToCart(match.product, variant: variant, qty: qty);
        }
      } else {
        state.addToCart(match.product, variant: variant);
        showEcoSnack(
          context,
          '${match.product.name} (${variant.name}) ditambahkan',
        );
      }
      return;
    }

    await _onTapProduct(state, match.product);
    if (!mounted) return;
    if (!(match.product.hasVariants && match.product.variants.isNotEmpty) &&
        !state.isFractionUnit(match.product.unit)) {
      showEcoSnack(context, '${match.product.name} ditambahkan');
    }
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
      showEcoSnack(
        context,
        'Keranjang masih kosong. Tambahkan produk terlebih dahulu.',
      );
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
          product.barcode.toLowerCase().contains(query) ||
          product.category.toLowerCase().contains(query) ||
          product.variants.any(
            (v) =>
                v.barcode.toLowerCase().contains(query) ||
                v.sku.toLowerCase().contains(query),
          );
    }).toList();
    final items = state.cart;

    return Scaffold(
      backgroundColor: EcoColors.headerDeep,
      bottomNavigationBar: ColoredBox(
        color: Colors.white,
        child: SafeArea(
          top: false,
          child: _CartFooterBar(
            total: state.cartTotal,
            useDecimal: state.useDecimal,
            onSave: _saveDraft,
            onCheckout: _goToCheckout,
          ),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: ColoredBox(
          color: EcoColors.bg,
          child: LayoutBuilder(
            builder: (context, constraints) {
              const appBarHeight = 55.0;
              const collapsedHeight = 56.0;
              final sheetHeight = math.max(
                collapsedHeight,
                constraints.maxHeight - appBarHeight,
              );
              final maxOffset = math.max(0.0, sheetHeight - collapsedHeight);
              final dragRange = math.max(1.0, maxOffset);

              return Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  // Layer 1: Static header + search + categories + product list.
                  // Isolated in a RepaintBoundary so dragging the sheet never
                  // rebuilds or repaints the product list.
                  RepaintBoundary(
                    child: Column(
                      children: [
                        ColoredBox(
                          color: EcoColors.header,
                          child: Column(
                            children: [
                              EcoAppBar(
                                title: 'Tambah Transaksi',
                                leading: EcoIconButton(
                                  icon: Icons.close_rounded,
                                  tooltip: 'Tutup',
                                  onTap: () =>
                                      Navigator.of(context).maybePop(),
                                ),
                                actions: [
                                  EcoIconButton(
                                    key: const ValueKey(
                                      'scan-transaction-barcode',
                                    ),
                                    icon: Icons.qr_code_scanner_rounded,
                                    tooltip: 'Pindai barcode',
                                    onTap: () => _scanBarcode(state),
                                  ),
                                ],
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(14, 0, 10, 14),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: EcoSearchField(
                                        controller: _searchController,
                                        hint: 'Nama / SKU / Barcode',
                                        onChanged: (value) =>
                                            setState(() => _query = value),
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
                        Container(
                          height: 49,
                          color: EcoColors.blueLight,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            itemCount: state.categories.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (context, index) {
                              final category = state.categories[index];
                              return Center(
                                child: EcoFilterChip(
                                  label: category,
                                  selected: _selectedCategory == category,
                                  onTap: () => setState(
                                    () => _selectedCategory = category,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        Expanded(
                          child: products.isEmpty
                              ? const Padding(
                                  padding: EdgeInsets.only(bottom: 56),
                                  child: EcoEmptyPlaceholder(
                                    icon: Icons.search_off_rounded,
                                    title: 'Produk tidak ditemukan',
                                    message:
                                        'Coba kategori atau kata kunci lain.',
                                  ),
                                )
                              : ListView.builder(
                                  padding: const EdgeInsets.only(
                                    top: 2,
                                    bottom: 64,
                                  ),
                                  itemCount: products.length,
                                  itemBuilder: (context, index) {
                                    final product = products[index];
                                    return _AddProductRow(
                                      product: product,
                                      qty: state.cartQtyFor(product.id),
                                      useDecimal: state.useDecimal,
                                      categoryColor: state.colorForCategory(
                                        product.category,
                                      ),
                                      onTap: () =>
                                          _onTapProduct(state, product),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ),

                  // Layer 2: Scrim dimming the entire screen including the
                  // green AppBar when the cart sheet is pulled up.
                  Positioned.fill(
                    child: AnimatedBuilder(
                      animation: _expandController,
                      builder: (context, _) {
                        final progress = _expandController.value;
                        return IgnorePointer(
                          ignoring: progress <= 0.01,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _collapseSheet,
                            child: ColoredBox(
                              color: Colors.black.withValues(
                                alpha: 0.35 * progress,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),

                  // Layer 3: Constant-height cart sheet translated on the GPU.
                  // Zero relayout and zero product-list rebuild per drag frame.
                  Positioned(
                    left: 0,
                    right: 0,
                    top: appBarHeight,
                    bottom: 0,
                    child: AnimatedBuilder(
                      animation: _expandController,
                      child: RepaintBoundary(
                        child: _CartSheetBody(
                          items: items,
                          useDecimal: state.useDecimal,
                          colorForCategory: state.colorForCategory,
                          expandAnimation: _expandController,
                          scrollController: _cartScrollController,
                          onToggle: _toggleSheet,
                          onDragStart: _onSheetDragStart,
                          onDragUpdate: (d) => _onSheetDragUpdate(d, dragRange),
                          onDragEnd: _onSheetDragEnd,
                          onOverscrollCollapse: (overscroll) {
                            _overscrollAccum += overscroll;
                            if (_overscrollAccum > 18) {
                              _collapseSheet();
                            }
                          },
                          onResetOverscroll: () => _overscrollAccum = 0,
                          onClearAll: () {
                            state.clearCart();
                            _collapseSheet();
                          },
                          onTapItem: (item) async {
                            final isFraction = state.isFractionUnit(
                              item.unitName,
                            );
                            final qty = await _promptQty(
                              item.product,
                              variant: item.variant,
                              initialQty: item.qty,
                              isFraction: isFraction,
                              useDecimal: state.useDecimal,
                              showRemove: true,
                            );
                            if (qty == null || !mounted) return;
                            if (qty <= 0) {
                              state.removeFromCart(
                                item.product.id,
                                variantId: item.variant?.id,
                              );
                              if (state.cart.isEmpty) {
                                _collapseSheet();
                              }
                            } else {
                              state.setCartQty(
                                item.product.id,
                                qty,
                                variantId: item.variant?.id,
                              );
                            }
                          },
                        ),
                      ),
                      builder: (context, child) {
                        return Transform.translate(
                          offset: Offset(
                            0,
                            maxOffset * (1.0 - _expandController.value),
                          ),
                          child: child,
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _AddProductRow extends StatelessWidget {
  const _AddProductRow({
    required this.product,
    required this.qty,
    required this.useDecimal,
    required this.categoryColor,
    required this.onTap,
  });

  final Product product;
  final double qty;
  final bool useDecimal;
  final Color categoryColor;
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
                    EcoMediaImage(
                      imageKey: product.imageKey,
                      width: 40,
                      height: 40,
                      borderRadius: BorderRadius.circular(11),
                      fallbackBuilder: (_) => Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: EcoColors.cover,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          _productInitials(product.name),
                          style: ecoText(
                            size: 14.5,
                            weight: FontWeight.w500,
                            color: const Color(0xFF5C5C5C),
                          ),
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
                            qty > 99 ? '99+' : formatQty(qty),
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
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (product.isFeatured) ...[
                            const Icon(
                              Icons.star_rounded,
                              size: 16,
                              color: Color(0xFFF5B400),
                            ),
                            const SizedBox(width: 4),
                          ],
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
                            product.priceRangeLabel(useDecimal: useDecimal),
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
                            color: categoryColor,
                          ),
                          if (product.sku.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                product.sku,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ecoText(
                                  size: 12,
                                  color: const Color(0xFF757575),
                                ),
                              ),
                            ),
                          ] else
                            const Spacer(),
                          const SizedBox(width: 8),
                          Text(
                            product.stockLabel,
                            style: ecoText(
                              size: 10.5,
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

class _CartSheetBody extends StatelessWidget {
  const _CartSheetBody({
    required this.items,
    required this.useDecimal,
    required this.colorForCategory,
    required this.expandAnimation,
    required this.scrollController,
    required this.onToggle,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.onOverscrollCollapse,
    required this.onResetOverscroll,
    required this.onClearAll,
    required this.onTapItem,
  });

  final List<CartItem> items;
  final bool useDecimal;
  final Color Function(String category) colorForCategory;
  final Animation<double> expandAnimation;
  final ScrollController scrollController;
  final VoidCallback onToggle;
  final GestureDragStartCallback onDragStart;
  final GestureDragUpdateCallback onDragUpdate;
  final GestureDragEndCallback onDragEnd;
  final ValueChanged<double> onOverscrollCollapse;
  final VoidCallback onResetOverscroll;
  final VoidCallback onClearAll;
  final ValueChanged<CartItem> onTapItem;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('cart-swipe-sheet'),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
        boxShadow: [
          BoxShadow(
            color: Color(0x1F000000),
            blurRadius: 12,
            offset: Offset(0, -4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: Column(
          children: [
            GestureDetector(
              key: const ValueKey('cart-sheet-handle'),
              behavior: HitTestBehavior.opaque,
              onTap: onToggle,
              onVerticalDragStart: onDragStart,
              onVerticalDragUpdate: onDragUpdate,
              onVerticalDragEnd: onDragEnd,
              child: SizedBox(
                height: 56,
                child: Column(
                  children: [
                    const SizedBox(height: 8),
                    // Double-line grab handle (=) matching reference UI.
                    Container(
                      width: 20,
                      height: 2,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD0D0D0),
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Container(
                      width: 20,
                      height: 2,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD0D0D0),
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.shopping_basket_rounded,
                              size: 24,
                              color: Color(0xFF6E6E6E),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              'KERANJANG',
                              style: ecoText(
                                size: 19,
                                weight: FontWeight.w700,
                                color: const Color(0xFF757575),
                              ),
                            ),
                            const Spacer(),
                            if (items.isNotEmpty)
                              AnimatedBuilder(
                                animation: expandAnimation,
                                builder: (context, child) {
                                  final opacity = expandAnimation.value;
                                  return IgnorePointer(
                                    ignoring: opacity < 0.5,
                                    child: Opacity(
                                      opacity: opacity,
                                      child: child,
                                    ),
                                  );
                                },
                                child: TextButton(
                                  onPressed: onClearAll,
                                  style: TextButton.styleFrom(
                                    foregroundColor: EcoColors.greenDeep,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                    minimumSize: const Size(0, 32),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: Text(
                                    'Hapus semua',
                                    style: ecoText(
                                      size: 13,
                                      weight: FontWeight.w700,
                                      color: EcoColors.greenDeep,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Text(
                        'Keranjang masih kosong',
                        style: ecoText(size: 14.5, color: EcoColors.text),
                      ),
                    )
                  : NotificationListener<ScrollNotification>(
                      onNotification: (notification) {
                        if (notification is OverscrollNotification &&
                            notification.overscroll < 0 &&
                            notification.dragDetails != null) {
                          onOverscrollCollapse(-notification.overscroll);
                        } else if (notification is ScrollUpdateNotification &&
                            notification.metrics.pixels > 0) {
                          onResetOverscroll();
                        } else if (notification is ScrollEndNotification) {
                          onResetOverscroll();
                        }
                        return false;
                      },
                      child: ListView.separated(
                        controller: scrollController,
                        physics: const AlwaysScrollableScrollPhysics(
                          parent: ClampingScrollPhysics(),
                        ),
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final item = items[index];
                          return _CartItemCard(
                            item: item,
                            useDecimal: useDecimal,
                            categoryColor:
                                colorForCategory(item.product.category),
                            onTap: () => onTapItem(item),
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CartItemCard extends StatelessWidget {
  const _CartItemCard({
    required this.item,
    required this.useDecimal,
    required this.categoryColor,
    required this.onTap,
  });

  final CartItem item;
  final bool useDecimal;
  final Color categoryColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final unitPriceText =
        '${formatRupiah(item.unitPrice, useDecimal: useDecimal)}/${item.unitName}${item.isWholesaleApplied ? ' · Grosir' : ''}';
    return Material(
      color: const Color(0xFFE4F6DF),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ecoText(
                        size: 14.5,
                        weight: FontWeight.w700,
                        color: const Color(0xFF555555),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatRupiah(item.subtotal, useDecimal: useDecimal),
                    style: ecoText(
                      size: 15.5,
                      weight: FontWeight.w500,
                      color: const Color(0xFF555555),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  EcoCategoryChip(
                    category: item.product.category,
                    color: categoryColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      unitPriceText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ecoText(
                        size: 12.5,
                        color: const Color(0xFF5E6B5E),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${formatQty(item.qty)} ${item.unitName}',
                    style: ecoText(
                      size: 12.5,
                      color: const Color(0xFF5E6B5E),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CartFooterBar extends StatelessWidget {
  const _CartFooterBar({
    required this.total,
    required this.useDecimal,
    required this.onSave,
    required this.onCheckout,
  });

  final int total;
  final bool useDecimal;
  final VoidCallback onSave;
  final VoidCallback onCheckout;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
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
          const SizedBox(width: 10),
          Expanded(
            child: Material(
              color: EcoColors.header,
              borderRadius: BorderRadius.circular(23),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const ValueKey('cart-checkout-btn'),
                onTap: onCheckout,
                child: SizedBox(
                  height: 46,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Text(
                        formatRupiah(total, useDecimal: useDecimal),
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
    );
  }
}

class _VariantPickerSheet extends StatelessWidget {
  const _VariantPickerSheet({
    required this.product,
    required this.useDecimal,
    required this.qtyForVariant,
  });

  final Product product;
  final bool useDecimal;
  final double Function(String variantId) qtyForVariant;

  @override
  Widget build(BuildContext context) {
    return EcoSheetShell(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.6,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Pilih Varian · ${product.name}',
              style: ecoText(
                size: 17,
                weight: FontWeight.w700,
                color: const Color(0xFF4D4D4D),
              ),
            ),
            const SizedBox(height: 10),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: product.variants.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final v = product.variants[index];
                  final qty = qtyForVariant(v.id);
                  return Material(
                    color: EcoColors.bg,
                    borderRadius: BorderRadius.circular(10),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => Navigator.of(context).pop(v),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 11,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    v.name,
                                    style: ecoText(
                                      size: 14.5,
                                      weight: FontWeight.w700,
                                      color: EcoColors.textDark,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    v.stockLabel,
                                    style: ecoText(
                                      size: 12,
                                      color: EcoColors.textSoft,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (qty > 0) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: EcoColors.greenPale,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${formatQty(qty)}x',
                                  style: ecoText(
                                    size: 11.5,
                                    weight: FontWeight.w700,
                                    color: EcoColors.greenDeep,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Text(
                              formatRupiah(v.price, useDecimal: useDecimal),
                              style: ecoText(
                                size: 14,
                                weight: FontWeight.w700,
                                color: EcoColors.cyan,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QtyInputSheet extends StatefulWidget {
  const _QtyInputSheet({
    required this.product,
    this.variant,
    required this.initialQty,
    required this.isFraction,
    required this.useDecimal,
    this.showRemove = false,
  });

  final Product product;
  final ProductVariant? variant;
  final double initialQty;
  final bool isFraction;
  final bool useDecimal;
  final bool showRemove;

  @override
  State<_QtyInputSheet> createState() => _QtyInputSheetState();
}

class _QtyInputSheetState extends State<_QtyInputSheet> {
  late final TextEditingController _controller;

  String get _unitName => widget.variant?.unit ?? widget.product.unit;
  String get _title => widget.variant == null
      ? widget.product.name
      : '${widget.product.name} - ${widget.variant!.name}';
  double get _step => widget.isFraction ? 0.5 : 1.0;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: formatQty(widget.initialQty));
    _controller.addListener(_onChanged);
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    _controller.dispose();
    super.dispose();
  }

  void _setQty(double qty) {
    final safe = qty < 0 ? 0.0 : qty;
    final text = formatQty(safe);
    _controller.text = text;
    _controller.selection = TextSelection.collapsed(offset: text.length);
  }

  void _apply() {
    final qty = parseFlexibleDouble(_controller.text);
    if (qty <= 0) return;
    Navigator.of(context).pop(qty);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final currentQty = parseFlexibleDouble(_controller.text);
    final previewUnitPrice = widget.product.effectiveUnitPrice(
      qty: currentQty > 0 ? currentQty : 1,
      variant: widget.variant,
    );
    final basePrice = widget.variant?.price ?? widget.product.price;
    final isWholesale = previewUnitPrice != basePrice;
    final presets = widget.isFraction
        ? const [0.5, 1.0, 1.5, 2.0]
        : const [1.0, 2.0, 5.0, 10.0];

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: EcoSheetShell(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _title,
                style: ecoText(
                  size: 17,
                  weight: FontWeight.w700,
                  color: const Color(0xFF4D4D4D),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  if (widget.showRemove) ...[
                    _StepperCircleButton(
                      icon: Icons.remove_rounded,
                      onTap: () => _setQty(
                        math.max(_step, currentQty - _step),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: EcoOutlinedField(
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const ValueKey('qty-input-field'),
                              controller: _controller,
                              autofocus: !widget.showRemove,
                              keyboardType: TextInputType.numberWithOptions(
                                decimal: widget.isFraction,
                              ),
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  widget.isFraction
                                      ? RegExp(r'[0-9.,]')
                                      : RegExp(r'[0-9]'),
                                ),
                              ],
                              style: ecoText(
                                size: 16,
                                color: EcoColors.textDark,
                              ),
                              cursorColor: EcoColors.greenDeep,
                              decoration: const InputDecoration(
                                isCollapsed: true,
                                border: InputBorder.none,
                              ),
                            ),
                          ),
                          Text(
                            _unitName,
                            style: ecoText(
                              size: 14.5,
                              weight: FontWeight.w700,
                              color: EcoColors.textSoft,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (widget.showRemove) ...[
                    const SizedBox(width: 8),
                    _StepperCircleButton(
                      icon: Icons.add_rounded,
                      onTap: () => _setQty(currentQty + _step),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final preset in presets)
                    ActionChip(
                      label: Text('${formatQty(preset)} $_unitName'),
                      onPressed: () => _setQty(preset),
                    ),
                ],
              ),
              if (currentQty > 0) ...[
                const SizedBox(height: 10),
                Text(
                  '${formatRupiah(previewUnitPrice, useDecimal: widget.useDecimal)} / $_unitName${isWholesale ? ' (Harga Grosir)' : ''} · Total ${formatRupiah((previewUnitPrice * currentQty).round(), useDecimal: widget.useDecimal)}',
                  style: ecoText(
                    size: 13,
                    weight: FontWeight.w700,
                    color: isWholesale ? EcoColors.greenDeep : EcoColors.cyan,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              if (widget.showRemove)
                Row(
                  children: [
                    TextButton.icon(
                      onPressed: () => Navigator.of(context).pop(0.0),
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        size: 20,
                        color: Color(0xFFC62828),
                      ),
                      label: Text(
                        'Hapus',
                        style: ecoText(
                          size: 14,
                          weight: FontWeight.w700,
                          color: const Color(0xFFC62828),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: EcoPillButton(
                        label: 'SIMPAN',
                        height: 44,
                        onTap: currentQty > 0 ? _apply : null,
                      ),
                    ),
                  ],
                )
              else
                EcoPillButton(
                  label: 'TAMBAHKAN',
                  height: 44,
                  onTap: currentQty > 0 ? _apply : null,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepperCircleButton extends StatelessWidget {
  const _StepperCircleButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: EcoColors.greenPale,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, size: 22, color: EcoColors.greenDeep),
        ),
      ),
    );
  }
}
