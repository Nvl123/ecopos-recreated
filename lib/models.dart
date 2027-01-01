import 'package:flutter/material.dart';

// Domain models used by the UI demo.

class CategoryItem {
  const CategoryItem({
    required this.id,
    required this.name,
    required this.color,
  });

  final String id;
  final String name;
  final Color color;

  CategoryItem copyWith({String? id, String? name, Color? color}) {
    return CategoryItem(
      id: id ?? this.id,
      name: name ?? this.name,
      color: color ?? this.color,
    );
  }
}

class UnitItem {
  const UnitItem({
    required this.id,
    required this.name,
    this.isFraction = false,
  });

  final String id;
  final String name;
  final bool isFraction;

  String get description => isFraction ? 'Pecahan' : 'Nilai bulat';

  UnitItem copyWith({String? id, String? name, bool? isFraction}) {
    return UnitItem(
      id: id ?? this.id,
      name: name ?? this.name,
      isFraction: isFraction ?? this.isFraction,
    );
  }
}

class PaymentMethodItem {
  const PaymentMethodItem({
    required this.id,
    required this.name,
    this.isDefault = false,
  });

  final String id;
  final String name;
  final bool isDefault;
}

class ProductOption {
  const ProductOption({
    required this.id,
    required this.name,
    this.extraPrice = 0,
    this.title = 'Pilihan',
    this.costPrice = 0,
  });

  final String id;
  final String name;
  final int extraPrice;
  final String title;
  final int costPrice;
}

class Product {
  const Product({
    required this.id,
    required this.name,
    required this.sku,
    required this.category,
    required this.price,
    this.unit = 'pcs',
    this.stock = 1,
    this.warningLimit = 0,
    this.costPrice = 0,
    this.barcode = '',
    this.isFeatured = false,
    this.hasVariants = false,
    this.wholesaleEnabled = false,
    this.trackStock = false,
    this.imageKey,
    this.options = const [],
  });

  final String id;
  final String name;
  final String sku;
  final String category;
  final int price;
  final String unit;
  final int stock;
  final int warningLimit;
  final int costPrice;
  final String barcode;
  final bool isFeatured;
  final bool hasVariants;
  final bool wholesaleEnabled;
  final bool trackStock;
  final String? imageKey;
  final List<ProductOption> options;

  String get initials {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'P';
    final firstWord = trimmed.split(RegExp(r'\s+')).first;
    if (firstWord.length >= 2) {
      return firstWord.substring(0, 2).toUpperCase();
    }
    return firstWord.toUpperCase();
  }

  String get stockLabel => trackStock ? '$stock $unit' : 'Selalu Tersedia';

  Product copyWith({
    String? id,
    String? name,
    String? sku,
    String? category,
    int? price,
    String? unit,
    int? stock,
    int? warningLimit,
    int? costPrice,
    String? barcode,
    bool? isFeatured,
    bool? hasVariants,
    bool? wholesaleEnabled,
    bool? trackStock,
    String? imageKey,
    List<ProductOption>? options,
  }) {
    return Product(
      id: id ?? this.id,
      name: name ?? this.name,
      sku: sku ?? this.sku,
      category: category ?? this.category,
      price: price ?? this.price,
      unit: unit ?? this.unit,
      stock: stock ?? this.stock,
      warningLimit: warningLimit ?? this.warningLimit,
      costPrice: costPrice ?? this.costPrice,
      barcode: barcode ?? this.barcode,
      isFeatured: isFeatured ?? this.isFeatured,
      hasVariants: hasVariants ?? this.hasVariants,
      wholesaleEnabled: wholesaleEnabled ?? this.wholesaleEnabled,
      trackStock: trackStock ?? this.trackStock,
      imageKey: imageKey ?? this.imageKey,
      options: options ?? this.options,
    );
  }
}

class CartItem {
  CartItem({required this.product, this.qty = 1});

  final Product product;
  int qty;

  int get subtotal => product.price * qty;

  String get qtyLabel => '$qty ${product.unit}';

  CartItem copy() => CartItem(product: product, qty: qty);
}

class TransactionRecord {
  TransactionRecord({
    required this.id,
    required this.invoice,
    required this.items,
    required this.paid,
    required this.method,
    required this.createdAt,
    this.note = '',
    this.customer = 'Tidak ada',
    this.printNote = true,
    this.status = 'LUNAS',
    this.type = 'INCOME',
    this.totalAmount,
  });

  final String id;
  final String invoice;
  final List<CartItem> items;
  final int paid;
  final String method;
  final DateTime createdAt;
  String note;
  String customer;
  bool printNote;
  String status;

  /// `INCOME` untuk transaksi penjualan/pendapatan manual, `EXPENSE` untuk
  /// pengeluaran manual.
  final String type;

  /// Total tersimpan untuk transaksi manual yang tidak memiliki daftar item.
  /// Jika `null`, total dihitung dari [items].
  final int? totalAmount;

  bool get isExpense => type == 'EXPENSE';
  bool get isIncome => !isExpense;
  bool get isManual => items.isEmpty;

  int get total =>
      totalAmount ?? items.fold<int>(0, (sum, item) => sum + item.subtotal);
  int get cost => 0;
  int get profit => isExpense ? -total : total - cost;
  int get change => paid > total ? paid - total : 0;
  int get totalQty => items.fold<int>(0, (sum, item) => sum + item.qty);
  bool get isCancelled => status == 'DIBATALKAN';
  bool get isPaidOff => paid >= total;

  String get timeLabel {
    final h = createdAt.hour.toString().padLeft(2, '0');
    final m = createdAt.minute.toString().padLeft(2, '0');
    return '$h.$m';
  }
}

class Customer {
  const Customer({
    required this.id,
    required this.name,
    this.phone = '',
    this.barcode = '',
    this.email = '',
    this.address = '',
  });

  final String id;
  final String name;
  final String phone;
  final String barcode;
  final String email;
  final String address;

  Customer copyWith({
    String? id,
    String? name,
    String? phone,
    String? barcode,
    String? email,
    String? address,
  }) {
    return Customer(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      barcode: barcode ?? this.barcode,
      email: email ?? this.email,
      address: address ?? this.address,
    );
  }
}

class DiscountItem {
  const DiscountItem({
    required this.id,
    required this.name,
    this.promoCode = '',
    this.description = '',
    this.isPercent = false,
    this.value = 0,
    this.restrictToProducts = false,
    this.productIds = const [],
  });

  final String id;
  final String name;
  final String promoCode;
  final String description;
  final bool isPercent;
  final int value;
  final bool restrictToProducts;
  final List<String> productIds;

  DiscountItem copyWith({
    String? id,
    String? name,
    String? promoCode,
    String? description,
    bool? isPercent,
    int? value,
    bool? restrictToProducts,
    List<String>? productIds,
  }) {
    return DiscountItem(
      id: id ?? this.id,
      name: name ?? this.name,
      promoCode: promoCode ?? this.promoCode,
      description: description ?? this.description,
      isPercent: isPercent ?? this.isPercent,
      value: value ?? this.value,
      restrictToProducts: restrictToProducts ?? this.restrictToProducts,
      productIds: productIds ?? this.productIds,
    );
  }
}

class ActiveCartRecord {
  const ActiveCartRecord({
    required this.id,
    required this.items,
    this.label = '',
    this.customerId,
    this.customerName = 'Tidak ada',
    this.note = '',
    this.isDraft = false,
    required this.updatedAt,
  });

  final String id;
  final List<CartItem> items;
  final String label;
  final String? customerId;
  final String customerName;
  final String note;
  final bool isDraft;
  final DateTime updatedAt;

  int get itemCount => items.fold<int>(0, (sum, item) => sum + item.qty);
  int get total => items.fold<int>(0, (sum, item) => sum + item.subtotal);
}
