import { describe, expect, it } from 'vitest';

import {
  buildDirectD1SqlStatements,
  buildImportPlan,
  parseCsvText,
  parseMoney,
  parseYesNo,
  sqlLiteral,
} from '../scripts/import-csv.mjs';

describe('import-csv script', () => {
  it('parses RFC 4180 CSV with BOM, CRLF, quoted commas, and escaped quotes', () => {
    const csv =
      '\uFEFFname,sku,sales_price\r\n"Kopi ""Spesial""",SKU-1,"118,000"\r\n"Teh",SKU-2,"1,500"\r\n';
    const rows = parseCsvText(csv);
    expect(rows).toEqual([
      ['name', 'sku', 'sales_price'],
      ['Kopi "Spesial"', 'SKU-1', '118,000'],
      ['Teh', 'SKU-2', '1,500'],
    ]);
  });

  it('parses money formats and yes/no flags accurately', () => {
    expect(parseMoney('1,500')).toBe(1500);
    expect(parseMoney('118,000')).toBe(118000);
    expect(parseMoney('19.99')).toBe(20);
    expect(parseMoney('')).toBe(0);
    expect(parseMoney('abc')).toBeNull();

    expect(parseYesNo('yes')).toBe(true);
    expect(parseYesNo('no')).toBe(false);
    expect(parseYesNo('')).toBe(false);
    expect(parseYesNo('maybe')).toBeNull();
  });

  it('builds deterministic parent-before-child ops in dedup and keep-all modes', () => {
    const csv = [
      'name,sku,barcode,category,sales_price,product_cost,stock,warning_limit,unit,featured,unlimited,image',
      '"lilin 2500",ID005,,,"1,500",0,0,0,pcs,no,yes,',
      '"O9",ID006,,rokok,"8,500",0,0,0,dus,yes,no,',
      '"Tanpa SKU",,,minuman,"2,000",1000,0,0,pcs,no,yes,',
      '"Tanpa SKU",,,minuman,"3,000",1500,0,0,pcs,no,yes,',
      '"Formula",ID099,,,=1000+500,0,0,0,pcs,no,yes,',
    ].join('\n');

    const dedupPlan = buildImportPlan(csv, {
      storeId: 'store-1',
      deviceId: 'cli-1',
      duplicates: 'dedup',
      now: 1000,
    });
    expect(dedupPlan.stats.categories).toBe(2);
    expect(dedupPlan.stats.units).toBe(2);
    expect(dedupPlan.stats.products).toBe(3);
    expect(dedupPlan.stats.duplicateMerged).toBe(1);
    expect(dedupPlan.stats.skipped).toBe(1);

    // Order: categories -> units -> products
    expect(dedupPlan.ops.slice(0, 2).every((o) => o.entityType === 'categories')).toBe(true);
    expect(dedupPlan.ops.slice(2, 4).every((o) => o.entityType === 'units')).toBe(true);
    expect(dedupPlan.ops.slice(4).every((o) => o.entityType === 'products')).toBe(true);

    const noSkuDedup = dedupPlan.ops.find(
      (o) => o.entityType === 'products' && o.payload.name === 'Tanpa SKU',
    );
    expect(noSkuDedup?.payload.sales_price).toBe(3000);

    // Deterministic IDs match on second run
    const dedupPlan2 = buildImportPlan(csv, {
      storeId: 'store-1',
      deviceId: 'cli-1',
      duplicates: 'dedup',
      now: 2000,
    });
    expect(dedupPlan2.ops.map((o) => o.entityId)).toEqual(
      dedupPlan.ops.map((o) => o.entityId),
    );

    // keep-all preserves both duplicate empty-SKU rows
    const keepAllPlan = buildImportPlan(csv, {
      storeId: 'store-1',
      deviceId: 'cli-1',
      duplicates: 'keep-all',
      now: 1000,
    });
    expect(keepAllPlan.stats.products).toBe(4);
    expect(keepAllPlan.stats.duplicateMerged).toBe(0);
  });

  it('formats SQL literals safely and builds direct-d1 UPSERT SQL preserving stock', () => {
    expect(sqlLiteral(null)).toBe('NULL');
    expect(sqlLiteral(undefined)).toBe('NULL');
    expect(sqlLiteral(true)).toBe('1');
    expect(sqlLiteral(false)).toBe('0');
    expect(sqlLiteral(12500.5)).toBe('12500.5');
    expect(sqlLiteral("Jum'at\0 Spesial")).toBe("'Jum''at Spesial'");

    const csv = [
      'name,sku,barcode,category,sales_price,product_cost,stock,warning_limit,unit,featured,unlimited,image',
      '"Jum\'at Kopi",SKU-1,899123,minuman,"15,000","10,000",5,2,pcs,yes,no,',
    ].join('\n');
    const plan = buildImportPlan(csv, {
      storeId: 'store-1',
      deviceId: 'cli-direct-d1',
      duplicates: 'dedup',
      now: 1000,
    });
    const stmts = buildDirectD1SqlStatements(plan.ops, {
      storeId: 'store-1',
      serverTime: 5555,
    });

    expect(stmts).toHaveLength(3); // 1 category + 1 unit + 1 product
    expect(stmts.join('\n')).not.toContain('BEGIN TRANSACTION');
    expect(stmts[0]).toContain('INSERT INTO categories ');
    expect(stmts[0]).toContain('ON CONFLICT(id) DO UPDATE SET');
    expect(stmts[0]).toContain('WHERE categories.store_id = excluded.store_id;');
    expect(stmts[1]).toContain('INSERT INTO units ');
    expect(stmts[1]).toContain('WHERE units.store_id = excluded.store_id;');

    const prodSql = stmts[2];
    expect(prodSql).toContain('INSERT INTO products ');
    expect(prodSql).toContain("'Jum''at Kopi'");
    expect(prodSql).toContain('5555');
    const updateClause = prodSql.split('ON CONFLICT(id) DO UPDATE SET')[1] ?? '';
    expect(updateClause).toContain('sales_price = excluded.sales_price');
    expect(updateClause).toContain('server_updated_at = excluded.server_updated_at');
    expect(updateClause).not.toContain('stock = excluded.stock');
    expect(updateClause).toContain('WHERE products.store_id = excluded.store_id;');
  });
});
