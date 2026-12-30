import 'package:flutter/material.dart';

import '../../models.dart';
import '../../theme.dart';
import '../repositories/repositories.dart';

/// Idempotent one-time seeder for initial SQLite defaults and optional demo data.
class DatabaseSeeder {
  DatabaseSeeder._();

  static const String initializedKey = 'db_initialized_v1';

  static const List<UnitItem> defaultUnits = [
    UnitItem(id: 'u-pcs', name: 'pcs', isFraction: false),
    UnitItem(id: 'u-dus', name: 'dus', isFraction: false),
    UnitItem(id: 'u-mg', name: 'mg', isFraction: true),
    UnitItem(id: 'u-g', name: 'g', isFraction: true),
    UnitItem(id: 'u-kg', name: 'kg', isFraction: true),
    UnitItem(id: 'u-oz', name: 'oz', isFraction: true),
    UnitItem(id: 'u-lb', name: 'lb', isFraction: true),
    UnitItem(id: 'u-ml', name: 'mL', isFraction: true),
    UnitItem(id: 'u-l', name: 'L', isFraction: true),
    UnitItem(id: 'u-qt', name: 'qt', isFraction: true),
    UnitItem(id: 'u-gal', name: 'gal', isFraction: true),
  ];

  static const List<PaymentMethodItem> defaultPaymentMethods = [
    PaymentMethodItem(id: 'pm-cash', name: 'Cash', isDefault: true),
    PaymentMethodItem(id: 'pm-qris', name: 'QRIS'),
    PaymentMethodItem(id: 'pm-transfer', name: 'Transfer Bank'),
    PaymentMethodItem(id: 'pm-debit', name: 'Kartu Debit'),
  ];

  static const List<CategoryItem> demoCategories = [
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
    CategoryItem(id: 'c15', name: 'Batangan/Satuan', color: Color(0xFF5A6EE8)),
    CategoryItem(id: 'c16', name: 'mie', color: EcoColors.teal),
    CategoryItem(id: 'c17', name: 'Minuman', color: EcoColors.chipBlue),
    CategoryItem(id: 'c18', name: 'Rokok', color: Color(0xFFE28B3C)),
  ];

  static const List<Product> demoProducts = [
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
  ];

  static const Map<String, Object> defaultSettings = {
    'currency': 'IDR',
    'useDecimal': false,
    'themeName': 'Sistem',
    'sortOrder': 'Produk baru di atas',
    'scanSound': true,
    'hideCancelled': true,
    'cancelFillsNote': true,
    'autoBackup': true,
    'queueEnabled': false,
    'nextQueueNumber': 1,
    'queueResetSchedule': 'Harian',
    'queueStartNumber': 1,
    'queueResetTime': '05.00',
    'invoiceType': 'Bawaan',
    'shippingFee': 0,
    'includeShippingInTax': false,
    'serviceFeePercent': 5,
    'includeServiceInTax': true,
    'taxPercent': 10,
    'taxName': 'Pajak',
    'countTaxAsIncome': false,
    'taxInclusive': false,
    'receiptTextSize': 'Normal',
    'receiptCompactMode': false,
    'receiptPrintCustomerName': false,
    'receiptPrintCustomerPhone': false,
    'receiptPrintCustomerAddress': false,
    'receiptStoreName': '',
    'receiptStoreAddress1': '',
    'receiptStoreAddress2': '',
    'receiptStorePhone': '',
    'receiptFooterNote': '',
    'receiptFooterAlign': 'Tengah',
    'receiptInvoiceStyle': 'Teks',
    'receiptSignature': 'Kosong',
    'receiptShowPrintDate': true,
    'receiptShowTotalItems': false,
  };

  /// Seeds default settings, units, payment methods (and optional demo
  /// categories/products) only once when the database is empty.
  ///
  /// Returns `true` when seeding ran, or `false` if skipped.
  static Future<bool> seedIfEmpty(
    EcoRepositories repos, {
    bool seedDemoData = true,
  }) async {
    final alreadyInitialized =
        await repos.settings.getString(initializedKey) == 'true';
    if (alreadyInitialized) return false;

    // Defensive check so existing user data is never overwritten even if the
    // sentinel key was missing.
    if (await repos.products.count() > 0) {
      await repos.settings.setValue(
        initializedKey,
        'true',
        recordOutbox: false,
      );
      return false;
    }

    await repos.units.upsertBatch(defaultUnits, recordOutbox: false);
    await repos.paymentMethods.upsertBatch(
      defaultPaymentMethods,
      recordOutbox: false,
    );
    await repos.settings.setValues(defaultSettings, recordOutbox: false);

    if (seedDemoData) {
      await repos.categories.upsertBatch(demoCategories, recordOutbox: false);
      await repos.products.upsertBatch(
        demoProducts,
        autoCreateCategoriesAndUnits: false,
        recordOutbox: false,
      );
    }

    await repos.settings.setValue(initializedKey, 'true', recordOutbox: false);
    return true;
  }
}
