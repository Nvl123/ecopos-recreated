import 'dart:async';
import 'dart:collection';

import 'package:flutter/material.dart';

import 'data/cloud/cloud_auth_controller.dart';
import 'data/local/database_seeder.dart';
import 'data/media/media_cache_store.dart';
import 'data/media/media_service.dart';
import 'data/repositories/repositories.dart';
import 'data/sync/sync_controller.dart';
import 'domain/numbering_generator.dart';
import 'domain/pricing_calculator.dart';
import 'domain/product_import.dart';
import 'models.dart';
import 'theme.dart';

/// Global app state backed by [EcoRepositories] (SQLite via drift).
///
/// When [repositories] is omitted (e.g. web fallback or lightweight widget
/// tests), the state initializes synchronously with in-memory defaults from
/// [DatabaseSeeder] so existing UI flows keep working unchanged.
class EcoState extends ChangeNotifier {
  EcoState({
    EcoRepositories? repositories,
    bool closeDatabaseOnDispose = false,
    CloudAuthController? auth,
    SyncController? sync,
    MediaService? media,
  }) : _repos = repositories,
       // ignore: prefer_initializing_formals
       _closeDatabaseOnDispose = closeDatabaseOnDispose,
       auth = auth ?? CloudAuthController() {
    this.media =
        media ??
        MediaService(
          auth: this.auth,
          cache: repositories == null
              ? MemoryMediaCacheStore()
              : FileMediaCacheStore(),
        );
    this.sync =
        sync ??
        SyncController(
          auth: this.auth,
          repositories: _repos,
          onBeforePush: this.media.uploadPendingLocalMedia,
          onRemoteDataApplied: reloadFromDatabase,
        );
    if (_repos == null) {
      _loadInMemoryDefaults(seedDemoData: true);
      _initialized = true;
    }
  }

  /// Cloud store account & paired-device session state.
  final CloudAuthController auth;

  /// Product photo & store receipt logo cache/upload service (Cloudflare R2).
  late final MediaService media;

  /// Multi-device near-realtime sync engine (Opsi 1).
  late final SyncController sync;

  final EcoRepositories? _repos;
  final bool _closeDatabaseOnDispose;
  bool _initialized = false;
  Future<void> _writeQueue = Future<void>.value();

  bool get isInitialized => _initialized;

  void _loadInMemoryDefaults({required bool seedDemoData}) {
    _units
      ..clear()
      ..addAll(DatabaseSeeder.defaultUnits);
    _paymentMethodItems
      ..clear()
      ..addAll(DatabaseSeeder.defaultPaymentMethods);
    _categoryItems.clear();
    _products.clear();
    if (seedDemoData) {
      _categoryItems.addAll(DatabaseSeeder.demoCategories);
      _products.addAll(DatabaseSeeder.demoProducts);
    }
  }

  /// Seeds defaults (if DB is empty) and loads persisted records into memory.
  Future<void> initialize({bool seedDemoData = true}) async {
    final repos = _repos;
    if (repos == null) {
      _loadInMemoryDefaults(seedDemoData: seedDemoData);
      _initialized = true;
      notifyListeners();
      return;
    }
    await DatabaseSeeder.seedIfEmpty(repos, seedDemoData: seedDemoData);
    await reloadFromDatabase();
    _initialized = true;
    notifyListeners();
  }

  /// Reloads all domain lists and settings from the local SQLite database.
  Future<void> reloadFromDatabase() async {
    final repos = _repos;
    if (repos == null) return;

    final loadedCategories = await repos.categories.getAll();
    final loadedUnits = await repos.units.getAll();
    final loadedPaymentMethods = await repos.paymentMethods.getAll();
    final loadedProducts = await repos.products.getAll(
      sortOrder: 'Produk baru di atas',
    );
    final loadedCustomers = await repos.customers.getAll();
    final loadedDiscounts = await repos.discounts.getAll();
    final loadedSettings = await repos.settings.getAll();
    _applySettings(loadedSettings);
    final loadedTransactions = await repos.transactions.getAll(
      includeCancelled: true,
      countTaxAsIncome: countTaxAsIncome,
    );
    final loadedPayments = await repos.transactions.getAllPayments();
    final loadedCurrentCart = await repos.carts.getCurrentCart();
    final loadedDrafts = await repos.carts.getAll(isDraft: true);

    _categoryItems
      ..clear()
      ..addAll(loadedCategories);
    _units
      ..clear()
      ..addAll(loadedUnits);
    _paymentMethodItems
      ..clear()
      ..addAll(loadedPaymentMethods);
    _products
      ..clear()
      ..addAll(loadedProducts);
    _customers
      ..clear()
      ..addAll(loadedCustomers);
    _discounts
      ..clear()
      ..addAll(loadedDiscounts);
    _transactions
      ..clear()
      ..addAll(loadedTransactions);
    _paymentsByTransaction.clear();
    for (final row in loadedPayments) {
      _paymentsByTransaction
          .putIfAbsent(row.transactionId, () => [])
          .add(
            TransactionPayment(
              id: row.id,
              transactionId: row.transactionId,
              amount: row.amount.round(),
              method: row.method,
              note: row.note,
              paidAt: DateTime.fromMillisecondsSinceEpoch(row.paidAt),
            ),
          );
    }
    // Kompatibilitas data lama: transaksi dengan paid > 0 tetapi belum punya
    // baris pembayaran tetap ditampilkan sebagai pembayaran awal.
    for (final trx in _transactions) {
      final existing = _paymentsByTransaction[trx.id];
      if ((existing == null || existing.isEmpty) && trx.paid > 0) {
        _paymentsByTransaction[trx.id] = [
          TransactionPayment(
            id: 'legacy-${trx.id}',
            transactionId: trx.id,
            amount: trx.paid,
            method: trx.method,
            note: 'Pembayaran awal',
            paidAt: trx.createdAt,
          ),
        ];
      }
    }
    _cart
      ..clear()
      ..addAll(loadedCurrentCart?.items ?? const []);
    _cartNote = loadedCurrentCart?.note ?? '';
    _cartCustomer = loadedCurrentCart?.customerName ?? 'Tidak ada';
    _draftCarts
      ..clear()
      ..addAll(loadedDrafts);
    _invoiceCounter = _transactions.length;
    notifyListeners();
  }

  void _enqueueWrite(Future<void> Function(EcoRepositories repos) action) {
    final repos = _repos;
    if (repos == null) return;
    _writeQueue = _writeQueue.then((_) async {
      try {
        await action(repos);
        sync.notifyLocalChange();
      } catch (error, stackTrace) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stackTrace,
            library: 'eco_pos',
            context: ErrorDescription('while persisting EcoState change'),
          ),
        );
      }
    });
  }

  /// Waits for all queued SQLite write operations to complete.
  Future<void> flushPendingWrites() => _writeQueue;

  @override
  void dispose() {
    sync.dispose();
    media.dispose();
    auth.dispose();
    if (_closeDatabaseOnDispose && _repos != null) {
      final db = _repos.db;
      _writeQueue.whenComplete(db.close);
    }
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Categories
  // ---------------------------------------------------------------------------
  final List<CategoryItem> _categoryItems = [];

  UnmodifiableListView<CategoryItem> get categoryItems =>
      UnmodifiableListView(_categoryItems);

  Color colorForCategory(String name) {
    for (final cat in _categoryItems) {
      if (cat.name == name) return cat.color;
    }
    return EcoColors.chipGray;
  }

  void addCategory(String name, Color color) {
    final item = CategoryItem(id: newId(), name: name, color: color);
    final sortOrder = _categoryItems.length;
    _categoryItems.add(item);
    notifyListeners();
    _enqueueWrite(
      (repos) => repos.categories.upsert(item, sortOrder: sortOrder),
    );
  }

  void updateCategory(String id, String name, Color color) {
    final index = _categoryItems.indexWhere((item) => item.id == id);
    if (index == -1) return;
    final oldName = _categoryItems[index].name;
    final updated = _categoryItems[index].copyWith(name: name, color: color);
    _categoryItems[index] = updated;
    if (oldName != name) {
      for (var i = 0; i < _products.length; i++) {
        if (_products[i].category == oldName) {
          _products[i] = _products[i].copyWith(category: name);
        }
      }
    }
    notifyListeners();
    _enqueueWrite(
      (repos) => repos.categories.upsert(updated, sortOrder: index),
    );
  }

  void removeCategory(String id) {
    final index = _categoryItems.indexWhere((item) => item.id == id);
    if (index == -1) return;
    final removed = _categoryItems.removeAt(index);
    for (var i = 0; i < _products.length; i++) {
      if (_products[i].category == removed.name) {
        _products[i] = _products[i].copyWith(
          category: ProductRepository.defaultCategory,
        );
      }
    }
    notifyListeners();
    _enqueueWrite((repos) => repos.categories.softDelete(id));
  }

  void reorderCategories(int oldIndex, int newIndex) {
    final item = _categoryItems.removeAt(oldIndex);
    _categoryItems.insert(newIndex, item);
    final orderedIds = _categoryItems.map((c) => c.id).toList(growable: false);
    notifyListeners();
    _enqueueWrite((repos) => repos.categories.reorder(orderedIds));
  }

  // ---------------------------------------------------------------------------
  // Units (Satuan)
  // ---------------------------------------------------------------------------
  final List<UnitItem> _units = [];

  UnmodifiableListView<UnitItem> get units => UnmodifiableListView(_units);

  List<String> get availableUnits =>
      _units.map((u) => u.name).toList(growable: false);

  bool isFractionUnit(String unitName) {
    final target = unitName.trim().toLowerCase();
    for (final unit in _units) {
      if (unit.name.trim().toLowerCase() == target) {
        return unit.isFraction;
      }
    }
    return false;
  }

  void addUnit(String name, {required bool isFraction}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    if (_units.any((u) => u.name.toLowerCase() == trimmed.toLowerCase())) {
      return;
    }
    final unit = UnitItem(id: newId(), name: trimmed, isFraction: isFraction);
    _units.add(unit);
    notifyListeners();
    _enqueueWrite((repos) => repos.units.upsert(unit));
  }

  void removeUnit(String id) {
    final index = _units.indexWhere((u) => u.id == id);
    if (index == -1) return;
    _units.removeAt(index);
    notifyListeners();
    _enqueueWrite((repos) => repos.units.softDelete(id));
  }

  // ---------------------------------------------------------------------------
  // Catalogue
  // ---------------------------------------------------------------------------
  final List<Product> _products = [];

  UnmodifiableListView<Product> get products => UnmodifiableListView(_products);

  int get productCount => _products.length;

  /// Catalogue ordered according to the "Urutkan" setting.
  List<Product> get sortedProducts {
    final list = [..._products];
    switch (sortOrder) {
      case 'Produk baru di bawah':
      case 'Produk lama di atas':
        return list.reversed.toList();
      case 'Nama A-Z':
        list.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
        return list;
      case 'Nama Z-A':
        list.sort(
          (a, b) => b.name.toLowerCase().compareTo(a.name.toLowerCase()),
        );
        return list;
      case 'Harga terkecil':
        list.sort((a, b) => a.price.compareTo(b.price));
        return list;
      case 'Harga termahal':
        list.sort((a, b) => b.price.compareTo(a.price));
        return list;
      default:
        return list;
    }
  }

  void addProduct(Product product) {
    _products.insert(0, product);
    notifyListeners();
    _enqueueWrite((repos) => repos.products.upsert(product));
  }

  void updateProduct(Product updated) {
    final index = _products.indexWhere((item) => item.id == updated.id);
    if (index == -1) return;
    _products[index] = updated;
    notifyListeners();
    _enqueueWrite((repos) => repos.products.upsert(updated));
  }

  /// Imports parsed products into SQLite + sync outbox (or the in-memory
  /// fallback used by lightweight tests), matching existing rows by non-empty
  /// SKU first and falling back to product name when SKU is empty.
  Future<ProductImportOutcome> importProducts(List<Product> products) async {
    final variantCount = products.fold<int>(
      0,
      (sum, product) => sum + product.variants.length,
    );
    final wholesaleCount = products.fold<int>(
      0,
      (sum, product) => sum + product.wholesales.length,
    );
    final optionCount = products.fold<int>(
      0,
      (sum, product) => sum + product.options.length,
    );
    if (products.isEmpty) {
      return const ProductImportOutcome(
        processedCount: 0,
        variantCount: 0,
        wholesaleCount: 0,
        optionCount: 0,
      );
    }

    final repos = _repos;
    if (repos == null) {
      _importProductsInMemory(products);
      notifyListeners();
      return ProductImportOutcome(
        processedCount: products.length,
        variantCount: variantCount,
        wholesaleCount: wholesaleCount,
        optionCount: optionCount,
      );
    }

    final completer = Completer<ProductImportOutcome>();
    _writeQueue = _writeQueue.then((_) async {
      try {
        final processed = await repos.products.upsertBatch(
          products,
          autoCreateCategoriesAndUnits: true,
          recordOutbox: true,
          recordUnitOutbox: true,
        );
        await reloadFromDatabase();
        sync.notifyLocalChange();
        completer.complete(
          ProductImportOutcome(
            processedCount: processed,
            variantCount: variantCount,
            wholesaleCount: wholesaleCount,
            optionCount: optionCount,
          ),
        );
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  void _importProductsInMemory(List<Product> products) {
    const palette = <Color>[
      Color(0xFF5A6EE8),
      Color(0xFFD62B2B),
      Color(0xFF1B8A4E),
      Color(0xFFF57C2A),
      Color(0xFF9C51E0),
      Color(0xFF17A2F5),
    ];
    void ensureCategory(String rawName) {
      final name = rawName.trim();
      if (name.isEmpty ||
          name.toLowerCase() ==
              ProductRepository.defaultCategory.toLowerCase()) {
        return;
      }
      if (_categoryItems.any(
        (category) => category.name.toLowerCase() == name.toLowerCase(),
      )) {
        return;
      }
      _categoryItems.add(
        CategoryItem(
          id: newId(),
          name: name,
          color: palette[_categoryItems.length % palette.length],
        ),
      );
    }

    void ensureUnit(String rawName) {
      final name = rawName.trim();
      if (name.isEmpty) return;
      if (_units.any((unit) => unit.name.toLowerCase() == name.toLowerCase())) {
        return;
      }
      _units.add(UnitItem(id: newId(), name: name, isFraction: false));
    }

    for (final incoming in products) {
      ensureCategory(incoming.category);
      ensureUnit(incoming.unit);
      for (final variant in incoming.variants) {
        ensureUnit(variant.unit);
      }
      final sku = incoming.sku.trim().toLowerCase();
      final name = incoming.name.trim().toLowerCase();
      var index = -1;
      if (sku.isNotEmpty) {
        index = _products.indexWhere(
          (product) => product.sku.trim().toLowerCase() == sku,
        );
      }
      if (index == -1 && sku.isEmpty) {
        index = _products.indexWhere(
          (product) => product.name.trim().toLowerCase() == name,
        );
      }
      if (index >= 0) {
        _products[index] = incoming.copyWith(id: _products[index].id);
      } else {
        _products.insert(0, incoming);
      }
    }
  }

  void deleteProduct(String id) {
    _products.removeWhere((item) => item.id == id);
    final cartCountBefore = _cart.length;
    _cart.removeWhere((item) => item.product.id == id);
    final cartChanged = _cart.length != cartCountBefore;
    notifyListeners();
    _enqueueWrite((repos) => repos.products.softDelete(id));
    if (cartChanged) {
      if (_cart.isEmpty) {
        _cartNote = '';
        _cartCustomer = 'Tidak ada';
      }
      _persistCurrentCart();
    }
  }

  void updateProductStock(String id, num stock, {String? variantId}) {
    final nextStock = stock.toDouble();
    final index = _products.indexWhere((item) => item.id == id);
    if (index == -1) return;
    final product = _products[index];
    if (variantId != null) {
      final variants = product.variants
          .map((v) => v.id == variantId ? v.copyWith(stock: nextStock) : v)
          .toList(growable: false);
      _products[index] = product.copyWith(variants: variants);
    } else {
      _products[index] = product.copyWith(stock: nextStock);
    }
    notifyListeners();
    _enqueueWrite(
      (repos) => repos.products.setStock(
        productId: id,
        variantId: variantId,
        newStock: nextStock,
        note: 'Penyesuaian manual dari Mode Stok',
      ),
    );
  }

  /// Mengubah stok produk (atau varian) ber-trackStock di memori sebesar [delta].
  /// Produk/varian unlimited (`trackStock == false`) tidak terpengaruh.
  void _applyLocalStockDelta(
    String productId,
    double delta, {
    String? variantId,
  }) {
    final index = _products.indexWhere((item) => item.id == productId);
    if (index == -1) return;
    final product = _products[index];
    if (variantId != null) {
      final variants = product.variants
          .map((v) {
            if (v.id != variantId || !v.trackStock) return v;
            return v.copyWith(stock: v.stock + delta);
          })
          .toList(growable: false);
      _products[index] = product.copyWith(variants: variants);
      return;
    }
    if (!product.trackStock) return;
    _products[index] = product.copyWith(stock: product.stock + delta);
  }

  List<String> get categories => [
    'Semua',
    ..._categoryItems.map((c) => c.name),
  ];

  // ---------------------------------------------------------------------------
  // Cart & Drafts
  // ---------------------------------------------------------------------------
  final List<CartItem> _cart = [];
  final List<ActiveCartRecord> _draftCarts = [];
  String _cartNote = '';
  String _cartCustomer = 'Tidak ada';

  UnmodifiableListView<CartItem> get cart => UnmodifiableListView(_cart);

  UnmodifiableListView<ActiveCartRecord> get draftCarts =>
      UnmodifiableListView(_draftCarts);

  String get cartNote => _cartNote;

  String get cartCustomer => _cartCustomer;

  bool get hasCartItems => _cart.isNotEmpty;

  double get cartCount => _cart.fold<double>(0, (sum, item) => sum + item.qty);

  int get cartTotal => _cart.fold<int>(0, (sum, item) => sum + item.subtotal);

  double cartQtyFor(String productId, {String? variantId}) {
    var total = 0.0;
    for (final item in _cart) {
      if (item.product.id != productId) continue;
      if (variantId != null && item.variant?.id != variantId) continue;
      total += item.qty;
    }
    return total;
  }

  void _persistCurrentCart() {
    if (_cart.isEmpty) {
      _enqueueWrite((repos) => repos.carts.clearCurrentCart());
      return;
    }
    final snapshot = _cart.map((e) => e.copy()).toList(growable: false);
    final note = _cartNote;
    final customer = _cartCustomer;
    final updatedAt = DateTime.now();
    _enqueueWrite(
      (repos) => repos.carts.saveCart(
        ActiveCartRecord(
          id: CartRepository.currentCartId,
          items: snapshot,
          customerName: customer,
          note: note,
          isDraft: false,
          updatedAt: updatedAt,
        ),
      ),
    );
  }

  void addToCart(Product product, {ProductVariant? variant, num qty = 1}) {
    final delta = qty.toDouble();
    if (delta <= 0) return;
    for (final item in _cart) {
      if (item.product.id == product.id && item.variant?.id == variant?.id) {
        item.qty += delta;
        notifyListeners();
        _persistCurrentCart();
        return;
      }
    }
    _cart.add(CartItem(product: product, variant: variant, qty: delta));
    notifyListeners();
    _persistCurrentCart();
  }

  void decrementFromCart(String productId, {String? variantId, num step = 1}) {
    final index = _cart.indexWhere(
      (item) => item.product.id == productId && item.variant?.id == variantId,
    );
    if (index == -1) return;
    final nextQty = _cart[index].qty - step.toDouble();
    if (nextQty > 1e-9) {
      _cart[index].qty = nextQty;
    } else {
      _cart.removeAt(index);
      if (_cart.isEmpty) {
        _cartNote = '';
        _cartCustomer = 'Tidak ada';
      }
    }
    notifyListeners();
    _persistCurrentCart();
  }

  void setCartQty(String productId, num qty, {String? variantId}) {
    final index = _cart.indexWhere(
      (item) => item.product.id == productId && item.variant?.id == variantId,
    );
    if (index == -1) return;
    final nextQty = qty.toDouble();
    if (nextQty <= 1e-9) {
      _cart.removeAt(index);
      if (_cart.isEmpty) {
        _cartNote = '';
        _cartCustomer = 'Tidak ada';
      }
    } else {
      _cart[index].qty = nextQty;
    }
    notifyListeners();
    _persistCurrentCart();
  }

  void removeFromCart(String productId, {String? variantId}) {
    _cart.removeWhere(
      (item) => item.product.id == productId && item.variant?.id == variantId,
    );
    if (_cart.isEmpty) {
      _cartNote = '';
      _cartCustomer = 'Tidak ada';
    }
    notifyListeners();
    _persistCurrentCart();
  }

  void clearCart() {
    if (_cart.isEmpty && _cartNote.isEmpty && _cartCustomer == 'Tidak ada') {
      return;
    }
    _cart.clear();
    _cartNote = '';
    _cartCustomer = 'Tidak ada';
    notifyListeners();
    _persistCurrentCart();
  }

  /// Used by "Pesan Ulang" on a transaction detail screen.
  void fillCartFromItems(List<CartItem> items) {
    _cart
      ..clear()
      ..addAll(items.map((item) => item.copy()));
    _cartNote = '';
    _cartCustomer = 'Tidak ada';
    notifyListeners();
    _persistCurrentCart();
  }

  /// Saves the active cart as a persistent draft transaction and clears the
  /// running cart. Returns `null` when the cart is empty.
  ActiveCartRecord? saveCartAsDraft({
    String? label,
    String? note,
    String? customer,
  }) {
    if (_cart.isEmpty) return null;
    final resolvedNote = (note ?? _cartNote).trim();
    final rawCustomer = (customer ?? _cartCustomer).trim();
    final resolvedCustomer = rawCustomer.isEmpty ? 'Tidak ada' : rawCustomer;
    final rawLabel = label?.trim() ?? '';
    final resolvedLabel = rawLabel.isNotEmpty
        ? rawLabel
        : (resolvedCustomer != 'Tidak ada'
              ? resolvedCustomer
              : 'Draft #${_draftCarts.length + 1}');
    final snapshot = _cart.map((item) => item.copy()).toList(growable: false);
    final draft = ActiveCartRecord(
      id: newId(),
      label: resolvedLabel,
      items: snapshot,
      customerName: resolvedCustomer,
      note: resolvedNote,
      isDraft: true,
      updatedAt: DateTime.now(),
    );

    _draftCarts.insert(0, draft);
    _cart.clear();
    _cartNote = '';
    _cartCustomer = 'Tidak ada';
    notifyListeners();

    _enqueueWrite((repos) async {
      await repos.carts.saveCart(draft);
      await repos.carts.clearCurrentCart();
    });
    return draft;
  }

  /// Restores a saved draft back into the active cart. If another cart is
  /// currently active, it is parked as a draft first so no items are lost.
  bool loadDraftToCart(String draftId) {
    final index = _draftCarts.indexWhere((d) => d.id == draftId);
    if (index == -1) return false;
    final draft = _draftCarts.removeAt(index);

    ActiveCartRecord? parkedDraft;
    if (_cart.isNotEmpty) {
      final rawCustomer = _cartCustomer.trim();
      final parkedCustomer = rawCustomer.isEmpty ? 'Tidak ada' : rawCustomer;
      final parkedLabel = parkedCustomer != 'Tidak ada'
          ? parkedCustomer
          : 'Draft #${_draftCarts.length + 1}';
      parkedDraft = ActiveCartRecord(
        id: newId(),
        label: parkedLabel,
        items: _cart.map((item) => item.copy()).toList(growable: false),
        customerName: parkedCustomer,
        note: _cartNote.trim(),
        isDraft: true,
        updatedAt: DateTime.now(),
      );
      _draftCarts.insert(0, parkedDraft);
    }

    _cart
      ..clear()
      ..addAll(draft.items.map((item) => item.copy()));
    _cartNote = draft.note;
    _cartCustomer = draft.customerName;
    final restoredSnapshot = _cart
        .map((item) => item.copy())
        .toList(growable: false);
    final restoredNote = _cartNote;
    final restoredCustomer = _cartCustomer;
    final restoredAt = DateTime.now();
    notifyListeners();

    _enqueueWrite((repos) async {
      if (parkedDraft != null) {
        await repos.carts.saveCart(parkedDraft);
      }
      await repos.carts.deleteCart(draftId);
      await repos.carts.saveCart(
        ActiveCartRecord(
          id: CartRepository.currentCartId,
          items: restoredSnapshot,
          customerName: restoredCustomer,
          note: restoredNote,
          isDraft: false,
          updatedAt: restoredAt,
        ),
      );
    });
    return true;
  }

  void deleteDraftCart(String draftId) {
    final index = _draftCarts.indexWhere((d) => d.id == draftId);
    if (index == -1) return;
    _draftCarts.removeAt(index);
    notifyListeners();
    _enqueueWrite((repos) => repos.carts.deleteCart(draftId));
  }

  // ---------------------------------------------------------------------------
  // Transactions
  // ---------------------------------------------------------------------------
  final List<TransactionRecord> _transactions = [];
  final Map<String, List<TransactionPayment>> _paymentsByTransaction = {};
  int _invoiceCounter = 0;
  int? _lastQueueResetMs;

  UnmodifiableListView<TransactionRecord> get transactions =>
      UnmodifiableListView(_transactions);

  TransactionRecord? transactionById(String id) {
    for (final trx in _transactions) {
      if (trx.id == id) return trx;
    }
    return null;
  }

  /// Riwayat pembayaran (DP, cicilan, pelunasan) untuk transaksi [id].
  List<TransactionPayment> paymentsFor(String id) {
    return List<TransactionPayment>.unmodifiable(
      _paymentsByTransaction[id] ?? const [],
    );
  }

  /// Generate next invoice number based on current [invoiceType] setting.
  ///
  /// Queue numbering is tracked independently via [TransactionRecord.queueNumber]
  /// so enabling the queue never overrides the invoice format.
  String generateInvoiceNumber({
    DateTime? date,
    String? manual,
    String prefix = 'IN',
  }) {
    final dateToUse = date ?? DateTime.now();
    final trimmed = manual?.trim() ?? '';
    if (trimmed.isNotEmpty) return trimmed;

    final generated = InvoiceNumberGenerator.generate(
      invoiceType: invoiceType,
      date: dateToUse,
      prefix: prefix,
      existingInvoices: _transactions.map((trx) => trx.invoice),
      defaultSequence: _invoiceCounter,
      manual: manual,
    );
    if (invoiceType != 'Tanggal + Urutan' && invoiceType != 'Angka Urut') {
      _invoiceCounter++;
    }
    return generated;
  }

  /// Pure preview of the queue number that the next sale transaction will get.
  int previewNextQueueNumber({DateTime? now}) {
    final effectiveNow = now ?? DateTime.now();
    final lastResetAt = _lastQueueResetMs == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(_lastQueueResetMs!);
    final willReset = QueueNumberScheduler.shouldReset(
      now: effectiveNow,
      schedule: queueResetSchedule,
      resetTime: queueResetTime,
      lastResetAt: lastResetAt,
    );
    return willReset ? queueStartNumber : nextQueueNumber;
  }

  /// Marks the queue baseline timestamp to [now] so a user-configured
  /// [nextQueueNumber] is not immediately reset on the next transaction.
  void markQueueConfigured([DateTime? now]) {
    _lastQueueResetMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
  }

  /// Automatically resets [nextQueueNumber] to [queueStartNumber] when the
  /// configured schedule and reset time boundary has passed since the last
  /// queue update. Returns `true` when a reset occurred.
  bool resetQueueIfNeeded([DateTime? now]) {
    final effectiveNow = now ?? DateTime.now();
    if (_lastQueueResetMs == null) {
      _lastQueueResetMs = effectiveNow.millisecondsSinceEpoch;
      final baselineMs = _lastQueueResetMs!;
      _enqueueWrite(
        (repos) => repos.settings.setValue('lastQueueResetAt', baselineMs),
      );
      return false;
    }

    final lastResetAt = DateTime.fromMillisecondsSinceEpoch(_lastQueueResetMs!);
    final shouldReset = QueueNumberScheduler.shouldReset(
      now: effectiveNow,
      schedule: queueResetSchedule,
      resetTime: queueResetTime,
      lastResetAt: lastResetAt,
    );
    if (!shouldReset) return false;

    nextQueueNumber = queueStartNumber;
    _lastQueueResetMs = effectiveNow.millisecondsSinceEpoch;
    final nextVal = nextQueueNumber;
    final resetMs = _lastQueueResetMs!;
    notifyListeners();
    _enqueueWrite(
      (repos) => repos.settings.setValues({
        'nextQueueNumber': nextVal,
        'lastQueueResetAt': resetMs,
      }),
    );
    return true;
  }

  TransactionRecord addTransaction({
    required int paid,
    required String method,
    required String note,
    required bool printNote,
    required String customer,
    String? manualInvoice,
    DateTime? createdAt,
    PricingBreakdown? pricing,
  }) {
    final now = createdAt ?? DateTime.now();
    int? assignedQueue;
    int? nextQueueToPersist;
    int? resetAtToPersist;
    if (queueEnabled) {
      resetQueueIfNeeded(now);
      assignedQueue = nextQueueNumber;
      nextQueueNumber = assignedQueue + 1;
      _lastQueueResetMs = now.millisecondsSinceEpoch;
      nextQueueToPersist = nextQueueNumber;
      resetAtToPersist = _lastQueueResetMs;
    }
    final cartItems = _cart.map((item) => item.copy()).toList(growable: false);
    final computedCost =
        pricing?.totalCost ??
        cartItems.fold<int>(0, (sum, item) => sum + item.totalCost);
    final computedTotal =
        pricing?.grandTotal ??
        cartItems.fold<int>(0, (sum, item) => sum + item.subtotal);
    final record = TransactionRecord(
      id: newId(),
      invoice: generateInvoiceNumber(
        date: now,
        manual: manualInvoice,
        prefix: 'IN',
      ),
      items: cartItems,
      paid: paid,
      method: method,
      createdAt: now,
      note: note,
      customer: customer,
      printNote: printNote,
      status: paid >= computedTotal ? 'LUNAS' : 'BELUM LUNAS',
      subtotalAmount: pricing?.subtotal,
      discountAmount: pricing?.discountAmount ?? 0,
      shippingFee: pricing?.shippingFee ?? 0,
      serviceFee: pricing?.serviceFee ?? 0,
      taxAmount: pricing?.taxAmount ?? 0,
      taxInclusive: pricing?.taxInclusive ?? false,
      countTaxAsIncome: pricing?.countTaxAsIncome ?? countTaxAsIncome,
      totalCostAmount: computedCost,
      totalAmount: pricing?.grandTotal,
      queueNumber: assignedQueue,
    );
    _transactions.insert(0, record);
    // Potong stok lokal untuk produk ber-trackStock; ledger SQLite (SALE)
    // dicatat oleh TransactionRepository.create(adjustStock: true).
    for (final item in cartItems) {
      _applyLocalStockDelta(
        item.product.id,
        -item.qty,
        variantId: item.variant?.id,
      );
    }
    if (paid > 0) {
      _paymentsByTransaction[record.id] = [
        TransactionPayment(
          id: newId(),
          transactionId: record.id,
          amount: paid,
          method: record.method,
          note: 'Pembayaran awal',
          paidAt: now,
        ),
      ];
    }
    _cart.clear();
    _cartNote = '';
    _cartCustomer = 'Tidak ada';
    notifyListeners();
    final itemDiscounts = pricing?.itemDiscounts;
    final persistedRecord = record.copy();
    _enqueueWrite(
      (repos) => repos.transactions.create(
        persistedRecord,
        type: persistedRecord.type,
        subtotal: pricing?.subtotal,
        discountAmount: pricing?.discountAmount,
        shippingFee: pricing?.shippingFee,
        serviceFee: pricing?.serviceFee,
        taxAmount: pricing?.taxAmount,
        total: pricing?.grandTotal,
        taxInclusive: pricing?.taxInclusive,
        totalCost: computedCost,
        queueNumber: assignedQueue,
        itemDiscounts: itemDiscounts,
        adjustStock: true,
      ),
    );
    if (nextQueueToPersist != null && resetAtToPersist != null) {
      final qNext = nextQueueToPersist;
      final qResetAt = resetAtToPersist;
      _enqueueWrite(
        (repos) => repos.settings.setValues({
          'nextQueueNumber': qNext,
          'lastQueueResetAt': qResetAt,
        }),
      );
    }
    _persistCurrentCart();
    return record;
  }

  /// Mencatat pengeluaran (`EXPENSE`) atau pendapatan (`INCOME`) manual tanpa
  /// daftar produk. Tersimpan ke tabel `transactions` dengan `total = amount`.
  TransactionRecord addManualTransaction({
    required String type,
    required int amount,
    String note = '',
    DateTime? createdAt,
  }) {
    if (amount <= 0) {
      throw ArgumentError.value(amount, 'amount', 'Nominal harus lebih dari 0');
    }
    final normalizedType = type == 'EXPENSE' ? 'EXPENSE' : 'INCOME';
    final now = createdAt ?? DateTime.now();
    final record = TransactionRecord(
      id: newId(),
      invoice: generateInvoiceNumber(
        date: now,
        manual: null,
        prefix: normalizedType == 'EXPENSE' ? 'EX' : 'IN',
      ),
      items: const [],
      paid: amount,
      method: 'Manual',
      createdAt: now,
      note: note.trim(),
      customer: 'Tidak ada',
      printNote: false,
      status: 'LUNAS',
      type: normalizedType,
      totalAmount: amount,
    );
    _transactions.insert(0, record);
    _paymentsByTransaction[record.id] = [
      TransactionPayment(
        id: newId(),
        transactionId: record.id,
        amount: amount,
        method: record.method,
        note: 'Pembayaran awal',
        paidAt: now,
      ),
    ];
    notifyListeners();
    final persistedRecord = record.copy();
    _enqueueWrite(
      (repos) => repos.transactions.create(persistedRecord, adjustStock: false),
    );
    return record;
  }

  void cancelTransaction(String id) {
    final trx = transactionById(id);
    if (trx == null || trx.isCancelled) return;
    trx.status = 'DIBATALKAN';
    // Toggle "Pembatalan transaksi mengisi kembali stok" menentukan apakah
    // stok dikembalikan (dan ledger CANCEL_RESTOCK dicatat).
    final shouldRestock = cancelFillsNote;
    if (shouldRestock) {
      for (final item in trx.items) {
        _applyLocalStockDelta(
          item.product.id,
          item.qty,
          variantId: item.variant?.id,
        );
      }
    }
    notifyListeners();
    _enqueueWrite(
      (repos) => repos.transactions.cancel(id, restock: shouldRestock),
    );
  }

  void updateTransactionNote(String id, String note) {
    final trx = transactionById(id);
    if (trx == null) return;
    trx.note = note;
    notifyListeners();
    _enqueueWrite((repos) => repos.transactions.updateNote(id, note));
  }

  /// Mencatat pelunasan/cicilan transaksi [transactionId] dan menyimpannya
  /// sebagai baris baru di tabel `transaction_payments`.
  TransactionPayment? addTransactionPayment(
    String transactionId, {
    required int amount,
    required String method,
    String note = '',
  }) {
    final trx = transactionById(transactionId);
    if (trx == null || trx.isCancelled || trx.isPaidOff || amount <= 0) {
      return null;
    }
    final trimmedMethod = method.trim().isEmpty ? trx.method : method.trim();
    final now = DateTime.now();
    final payment = TransactionPayment(
      id: newId(),
      transactionId: transactionId,
      amount: amount,
      method: trimmedMethod,
      note: note.trim(),
      paidAt: now,
    );
    _paymentsByTransaction.putIfAbsent(transactionId, () => []).add(payment);
    trx.paid += amount;
    trx.status = trx.isPaidOff ? 'LUNAS' : 'BELUM LUNAS';
    notifyListeners();
    _enqueueWrite(
      (repos) => repos.transactions.addPayment(
        transactionId: transactionId,
        amount: amount,
        method: trimmedMethod,
        note: payment.note,
      ),
    );
    return payment;
  }

  // ---------------------------------------------------------------------------
  // Settings & misc UI state
  // ---------------------------------------------------------------------------
  bool useDecimal = false;
  bool scanSound = true;
  bool hideCancelled = true;
  bool cancelFillsNote = true;
  bool autoBackup = true;
  bool queueEnabled = false;
  String currency = 'IDR';
  String themeName = 'Sistem';
  String sortOrder = 'Produk baru di atas';
  DateTime lastBackup = DateTime(2026, 7, 16, 8, 44, 4);
  final String backupEmail = 'no5335vil@gmail.com';

  // Struk settings
  String receiptTextSize = 'Normal';
  bool receiptCompactMode = false;
  bool receiptPrintCustomerName = false;
  bool receiptPrintCustomerPhone = false;
  bool receiptPrintCustomerAddress = false;
  String receiptStoreName = '';
  String receiptStoreLogoKey = '';
  String receiptStoreAddress1 = '';
  String receiptStoreAddress2 = '';
  String receiptStorePhone = '';
  String receiptFooterNote = '';
  String receiptFooterAlign = 'Tengah';
  String receiptInvoiceStyle = 'Teks';
  String receiptSignature = 'Kosong';
  bool receiptShowPrintDate = true;
  bool receiptShowTotalItems = false;

  // Perhitungan Biaya settings
  int shippingFee = 0;
  bool includeShippingInTax = false;
  int serviceFeePercent = 5;
  bool includeServiceInTax = true;
  int taxPercent = 10;
  String taxName = 'Pajak';
  bool countTaxAsIncome = false;
  bool taxInclusive = false;

  // Nomor Antrian settings
  int nextQueueNumber = 1;
  String queueResetSchedule = 'Harian';
  int queueStartNumber = 1;
  String queueResetTime = '05.00';

  // Nomor Invoice settings
  String invoiceType = 'Bawaan';

  Map<String, Object> _settingsSnapshot() => {
    'currency': currency,
    'useDecimal': useDecimal,
    'themeName': themeName,
    'sortOrder': sortOrder,
    'scanSound': scanSound,
    'hideCancelled': hideCancelled,
    'cancelFillsNote': cancelFillsNote,
    'autoBackup': autoBackup,
    'queueEnabled': queueEnabled,
    'nextQueueNumber': nextQueueNumber,
    'queueResetSchedule': queueResetSchedule,
    'queueStartNumber': queueStartNumber,
    'queueResetTime': queueResetTime,
    'invoiceType': invoiceType,
    'shippingFee': shippingFee,
    'includeShippingInTax': includeShippingInTax,
    'serviceFeePercent': serviceFeePercent,
    'includeServiceInTax': includeServiceInTax,
    'taxPercent': taxPercent,
    'taxName': taxName,
    'countTaxAsIncome': countTaxAsIncome,
    'taxInclusive': taxInclusive,
    'receiptTextSize': receiptTextSize,
    'receiptCompactMode': receiptCompactMode,
    'receiptPrintCustomerName': receiptPrintCustomerName,
    'receiptPrintCustomerPhone': receiptPrintCustomerPhone,
    'receiptPrintCustomerAddress': receiptPrintCustomerAddress,
    'receiptStoreName': receiptStoreName,
    'receiptStoreLogoKey': receiptStoreLogoKey,
    'receiptStoreAddress1': receiptStoreAddress1,
    'receiptStoreAddress2': receiptStoreAddress2,
    'receiptStorePhone': receiptStorePhone,
    'receiptFooterNote': receiptFooterNote,
    'receiptFooterAlign': receiptFooterAlign,
    'receiptInvoiceStyle': receiptInvoiceStyle,
    'receiptSignature': receiptSignature,
    'receiptShowPrintDate': receiptShowPrintDate,
    'receiptShowTotalItems': receiptShowTotalItems,
    'lastBackup': lastBackup.millisecondsSinceEpoch,
    'lastQueueResetAt': _lastQueueResetMs ?? 0,
  };

  void _applySettings(Map<String, String> values) {
    bool readBool(String key, bool fallback) {
      final raw = values[key];
      if (raw == 'true' || raw == '1') return true;
      if (raw == 'false' || raw == '0') return false;
      return fallback;
    }

    int readInt(String key, int fallback) {
      final raw = values[key];
      if (raw == null) return fallback;
      return int.tryParse(raw) ?? fallback;
    }

    String readString(String key, String fallback) {
      return values[key] ?? fallback;
    }

    currency = readString('currency', currency);
    useDecimal = readBool('useDecimal', useDecimal);
    themeName = readString('themeName', themeName);
    sortOrder = readString('sortOrder', sortOrder);
    scanSound = readBool('scanSound', scanSound);
    hideCancelled = readBool('hideCancelled', hideCancelled);
    cancelFillsNote = readBool('cancelFillsNote', cancelFillsNote);
    autoBackup = readBool('autoBackup', autoBackup);
    queueEnabled = readBool('queueEnabled', queueEnabled);
    nextQueueNumber = readInt('nextQueueNumber', nextQueueNumber);
    queueResetSchedule = readString('queueResetSchedule', queueResetSchedule);
    queueStartNumber = readInt('queueStartNumber', queueStartNumber);
    queueResetTime = readString('queueResetTime', queueResetTime);
    invoiceType = readString('invoiceType', invoiceType);
    shippingFee = readInt('shippingFee', shippingFee);
    includeShippingInTax = readBool(
      'includeShippingInTax',
      includeShippingInTax,
    );
    serviceFeePercent = readInt('serviceFeePercent', serviceFeePercent);
    includeServiceInTax = readBool('includeServiceInTax', includeServiceInTax);
    taxPercent = readInt('taxPercent', taxPercent);
    taxName = readString('taxName', taxName);
    countTaxAsIncome = readBool('countTaxAsIncome', countTaxAsIncome);
    taxInclusive = readBool('taxInclusive', taxInclusive);
    receiptTextSize = readString('receiptTextSize', receiptTextSize);
    receiptCompactMode = readBool('receiptCompactMode', receiptCompactMode);
    receiptPrintCustomerName = readBool(
      'receiptPrintCustomerName',
      receiptPrintCustomerName,
    );
    receiptPrintCustomerPhone = readBool(
      'receiptPrintCustomerPhone',
      receiptPrintCustomerPhone,
    );
    receiptPrintCustomerAddress = readBool(
      'receiptPrintCustomerAddress',
      receiptPrintCustomerAddress,
    );
    receiptStoreName = readString('receiptStoreName', receiptStoreName);
    receiptStoreLogoKey = readString(
      'receiptStoreLogoKey',
      receiptStoreLogoKey,
    );
    receiptStoreAddress1 = readString(
      'receiptStoreAddress1',
      receiptStoreAddress1,
    );
    receiptStoreAddress2 = readString(
      'receiptStoreAddress2',
      receiptStoreAddress2,
    );
    receiptStorePhone = readString('receiptStorePhone', receiptStorePhone);
    receiptFooterNote = readString('receiptFooterNote', receiptFooterNote);
    receiptFooterAlign = readString('receiptFooterAlign', receiptFooterAlign);
    receiptInvoiceStyle = readString(
      'receiptInvoiceStyle',
      receiptInvoiceStyle,
    );
    receiptSignature = readString('receiptSignature', receiptSignature);
    receiptShowPrintDate = readBool(
      'receiptShowPrintDate',
      receiptShowPrintDate,
    );
    receiptShowTotalItems = readBool(
      'receiptShowTotalItems',
      receiptShowTotalItems,
    );

    final backupMs = readInt('lastBackup', -1);
    if (backupMs > 0) {
      lastBackup = DateTime.fromMillisecondsSinceEpoch(backupMs);
    }
    final resetMs = readInt('lastQueueResetAt', 0);
    _lastQueueResetMs = resetMs > 0 ? resetMs : null;
  }

  // ---------------------------------------------------------------------------
  // Customers (Pelanggan)
  // ---------------------------------------------------------------------------
  final List<Customer> _customers = [];

  UnmodifiableListView<Customer> get customers =>
      UnmodifiableListView(_customers);

  void addCustomer(Customer customer) {
    _customers.add(customer);
    notifyListeners();
    _enqueueWrite((repos) => repos.customers.upsert(customer));
  }

  void addCustomers(Iterable<Customer> items) {
    final list = items.toList(growable: false);
    if (list.isEmpty) return;
    _customers.addAll(list);
    notifyListeners();
    _enqueueWrite(
      (repos) => repos.customers.upsertBatch(list, recordOutbox: true),
    );
  }

  void updateCustomer(Customer updated) {
    final index = _customers.indexWhere((item) => item.id == updated.id);
    if (index == -1) return;
    _customers[index] = updated;
    notifyListeners();
    _enqueueWrite((repos) => repos.customers.upsert(updated));
  }

  void removeCustomer(String id) {
    _customers.removeWhere((item) => item.id == id);
    notifyListeners();
    _enqueueWrite((repos) => repos.customers.softDelete(id));
  }

  // ---------------------------------------------------------------------------
  // Discounts (Diskon)
  // ---------------------------------------------------------------------------
  final List<DiscountItem> _discounts = [];

  UnmodifiableListView<DiscountItem> get discounts =>
      UnmodifiableListView(_discounts);

  void addDiscount(DiscountItem discount) {
    _discounts.add(discount);
    notifyListeners();
    _enqueueWrite((repos) => repos.discounts.upsert(discount));
  }

  void updateDiscount(DiscountItem updated) {
    final index = _discounts.indexWhere((item) => item.id == updated.id);
    if (index == -1) return;
    _discounts[index] = updated;
    notifyListeners();
    _enqueueWrite((repos) => repos.discounts.upsert(updated));
  }

  void removeDiscount(String id) {
    _discounts.removeWhere((item) => item.id == id);
    notifyListeners();
    _enqueueWrite((repos) => repos.discounts.softDelete(id));
  }

  // ---------------------------------------------------------------------------
  // Payment methods (Jenis Pembayaran)
  // ---------------------------------------------------------------------------
  final List<PaymentMethodItem> _paymentMethodItems = [];

  UnmodifiableListView<String> get paymentMethods =>
      UnmodifiableListView(_paymentMethodItems.map((m) => m.name));

  void addPaymentMethod(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    if (_paymentMethodItems.any(
      (m) => m.name.toLowerCase() == trimmed.toLowerCase(),
    )) {
      return;
    }
    final item = PaymentMethodItem(id: newId(), name: trimmed);
    _paymentMethodItems.add(item);
    notifyListeners();
    _enqueueWrite((repos) => repos.paymentMethods.upsert(item));
  }

  void removePaymentMethod(String name) {
    final index = _paymentMethodItems.indexWhere((m) => m.name == name);
    if (index == -1) return;
    final item = _paymentMethodItems[index];
    if (item.isDefault || item.name.trim().toLowerCase() == 'cash') return;
    _paymentMethodItems.removeAt(index);
    notifyListeners();
    _enqueueWrite((repos) => repos.paymentMethods.softDelete(item.id));
  }

  void setSetting(VoidCallback update) {
    final before = _settingsSnapshot();
    update();
    final after = _settingsSnapshot();
    final diff = <String, Object>{};
    for (final entry in after.entries) {
      if (before[entry.key] != entry.value) {
        diff[entry.key] = entry.value;
      }
    }
    notifyListeners();
    if (diff.isNotEmpty) {
      _enqueueWrite((repos) => repos.settings.setValues(diff));
    }
  }
}

/// Makes [EcoState] available to the widget tree and rebuilds dependants when
/// it notifies.
class EcoScope extends InheritedNotifier<EcoState> {
  const EcoScope({super.key, required EcoState state, required super.child})
    : super(notifier: state);

  static EcoState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<EcoScope>();
    assert(scope != null, 'EcoScope not found in widget tree');
    return scope!.notifier!;
  }

  static EcoState read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<EcoScope>();
    assert(scope != null, 'EcoScope not found in widget tree');
    return scope!.notifier!;
  }
}
