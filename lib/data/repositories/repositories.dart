import '../local/app_database.dart';
import 'cart_repository.dart';
import 'category_repository.dart';
import 'customer_repository.dart';
import 'discount_repository.dart';
import 'payment_method_repository.dart';
import 'product_repository.dart';
import 'settings_repository.dart';
import 'transaction_repository.dart';
import 'unit_repository.dart';

export 'cart_repository.dart';
export 'category_repository.dart';
export 'customer_repository.dart';
export 'discount_repository.dart';
export 'payment_method_repository.dart';
export 'product_repository.dart';
export 'repository_helpers.dart';
export 'settings_repository.dart';
export 'transaction_repository.dart';
export 'unit_repository.dart';

/// Convenience container grouping all local SQLite repositories.
class EcoRepositories {
  EcoRepositories(this.db)
      : categories = CategoryRepository(db),
        units = UnitRepository(db),
        paymentMethods = PaymentMethodRepository(db),
        products = ProductRepository(db),
        customers = CustomerRepository(db),
        discounts = DiscountRepository(db),
        transactions = TransactionRepository(db),
        settings = SettingsRepository(db),
        carts = CartRepository(db);

  final AppDatabase db;
  final CategoryRepository categories;
  final UnitRepository units;
  final PaymentMethodRepository paymentMethods;
  final ProductRepository products;
  final CustomerRepository customers;
  final DiscountRepository discounts;
  final TransactionRepository transactions;
  final SettingsRepository settings;
  final CartRepository carts;
}
