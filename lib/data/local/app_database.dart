import 'package:drift/drift.dart';

import 'connection/connection.dart';
import 'tables.dart';

export 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    AppSettings,
    Categories,
    Units,
    PaymentMethods,
    Products,
    ProductVariants,
    ProductWholesales,
    ProductOptions,
    Customers,
    Discounts,
    DiscountProducts,
    Transactions,
    TransactionItems,
    TransactionPayments,
    StockMovements,
    ActiveCarts,
    Printers,
    SyncOutbox,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? openConnection());

  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
        },
        beforeOpen: (OpeningDetails details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}
