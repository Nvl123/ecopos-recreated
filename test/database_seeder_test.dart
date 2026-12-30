import 'package:drift/native.dart';
import 'package:eco_pos/data/local/app_database.dart';
import 'package:eco_pos/data/local/database_seeder.dart';
import 'package:eco_pos/data/repositories/repositories.dart';
import 'package:eco_pos/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late EcoRepositories repos;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repos = EcoRepositories(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('seedDemoData: true mengisi seluruh default dan data demo tanpa outbox',
      () async {
    final seeded = await DatabaseSeeder.seedIfEmpty(repos, seedDemoData: true);
    expect(seeded, isTrue);

    final units = await repos.units.getAll();
    final paymentMethods = await repos.paymentMethods.getAll();
    final categories = await repos.categories.getAll();
    final products = await repos.products.getAll();

    expect(units.length, 11);
    expect(paymentMethods.length, 4);
    expect(paymentMethods.first.name, 'Cash');
    expect(paymentMethods.first.isDefault, isTrue);
    expect(categories.length, 18);
    expect(products.length, 10);

    final meris = await repos.products.getById('p9');
    expect(meris?.name, 'Meris Xl Isi 8');
    expect(meris?.trackStock, isTrue);
    expect(meris?.stock, -1);

    final indomie = await repos.products.getById('p5');
    expect(indomie?.category, 'mie');
    expect(indomie?.unit, 'dus');

    expect(await repos.settings.getString('currency'), 'IDR');
    expect(await repos.settings.getInt('serviceFeePercent'), 5);
    expect(await repos.settings.getInt('taxPercent'), 10);
    expect(
      await repos.settings.getString(DatabaseSeeder.initializedKey),
      'true',
    );

    final outbox = await db.select(db.syncOutbox).get();
    expect(outbox, isEmpty);
  });

  test('seedIfEmpty bersifat idempoten dan tidak menimpa data yang dihapus',
      () async {
    expect(await DatabaseSeeder.seedIfEmpty(repos, seedDemoData: true), isTrue);
    await repos.products.softDelete('p1', recordOutbox: false);
    expect(await repos.products.count(), 9);

    final secondRun =
        await DatabaseSeeder.seedIfEmpty(repos, seedDemoData: true);
    expect(secondRun, isFalse);
    expect(await repos.products.count(), 9);
    expect(await repos.products.getById('p1'), isNull);
  });

  test('seedDemoData: false hanya mengisi master dasar dan pengaturan',
      () async {
    final seeded =
        await DatabaseSeeder.seedIfEmpty(repos, seedDemoData: false);
    expect(seeded, isTrue);

    expect((await repos.units.getAll()).length, 11);
    expect((await repos.paymentMethods.getAll()).length, 4);
    expect(await repos.settings.getString('currency'), 'IDR');
    expect(await repos.categories.getAll(), isEmpty);
    expect(await repos.products.count(), 0);
  });

  test('defensive check melewati seeding jika produk sudah ada', () async {
    await repos.products.upsert(
      const Product(
        id: 'existing-1',
        name: 'Produk Lama',
        sku: 'OLD-1',
        category: 'Tanpa Kategori',
        price: 5000,
      ),
      recordOutbox: false,
    );

    final seeded = await DatabaseSeeder.seedIfEmpty(repos, seedDemoData: true);
    expect(seeded, isFalse);
    expect(await repos.products.count(), 1);
    expect(
      await repos.settings.getString(DatabaseSeeder.initializedKey),
      'true',
    );
  });
}
