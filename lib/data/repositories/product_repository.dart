import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/material.dart';

import '../../models.dart';
import '../local/app_database.dart';
import 'repository_helpers.dart';

class ProductRepository {
  ProductRepository(this.db);

  final AppDatabase db;

  static const String defaultCategory = 'Tanpa Kategori';

  Future<Map<String, String>> _categoryNameById() async {
    final rows = await (db.select(
      db.categories,
    )..where((t) => t.deletedAt.isNull())).get();
    return {for (final r in rows) r.id: r.name};
  }

  Future<Map<String, List<ProductOption>>> _optionsByProductIds(
    List<String> productIds,
  ) async {
    if (productIds.isEmpty) return const {};
    final rows = await (db.select(
      db.productOptions,
    )..where((t) => t.productId.isIn(productIds) & t.deletedAt.isNull())).get();
    final map = <String, List<ProductOption>>{};
    for (final row in rows) {
      map
          .putIfAbsent(row.productId, () => [])
          .add(
            ProductOption(
              id: row.id,
              name: row.name,
              extraPrice: row.salesPrice.round(),
              title: row.title,
              costPrice: row.productCost.round(),
            ),
          );
    }
    return map;
  }

  Future<Map<String, List<ProductVariant>>> _variantsByProductIds(
    List<String> productIds,
  ) async {
    if (productIds.isEmpty) return const {};
    final rows =
        await (db.select(db.productVariants)
              ..where(
                (t) =>
                    t.parentProductId.isIn(productIds) & t.deletedAt.isNull(),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.name)]))
            .get();
    final map = <String, List<ProductVariant>>{};
    for (final row in rows) {
      map
          .putIfAbsent(row.parentProductId, () => [])
          .add(
            ProductVariant(
              id: row.id,
              name: row.name,
              sku: row.sku ?? '',
              barcode: row.barcode ?? '',
              price: row.salesPrice.round(),
              costPrice: row.productCost.round(),
              stock: row.stock,
              warningLimit: row.warningLimit.round(),
              unit: row.unit,
              trackStock: !row.unlimited,
              imageKey: row.imageKey,
            ),
          );
    }
    return map;
  }

  Future<Map<String, List<ProductWholesale>>> _wholesalesByProductIds(
    List<String> productIds,
  ) async {
    if (productIds.isEmpty) return const {};
    final rows =
        await (db.select(db.productWholesales)
              ..where(
                (t) => t.productId.isIn(productIds) & t.deletedAt.isNull(),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.minimumQty)]))
            .get();
    final map = <String, List<ProductWholesale>>{};
    for (final row in rows) {
      final pid = row.productId;
      if (pid == null) continue;
      map
          .putIfAbsent(pid, () => [])
          .add(
            ProductWholesale(
              id: row.id,
              minimumQty: row.minimumQty,
              price: row.salesPrice.round(),
              variantId: row.variantId,
            ),
          );
    }
    return map;
  }

  Product _toDomain(
    ProductRow row, {
    required Map<String, String> categoryNames,
    required Map<String, List<ProductOption>> optionsMap,
    required Map<String, List<ProductVariant>> variantsMap,
    required Map<String, List<ProductWholesale>> wholesalesMap,
  }) {
    final catName = row.categoryId == null
        ? defaultCategory
        : categoryNames[row.categoryId];
    return Product(
      id: row.id,
      name: row.name,
      sku: row.sku ?? '',
      category: (catName == null || catName.isEmpty)
          ? defaultCategory
          : catName,
      price: row.salesPrice.round(),
      unit: row.unit,
      stock: row.stock,
      warningLimit: row.warningLimit.round(),
      costPrice: row.productCost.round(),
      barcode: row.barcode ?? '',
      isFeatured: row.isFeatured,
      hasVariants: row.hasVariants,
      wholesaleEnabled: row.wholesaleEnabled,
      trackStock: !row.unlimited,
      imageKey: row.imageKey,
      options: optionsMap[row.id] ?? const [],
      variants: variantsMap[row.id] ?? const [],
      wholesales: wholesalesMap[row.id] ?? const [],
    );
  }

  Future<int> count({bool stockModeOnly = false}) async {
    final expr = db.products.id.count();
    final stmt = db.selectOnly(db.products)
      ..addColumns([expr])
      ..where(db.products.deletedAt.isNull());
    if (stockModeOnly) {
      stmt.where(db.products.unlimited.equals(false));
    }
    final row = await stmt.getSingle();
    return row.read(expr) ?? 0;
  }

  Future<List<Product>> getAll({
    String? query,
    String? categoryName,
    bool stockModeOnly = false,
    String sortOrder = 'Produk baru di atas',
    int? limit,
    int? offset,
  }) async {
    final stmt = db.select(db.products)..where((t) => t.deletedAt.isNull());

    if (stockModeOnly) {
      stmt.where((t) => t.unlimited.equals(false));
    }

    final trimmedCat = categoryName?.trim() ?? '';
    if (trimmedCat.isNotEmpty && trimmedCat != 'Semua') {
      if (trimmedCat == defaultCategory) {
        stmt.where((t) => t.categoryId.isNull());
      } else {
        final cats = await (db.select(
          db.categories,
        )..where((t) => t.deletedAt.isNull())).get();
        final match = cats.where(
          (c) => c.name.trim().toLowerCase() == trimmedCat.toLowerCase(),
        );
        if (match.isEmpty) return [];
        stmt.where((t) => t.categoryId.equals(match.first.id));
      }
    }

    final q = query?.trim() ?? '';
    if (q.isNotEmpty) {
      final like = '%$q%';
      stmt.where(
        (t) => t.name.like(like) | t.sku.like(like) | t.barcode.like(like),
      );
    }

    switch (sortOrder) {
      case 'Produk baru di bawah':
      case 'Produk lama di atas':
        stmt.orderBy([(t) => OrderingTerm.asc(t.updatedAt)]);
        break;
      case 'Nama A-Z':
        stmt.orderBy([(t) => OrderingTerm.asc(t.name)]);
        break;
      case 'Nama Z-A':
        stmt.orderBy([(t) => OrderingTerm.desc(t.name)]);
        break;
      case 'Harga terkecil':
        stmt.orderBy([(t) => OrderingTerm.asc(t.salesPrice)]);
        break;
      case 'Harga termahal':
        stmt.orderBy([(t) => OrderingTerm.desc(t.salesPrice)]);
        break;
      default:
        stmt.orderBy([(t) => OrderingTerm.desc(t.updatedAt)]);
    }

    if (limit != null) {
      stmt.limit(limit, offset: offset);
    }

    final rows = await stmt.get();
    if (rows.isEmpty) return [];

    final ids = rows.map((r) => r.id).toList();
    final categoryNames = await _categoryNameById();
    final optionsMap = await _optionsByProductIds(ids);
    final variantsMap = await _variantsByProductIds(ids);
    final wholesalesMap = await _wholesalesByProductIds(ids);

    return rows
        .map(
          (row) => _toDomain(
            row,
            categoryNames: categoryNames,
            optionsMap: optionsMap,
            variantsMap: variantsMap,
            wholesalesMap: wholesalesMap,
          ),
        )
        .toList();
  }

  Future<Product?> getById(String id) async {
    final row = await (db.select(
      db.products,
    )..where((t) => t.id.equals(id) & t.deletedAt.isNull())).getSingleOrNull();
    if (row == null) return null;
    final categoryNames = await _categoryNameById();
    final optionsMap = await _optionsByProductIds([row.id]);
    final variantsMap = await _variantsByProductIds([row.id]);
    final wholesalesMap = await _wholesalesByProductIds([row.id]);
    return _toDomain(
      row,
      categoryNames: categoryNames,
      optionsMap: optionsMap,
      variantsMap: variantsMap,
      wholesalesMap: wholesalesMap,
    );
  }

  Future<Product?> findBySku(String sku) async {
    final trimmed = sku.trim();
    if (trimmed.isEmpty) return null;
    final row =
        await (db.select(db.products)
              ..where((t) => t.sku.equals(trimmed) & t.deletedAt.isNull()))
            .getSingleOrNull();
    if (row == null) return null;
    final categoryNames = await _categoryNameById();
    final optionsMap = await _optionsByProductIds([row.id]);
    final variantsMap = await _variantsByProductIds([row.id]);
    final wholesalesMap = await _wholesalesByProductIds([row.id]);
    return _toDomain(
      row,
      categoryNames: categoryNames,
      optionsMap: optionsMap,
      variantsMap: variantsMap,
      wholesalesMap: wholesalesMap,
    );
  }

  Future<Product?> findByBarcode(String barcode) async {
    final trimmed = barcode.trim();
    if (trimmed.isEmpty) return null;
    final row =
        await (db.select(db.products)
              ..where((t) => t.barcode.equals(trimmed) & t.deletedAt.isNull()))
            .getSingleOrNull();
    if (row == null) return null;
    final categoryNames = await _categoryNameById();
    final optionsMap = await _optionsByProductIds([row.id]);
    final variantsMap = await _variantsByProductIds([row.id]);
    final wholesalesMap = await _wholesalesByProductIds([row.id]);
    return _toDomain(
      row,
      categoryNames: categoryNames,
      optionsMap: optionsMap,
      variantsMap: variantsMap,
      wholesalesMap: wholesalesMap,
    );
  }

  Future<String?> _ensureCategoryId(
    String categoryName, {
    required Map<String, String> catIdByLowerName,
    required int ts,
    required bool autoCreate,
  }) async {
    final trimmed = categoryName.trim();
    if (trimmed.isEmpty ||
        trimmed.toLowerCase() == defaultCategory.toLowerCase()) {
      return null;
    }
    final key = trimmed.toLowerCase();
    final existing = catIdByLowerName[key];
    if (existing != null) return existing;
    if (!autoCreate) return null;

    final id = newId();
    await db
        .into(db.categories)
        .insert(
          CategoriesCompanion.insert(
            id: id,
            name: trimmed,
            colorValue: const Color(0xFF5A6EE8).toARGB32(),
            sortOrder: Value(catIdByLowerName.length),
            updatedAt: ts,
          ),
        );
    catIdByLowerName[key] = id;
    return id;
  }

  Future<bool> _ensureUnit(
    String unitName, {
    required Set<String> existingUnitLowerNames,
    required int ts,
    required bool autoCreate,
    bool recordOutbox = false,
  }) async {
    final trimmed = unitName.trim();
    if (trimmed.isEmpty) return false;
    final key = trimmed.toLowerCase();
    if (existingUnitLowerNames.contains(key)) return false;
    if (!autoCreate) return false;

    final id = newId();
    await db
        .into(db.units)
        .insert(
          UnitsCompanion.insert(
            id: id,
            name: trimmed,
            isFraction: const Value(false),
            updatedAt: ts,
          ),
        );
    existingUnitLowerNames.add(key);
    if (recordOutbox) {
      await recordSyncOutbox(
        db,
        entityType: 'units',
        entityId: id,
        operation: 'UPSERT',
        payload: {
          'id': id,
          'name': trimmed,
          'is_fraction': false,
          'updated_at': ts,
        },
      );
    }
    return true;
  }

  Future<void> upsert(
    Product product, {
    bool autoCreateCategoryAndUnit = true,
    bool recordOutbox = true,
  }) async {
    final ts = nowMs();
    await db.transaction(() async {
      final cats = await (db.select(
        db.categories,
      )..where((t) => t.deletedAt.isNull())).get();
      final catIdByLower = {
        for (final c in cats) c.name.trim().toLowerCase(): c.id,
      };
      final units = await (db.select(
        db.units,
      )..where((t) => t.deletedAt.isNull())).get();
      final unitLower = {for (final u in units) u.name.trim().toLowerCase()};

      final categoryId = await _ensureCategoryId(
        product.category,
        catIdByLowerName: catIdByLower,
        ts: ts,
        autoCreate: autoCreateCategoryAndUnit,
      );
      await _ensureUnit(
        product.unit,
        existingUnitLowerNames: unitLower,
        ts: ts,
        autoCreate: autoCreateCategoryAndUnit,
      );

      final skuVal = product.sku.trim().isEmpty ? null : product.sku.trim();
      final barcodeVal = product.barcode.trim().isEmpty
          ? null
          : product.barcode.trim();

      await db
          .into(db.products)
          .insertOnConflictUpdate(
            ProductsCompanion.insert(
              id: product.id,
              name: product.name.trim(),
              sku: Value(skuVal),
              barcode: Value(barcodeVal),
              categoryId: Value(categoryId),
              salesPrice: Value(product.price.toDouble()),
              productCost: Value(product.costPrice.toDouble()),
              stock: Value(product.stock.toDouble()),
              warningLimit: Value(product.warningLimit.toDouble()),
              unit: Value(
                product.unit.trim().isEmpty ? 'pcs' : product.unit.trim(),
              ),
              isFeatured: Value(product.isFeatured),
              unlimited: Value(!product.trackStock),
              hasVariants: Value(product.hasVariants),
              wholesaleEnabled: Value(product.wholesaleEnabled),
              imageKey: Value(product.imageKey),
              updatedAt: ts,
              deletedAt: const Value(null),
            ),
          );

      // Sync product options cleanly.
      await (db.update(
        db.productOptions,
      )..where((t) => t.productId.equals(product.id))).write(
        ProductOptionsCompanion(deletedAt: Value(ts), updatedAt: Value(ts)),
      );
      for (final opt in product.options) {
        await db
            .into(db.productOptions)
            .insertOnConflictUpdate(
              ProductOptionsCompanion.insert(
                id: opt.id,
                productId: product.id,
                parentSku: Value(skuVal),
                title: Value(opt.title),
                name: opt.name.trim(),
                salesPrice: Value(opt.extraPrice.toDouble()),
                productCost: Value(opt.costPrice.toDouble()),
                updatedAt: ts,
                deletedAt: const Value(null),
              ),
            );
      }

      // Sync variants before wholesales to satisfy FK constraints.
      await (db.update(
        db.productWholesales,
      )..where((t) => t.productId.equals(product.id))).write(
        ProductWholesalesCompanion(deletedAt: Value(ts), updatedAt: Value(ts)),
      );
      await (db.update(
        db.productVariants,
      )..where((t) => t.parentProductId.equals(product.id))).write(
        ProductVariantsCompanion(deletedAt: Value(ts), updatedAt: Value(ts)),
      );
      for (final variant in product.variants) {
        final vSku = variant.sku.trim().isEmpty ? null : variant.sku.trim();
        final vBarcode = variant.barcode.trim().isEmpty
            ? null
            : variant.barcode.trim();
        final vUnit = variant.unit.trim().isEmpty ? 'pcs' : variant.unit.trim();
        await _ensureUnit(
          vUnit,
          existingUnitLowerNames: unitLower,
          ts: ts,
          autoCreate: autoCreateCategoryAndUnit,
        );
        await db
            .into(db.productVariants)
            .insertOnConflictUpdate(
              ProductVariantsCompanion.insert(
                id: variant.id,
                parentProductId: product.id,
                parentSku: Value(skuVal),
                name: variant.name.trim(),
                sku: Value(vSku),
                barcode: Value(vBarcode),
                salesPrice: Value(variant.price.toDouble()),
                productCost: Value(variant.costPrice.toDouble()),
                stock: Value(variant.stock),
                warningLimit: Value(variant.warningLimit.toDouble()),
                unit: Value(vUnit),
                unlimited: Value(!variant.trackStock),
                imageKey: Value(variant.imageKey),
                updatedAt: ts,
                deletedAt: const Value(null),
              ),
            );
      }
      for (final tier in product.wholesales) {
        await db
            .into(db.productWholesales)
            .insertOnConflictUpdate(
              ProductWholesalesCompanion.insert(
                id: tier.id,
                productId: Value(product.id),
                variantId: Value(tier.variantId),
                parentSku: Value(skuVal),
                minimumQty: tier.minimumQty,
                salesPrice: tier.price.toDouble(),
                updatedAt: ts,
                deletedAt: const Value(null),
              ),
            );
      }

      if (recordOutbox) {
        await recordSyncOutbox(
          db,
          entityType: 'products',
          entityId: product.id,
          operation: 'UPSERT',
          payload: {
            'id': product.id,
            'name': product.name.trim(),
            'sku': skuVal,
            'barcode': barcodeVal,
            'category_id': categoryId,
            'sales_price': product.price,
            'product_cost': product.costPrice,
            'warning_limit': product.warningLimit,
            'unit': product.unit.trim().isEmpty ? 'pcs' : product.unit.trim(),
            'is_featured': product.isFeatured,
            'unlimited': !product.trackStock,
            'has_variants': product.hasVariants,
            'wholesale_enabled': product.wholesaleEnabled,
            'image_key': product.imageKey,
            'updated_at': ts,
          },
        );
      }
    });
  }

  /// High-speed bulk upsert inside one SQLite transaction & batch, designed for
  /// importing 5,000+ rows from CSV/XLSX. Matches existing rows by non-empty
  /// `sku` first, then `name` (case-insensitive) when `sku` is empty.
  ///
  /// Also persists nested variants, wholesales, and options so the sync outbox
  /// expansion can push the complete product tree to D1.
  Future<int> upsertBatch(
    List<Product> products, {
    bool autoCreateCategoriesAndUnits = true,
    bool recordOutbox = false,
    bool recordUnitOutbox = false,
  }) async {
    if (products.isEmpty) return 0;
    final ts = nowMs();

    return db.transaction(() async {
      final cats = await (db.select(
        db.categories,
      )..where((t) => t.deletedAt.isNull())).get();
      final catIdByLower = {
        for (final c in cats) c.name.trim().toLowerCase(): c.id,
      };
      final units = await (db.select(
        db.units,
      )..where((t) => t.deletedAt.isNull())).get();
      final unitLower = {for (final u in units) u.name.trim().toLowerCase()};

      final existingRows = await db.select(db.products).get();
      final existingIdBySku = <String, String>{};
      final existingIdByName = <String, String>{};
      final existingIds = <String>{};
      for (final row in existingRows) {
        existingIds.add(row.id);
        final sku = row.sku?.trim();
        if (sku != null && sku.isNotEmpty) {
          existingIdBySku[sku.toLowerCase()] = row.id;
        }
        existingIdByName[row.name.trim().toLowerCase()] = row.id;
      }

      final companions = <ProductsCompanion>[];
      final variantCompanions = <ProductVariantsCompanion>[];
      final wholesaleCompanions = <ProductWholesalesCompanion>[];
      final optionCompanions = <ProductOptionsCompanion>[];
      final outboxCompanions = <SyncOutboxCompanion>[];
      final resolvedIds = <String>[];

      for (var i = 0; i < products.length; i++) {
        final p = products[i];
        final trimmedName = p.name.trim();
        if (trimmedName.isEmpty) continue;

        final skuVal = p.sku.trim().isEmpty ? null : p.sku.trim();
        final barcodeVal = p.barcode.trim().isEmpty ? null : p.barcode.trim();
        final unitVal = p.unit.trim().isEmpty ? 'pcs' : p.unit.trim();

        final categoryId = await _ensureCategoryId(
          p.category,
          catIdByLowerName: catIdByLower,
          ts: ts,
          autoCreate: autoCreateCategoriesAndUnits,
        );
        await _ensureUnit(
          unitVal,
          existingUnitLowerNames: unitLower,
          ts: ts,
          autoCreate: autoCreateCategoriesAndUnits,
          recordOutbox: recordUnitOutbox,
        );

        String resolvedId;
        if (existingIds.contains(p.id)) {
          resolvedId = p.id;
        } else if (skuVal != null &&
            existingIdBySku.containsKey(skuVal.toLowerCase())) {
          resolvedId = existingIdBySku[skuVal.toLowerCase()]!;
        } else if (skuVal == null &&
            existingIdByName.containsKey(trimmedName.toLowerCase())) {
          resolvedId = existingIdByName[trimmedName.toLowerCase()]!;
        } else {
          resolvedId = p.id.isNotEmpty ? p.id : newId();
        }

        existingIds.add(resolvedId);
        resolvedIds.add(resolvedId);
        if (skuVal != null) existingIdBySku[skuVal.toLowerCase()] = resolvedId;
        existingIdByName[trimmedName.toLowerCase()] = resolvedId;

        companions.add(
          ProductsCompanion.insert(
            id: resolvedId,
            name: trimmedName,
            sku: Value(skuVal),
            barcode: Value(barcodeVal),
            categoryId: Value(categoryId),
            salesPrice: Value(p.price.toDouble()),
            productCost: Value(p.costPrice.toDouble()),
            stock: Value(p.stock.toDouble()),
            warningLimit: Value(p.warningLimit.toDouble()),
            unit: Value(unitVal),
            isFeatured: Value(p.isFeatured),
            unlimited: Value(!p.trackStock),
            hasVariants: Value(p.hasVariants),
            wholesaleEnabled: Value(p.wholesaleEnabled),
            imageKey: Value(p.imageKey),
            updatedAt: ts + (products.length - 1 - i),
            deletedAt: const Value(null),
          ),
        );

        for (final variant in p.variants) {
          final vSku = variant.sku.trim().isEmpty ? null : variant.sku.trim();
          final vBarcode = variant.barcode.trim().isEmpty
              ? null
              : variant.barcode.trim();
          final vUnit = variant.unit.trim().isEmpty
              ? 'pcs'
              : variant.unit.trim();
          await _ensureUnit(
            vUnit,
            existingUnitLowerNames: unitLower,
            ts: ts,
            autoCreate: autoCreateCategoriesAndUnits,
            recordOutbox: recordUnitOutbox,
          );
          variantCompanions.add(
            ProductVariantsCompanion.insert(
              id: variant.id,
              parentProductId: resolvedId,
              parentSku: Value(skuVal),
              name: variant.name.trim(),
              sku: Value(vSku),
              barcode: Value(vBarcode),
              salesPrice: Value(variant.price.toDouble()),
              productCost: Value(variant.costPrice.toDouble()),
              stock: Value(variant.stock),
              warningLimit: Value(variant.warningLimit.toDouble()),
              unit: Value(vUnit),
              unlimited: Value(!variant.trackStock),
              imageKey: Value(variant.imageKey),
              updatedAt: ts,
              deletedAt: const Value(null),
            ),
          );
        }

        for (final tier in p.wholesales) {
          wholesaleCompanions.add(
            ProductWholesalesCompanion.insert(
              id: tier.id,
              productId: Value(resolvedId),
              variantId: Value(tier.variantId),
              parentSku: Value(skuVal),
              minimumQty: tier.minimumQty,
              salesPrice: tier.price.toDouble(),
              updatedAt: ts,
              deletedAt: const Value(null),
            ),
          );
        }

        for (final option in p.options) {
          optionCompanions.add(
            ProductOptionsCompanion.insert(
              id: option.id,
              productId: resolvedId,
              parentSku: Value(skuVal),
              title: Value(option.title),
              name: option.name.trim(),
              salesPrice: Value(option.extraPrice.toDouble()),
              productCost: Value(option.costPrice.toDouble()),
              updatedAt: ts,
              deletedAt: const Value(null),
            ),
          );
        }

        if (recordOutbox) {
          outboxCompanions.add(
            SyncOutboxCompanion.insert(
              id: newId(),
              entityType: 'products',
              entityId: resolvedId,
              operation: 'UPSERT',
              payloadJson: jsonEncode({'id': resolvedId, 'name': trimmedName}),
              status: const Value('PENDING'),
              createdAt: ts,
              updatedAt: ts,
            ),
          );
        }
      }

      // Replace nested records for the products being imported. Chunked to
      // stay below SQLite's bound-variable limit for 5.000+ row imports.
      for (var start = 0; start < resolvedIds.length; start += 500) {
        final end = start + 500 < resolvedIds.length
            ? start + 500
            : resolvedIds.length;
        final chunk = resolvedIds.sublist(start, end);
        await (db.update(
          db.productOptions,
        )..where((t) => t.productId.isIn(chunk))).write(
          ProductOptionsCompanion(deletedAt: Value(ts), updatedAt: Value(ts)),
        );
        await (db.update(
          db.productWholesales,
        )..where((t) => t.productId.isIn(chunk))).write(
          ProductWholesalesCompanion(
            deletedAt: Value(ts),
            updatedAt: Value(ts),
          ),
        );
        await (db.update(
          db.productVariants,
        )..where((t) => t.parentProductId.isIn(chunk))).write(
          ProductVariantsCompanion(deletedAt: Value(ts), updatedAt: Value(ts)),
        );
      }

      await db.batch((batch) {
        batch.insertAllOnConflictUpdate(db.products, companions);
        if (variantCompanions.isNotEmpty) {
          batch.insertAllOnConflictUpdate(
            db.productVariants,
            variantCompanions,
          );
        }
        if (wholesaleCompanions.isNotEmpty) {
          batch.insertAllOnConflictUpdate(
            db.productWholesales,
            wholesaleCompanions,
          );
        }
        if (optionCompanions.isNotEmpty) {
          batch.insertAllOnConflictUpdate(db.productOptions, optionCompanions);
        }
        if (outboxCompanions.isNotEmpty) {
          batch.insertAll(db.syncOutbox, outboxCompanions);
        }
      });

      return companions.length;
    });
  }

  /// Records a delta in `stock_movements` and updates cached `products.stock`.
  Future<void> adjustStock({
    required String productId,
    required double delta,
    required String reason,
    String? variantId,
    String? refId,
    String note = '',
    bool recordOutbox = true,
  }) async {
    final ts = nowMs();
    await db.transaction(() async {
      if (variantId != null) {
        final vRow = await (db.select(
          db.productVariants,
        )..where((t) => t.id.equals(variantId))).getSingleOrNull();
        if (vRow == null) return;
        await (db.update(db.productVariants)
              ..where((t) => t.id.equals(variantId)))
            .write(ProductVariantsCompanion(stock: Value(vRow.stock + delta)));
      } else {
        final row = await (db.select(
          db.products,
        )..where((t) => t.id.equals(productId))).getSingleOrNull();
        if (row == null) return;

        final nextStock = row.stock + delta;
        await (db.update(db.products)..where((t) => t.id.equals(productId)))
            .write(ProductsCompanion(stock: Value(nextStock)));
      }

      final movementId = newId();
      await db
          .into(db.stockMovements)
          .insert(
            StockMovementsCompanion.insert(
              id: movementId,
              productId: productId,
              variantId: Value(variantId),
              delta: delta,
              reason: reason,
              refId: Value(refId),
              note: Value(note),
              createdAt: ts,
            ),
          );

      if (recordOutbox) {
        await recordSyncOutbox(
          db,
          entityType: 'stock_movements',
          entityId: movementId,
          operation: 'INSERT',
          payload: {
            'id': movementId,
            'product_id': productId,
            'variant_id': variantId,
            'delta': delta,
            'reason': reason,
            'ref_id': refId,
            'note': note,
            'created_at': ts,
          },
        );
      }
    });
  }

  Future<void> setStock({
    required String productId,
    required double newStock,
    String? variantId,
    String note = 'Penyesuaian manual',
    bool recordOutbox = true,
  }) async {
    final double currentStock;
    if (variantId != null) {
      final vRow = await (db.select(
        db.productVariants,
      )..where((t) => t.id.equals(variantId))).getSingleOrNull();
      if (vRow == null) return;
      currentStock = vRow.stock;
    } else {
      final row = await (db.select(
        db.products,
      )..where((t) => t.id.equals(productId))).getSingleOrNull();
      if (row == null) return;
      currentStock = row.stock;
    }
    final delta = newStock - currentStock;
    if (delta == 0) return;
    await adjustStock(
      productId: productId,
      variantId: variantId,
      delta: delta,
      reason: 'MANUAL_ADJUST',
      note: note,
      recordOutbox: recordOutbox,
    );
  }

  Future<List<StockMovementRow>> getStockMovements(String productId) {
    return (db.select(db.stockMovements)
          ..where((t) => t.productId.equals(productId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
  }

  Future<void> softDelete(String id, {bool recordOutbox = true}) async {
    final ts = nowMs();
    await db.transaction(() async {
      await (db.update(db.products)..where((t) => t.id.equals(id))).write(
        ProductsCompanion(deletedAt: Value(ts), updatedAt: Value(ts)),
      );
      if (recordOutbox) {
        await recordSyncOutbox(
          db,
          entityType: 'products',
          entityId: id,
          operation: 'DELETE',
          payload: {'id': id, 'deleted_at': ts, 'updated_at': ts},
        );
      }
    });
  }
}
