import 'dart:collection';

import 'package:flutter/material.dart';

import 'models.dart';
import 'theme.dart';
import 'utils/format.dart';

/// Global app state for the UI demo. No backend / local database is used;
/// everything lives in memory so the navigation flow stays simple.
class EcoState extends ChangeNotifier {
  EcoState() {
    _seedCategories();
    _seedProducts();
  }

  // ---------------------------------------------------------------------------
  // Categories
  // ---------------------------------------------------------------------------
  final List<CategoryItem> _categoryItems = [];

  void _seedCategories() {
    _categoryItems.addAll(const [
      CategoryItem(id: 'c1', name: 'Geligab60 Ml', color: Color(0xFFD62B2B)),
      CategoryItem(id: 'c2', name: 'Eceran', color: Color(0xFF9C51E0)),
      CategoryItem(id: 'c3', name: 'Permin', color: Color(0xFFE9B949)),
      CategoryItem(id: 'c4', name: 'Kosmetik', color: Color(0xFFF05E9B)),
      CategoryItem(id: 'c5', name: 'Kardus', color: Color(0xFF1B8A4E)),
      CategoryItem(id: 'c6', name: 'Jregem', color: Color(0xFF17A2F5)),
      CategoryItem(id: 'c7', name: 'Minyak', color: Color(0xFF5D2EC2)),
      CategoryItem(id: 'c8', name: 'Bijian', color: Color(0xFFD946D6)),
      CategoryItem(id: 'c9', name: 'Rencengan', color: Color(0xFF8C6239)),
      CategoryItem(id: 'c10', name: 'Sampo', color: Color(0xFF3E9AB2)),
      CategoryItem(id: 'c11', name: 'Obat Obatan', color: Color(0xFF832263)),
      CategoryItem(id: 'c12', name: 'Seperempat', color: Color(0xFF5A5397)),
      CategoryItem(id: 'c13', name: 'Tengahan', color: Color(0xFFF57C2A)),
      CategoryItem(id: 'c14', name: 'Kiloan', color: Color(0xFF00B893)),
      CategoryItem(
        id: 'c15',
        name: 'Batangan/Satuan',
        color: Color(0xFF5A6EE8),
      ),
      CategoryItem(id: 'c16', name: 'mie', color: EcoColors.teal),
      CategoryItem(id: 'c17', name: 'Minuman', color: EcoColors.chipBlue),
      CategoryItem(id: 'c18', name: 'Rokok', color: Color(0xFFE28B3C)),
    ]);
  }

  UnmodifiableListView<CategoryItem> get categoryItems =>
      UnmodifiableListView(_categoryItems);

  Color colorForCategory(String name) {
    for (final cat in _categoryItems) {
      if (cat.name == name) return cat.color;
    }
    return EcoColors.chipGray;
  }

  void addCategory(String name, Color color) {
    final id = 'c-${DateTime.now().microsecondsSinceEpoch}';
    _categoryItems.add(CategoryItem(id: id, name: name, color: color));
    notifyListeners();
  }

  void updateCategory(String id, String name, Color color) {
    final index = _categoryItems.indexWhere((item) => item.id == id);
    if (index == -1) return;
    _categoryItems[index] =
        _categoryItems[index].copyWith(name: name, color: color);
    notifyListeners();
  }

  void removeCategory(String id) {
    _categoryItems.removeWhere((item) => item.id == id);
    notifyListeners();
  }

  void reorderCategories(int oldIndex, int newIndex) {
    final item = _categoryItems.removeAt(oldIndex);
    _categoryItems.insert(newIndex, item);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Catalogue
  // ---------------------------------------------------------------------------
  final List<Product> _products = [];

  void _seedProducts() {
    _products.addAll(const [
      Product(
        id: 'p1',
        name: '1 Ds ABC Botol 200',
        sku: 'ID007',
        category: 'Tanpa Kategori',
        price: 73000,
      ),
      Product(
        id: 'p2',
        name: '1 Ds Aqua vit 240 ml',
        sku: 'ID027',
        category: 'Tanpa Kategori',
        price: 27000,
      ),
      Product(
        id: 'p3',
        name: '1 Ds Aquviva 700 ml',
        sku: 'ID008',
        category: 'Minuman',
        price: 22500,
      ),
      Product(
        id: 'p4',
        name: '1 Ds cocona 2000',
        sku: 'ID028',
        category: 'Tanpa Kategori',
        price: 33000,
      ),
      Product(
        id: 'p5',
        name: '1 Ds Indomie Goreng',
        sku: 'ID009',
        category: 'mie',
        price: 114000,
        unit: 'dus',
      ),
      Product(
        id: 'p6',
        name: '1 Ds Indomie Soto',
        sku: 'ID010',
        category: 'mie',
        price: 108000,
      ),
      Product(
        id: 'p7',
        name: '1 Ds mama lemon 1000',
        sku: 'ID012',
        category: 'Tanpa Kategori',
        price: 62000,
      ),
      Product(
        id: 'p8',
        name: '1 Ds Montis 50 Fly',
        sku: 'ID013',
        category: 'Tanpa Kategori',
        price: 52000,
      ),
      Product(
        id: 'p9',
        name: 'Meris Xl Isi 8',
        sku: 'ID014',
        category: 'Tanpa Kategori',
        price: 16000,
        unit: 'pcs',
        stock: -1,
        trackStock: true,
      ),
      Product(
        id: 'p10',
        name: '2 Tang Isi',
        sku: 'ID015',
        category: 'Tanpa Kategori',
        price: 16000,
        unit: 'pcs',
        stock: 0,
        trackStock: false,
      ),
    ]);
  }

  UnmodifiableListView<Product> get products => UnmodifiableListView(_products);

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
    _products.add(product);
    notifyListeners();
  }

  void updateProduct(Product updated) {
    final index = _products.indexWhere((item) => item.id == updated.id);
    if (index == -1) return;
    _products[index] = updated;
    notifyListeners();
  }

  void deleteProduct(String id) {
    _products.removeWhere((item) => item.id == id);
    _cart.removeWhere((item) => item.product.id == id);
    notifyListeners();
  }

  void updateProductStock(String id, int stock) {
    final index = _products.indexWhere((item) => item.id == id);
    if (index == -1) return;
    _products[index] = _products[index].copyWith(stock: stock);
    notifyListeners();
  }

  List<String> get categories => const ['Semua', 'mie', 'Minuman', 'Rokok'];

  List<String> get availableUnits => const [
        'pcs',
        'dus',
        'mg',
        'g',
        'kg',
        'oz',
        'lb',
        'mL',
        'L',
        'qt',
        'gal',
      ];

  // ---------------------------------------------------------------------------
  // Cart
  // ---------------------------------------------------------------------------
  final List<CartItem> _cart = [];

  UnmodifiableListView<CartItem> get cart => UnmodifiableListView(_cart);

  bool get hasCartItems => _cart.isNotEmpty;

  int get cartCount => _cart.fold<int>(0, (sum, item) => sum + item.qty);

  int get cartTotal => _cart.fold<int>(0, (sum, item) => sum + item.subtotal);

  int cartQtyFor(String productId) {
    for (final item in _cart) {
      if (item.product.id == productId) return item.qty;
    }
    return 0;
  }

  void addToCart(Product product) {
    for (final item in _cart) {
      if (item.product.id == product.id) {
        item.qty++;
        notifyListeners();
        return;
      }
    }
    _cart.add(CartItem(product: product));
    notifyListeners();
  }

  void decrementFromCart(String productId) {
    final index = _cart.indexWhere((item) => item.product.id == productId);
    if (index == -1) return;
    if (_cart[index].qty > 1) {
      _cart[index].qty--;
    } else {
      _cart.removeAt(index);
    }
    notifyListeners();
  }

  void setCartQty(String productId, int qty) {
    final index = _cart.indexWhere((item) => item.product.id == productId);
    if (index == -1) return;
    if (qty <= 0) {
      _cart.removeAt(index);
    } else {
      _cart[index].qty = qty;
    }
    notifyListeners();
  }

  void removeFromCart(String productId) {
    _cart.removeWhere((item) => item.product.id == productId);
    notifyListeners();
  }

  void clearCart() {
    if (_cart.isEmpty) return;
    _cart.clear();
    notifyListeners();
  }

  /// Used by "Pesan Ulang" on a transaction detail screen.
  void fillCartFromItems(List<CartItem> items) {
    _cart
      ..clear()
      ..addAll(items.map((item) => item.copy()));
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Transactions
  // ---------------------------------------------------------------------------
  final List<TransactionRecord> _transactions = [];
  int _invoiceCounter = 0;

  UnmodifiableListView<TransactionRecord> get transactions =>
      UnmodifiableListView(_transactions);

  TransactionRecord? transactionById(String id) {
    for (final trx in _transactions) {
      if (trx.id == id) return trx;
    }
    return null;
  }

  static const List<String> _invoiceSuffixes = ['DPE', 'KLA', 'MRA', 'NBS', 'RTA'];

  String _nextInvoice(DateTime date, String? manual) {
    final trimmed = manual?.trim() ?? '';
    if (trimmed.isNotEmpty) return trimmed;
    final suffix = _invoiceSuffixes[_invoiceCounter % _invoiceSuffixes.length];
    _invoiceCounter++;
    return 'IN/${compactDate(date)}/TXK-$suffix';
  }

  TransactionRecord addTransaction({
    required int paid,
    required String method,
    required String note,
    required bool printNote,
    required String customer,
    String? manualInvoice,
    DateTime? createdAt,
  }) {
    final now = createdAt ?? DateTime.now();
    final record = TransactionRecord(
      id: 'trx-${_transactions.length + 1}-${now.microsecondsSinceEpoch}',
      invoice: _nextInvoice(now, manualInvoice),
      items: _cart.map((item) => item.copy()).toList(growable: false),
      paid: paid,
      method: method,
      createdAt: now,
      note: note,
      customer: customer,
      printNote: printNote,
    );
    _transactions.insert(0, record);
    _cart.clear();
    notifyListeners();
    return record;
  }

  void cancelTransaction(String id) {
    final trx = transactionById(id);
    if (trx == null || trx.isCancelled) return;
    trx.status = 'DIBATALKAN';
    notifyListeners();
  }

  void updateTransactionNote(String id, String note) {
    final trx = transactionById(id);
    if (trx == null) return;
    trx.note = note;
    notifyListeners();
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

  // ---------------------------------------------------------------------------
  // Customers (Pelanggan)
  // ---------------------------------------------------------------------------
  final List<Customer> _customers = [];

  UnmodifiableListView<Customer> get customers =>
      UnmodifiableListView(_customers);

  void addCustomer(Customer customer) {
    _customers.add(customer);
    notifyListeners();
  }

  void addCustomers(Iterable<Customer> items) {
    _customers.addAll(items);
    notifyListeners();
  }

  void updateCustomer(Customer updated) {
    final index = _customers.indexWhere((item) => item.id == updated.id);
    if (index == -1) return;
    _customers[index] = updated;
    notifyListeners();
  }

  void removeCustomer(String id) {
    _customers.removeWhere((item) => item.id == id);
    notifyListeners();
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
  }

  void updateDiscount(DiscountItem updated) {
    final index = _discounts.indexWhere((item) => item.id == updated.id);
    if (index == -1) return;
    _discounts[index] = updated;
    notifyListeners();
  }

  void removeDiscount(String id) {
    _discounts.removeWhere((item) => item.id == id);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Payment methods (Jenis Pembayaran)
  // ---------------------------------------------------------------------------
  final List<String> _paymentMethods = [
    'Cash',
    'QRIS',
    'Transfer Bank',
    'Kartu Debit',
  ];

  UnmodifiableListView<String> get paymentMethods =>
      UnmodifiableListView(_paymentMethods);

  void addPaymentMethod(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    if (_paymentMethods.any((m) => m.toLowerCase() == trimmed.toLowerCase())) {
      return;
    }
    _paymentMethods.add(trimmed);
    notifyListeners();
  }

  void removePaymentMethod(String name) {
    if (name == 'Cash') return;
    _paymentMethods.remove(name);
    notifyListeners();
  }

  void setSetting(VoidCallback update) {
    update();
    notifyListeners();
  }
}

/// Makes [EcoState] available to the widget tree and rebuilds dependants when
/// it notifies.
class EcoScope extends InheritedNotifier<EcoState> {
  const EcoScope({
    super.key,
    required EcoState state,
    required super.child,
  }) : super(notifier: state);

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
