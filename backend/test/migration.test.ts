import { describe, expect, it } from 'vitest';

import initSql from '../migrations/0001_init.sql?raw';
import { ALL_D1_TABLES, SYNCED_TABLES } from '../src/schema';

describe('0001_init.sql D1 migration', () => {
  it('defines all 20 expected D1 tables', () => {
    expect(ALL_D1_TABLES).toHaveLength(20);
    for (const table of ALL_D1_TABLES) {
      const pattern = new RegExp(`CREATE TABLE IF NOT EXISTS ${table}\\s*\\(`);
      expect(initSql, `missing table ${table}`).toMatch(pattern);
    }
  });

  it('includes store_id, server_updated_at, and sync index on every synced table', () => {
    expect(SYNCED_TABLES).toHaveLength(15);
    for (const table of SYNCED_TABLES) {
      const blockMatch = initSql.match(
        new RegExp(`CREATE TABLE IF NOT EXISTS ${table}\\s*\\(([\\s\\S]*?)\\);`),
      );
      expect(blockMatch, `missing DDL block for ${table}`).not.toBeNull();
      const block = blockMatch![1];
      expect(block, `${table} missing store_id`).toContain('store_id TEXT NOT NULL');
      expect(block, `${table} missing server_updated_at`).toContain(
        'server_updated_at INTEGER NOT NULL',
      );
      expect(
        initSql,
        `missing sync index idx_${table}_sync`,
      ).toContain(`CREATE INDEX IF NOT EXISTS idx_${table}_sync`);
    }
  });

  it('creates required product performance indexes for 5,000+ catalog rows', () => {
    const requiredIndexes = [
      'idx_products_store_name',
      'idx_products_store_sku',
      'idx_products_store_barcode',
      'idx_products_store_category_id',
      'idx_products_store_deleted_at',
    ];
    for (const indexName of requiredIndexes) {
      expect(initSql, `missing index ${indexName}`).toContain(
        `CREATE INDEX IF NOT EXISTS ${indexName}`,
      );
    }
  });

  it('excludes device-local-only tables from D1', () => {
    for (const localTable of ['active_carts', 'printers', 'sync_outbox']) {
      expect(initSql).not.toMatch(
        new RegExp(`CREATE TABLE IF NOT EXISTS ${localTable}\\s*\\(`),
      );
    }
  });

  it('avoids D1-disallowed PRAGMA, BEGIN, and COMMIT statements', () => {
    expect(initSql).not.toMatch(/\bPRAGMA\b/i);
    expect(initSql).not.toMatch(/\bBEGIN\b/i);
    expect(initSql).not.toMatch(/\bCOMMIT\b/i);
  });
});
