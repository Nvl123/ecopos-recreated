import { describe, expect, it } from 'vitest';

import {
  PBKDF2_ITERATIONS,
  buildFindStoreSql,
  buildUpdatePasswordSql,
  hashPasswordNode,
  parseWranglerD1Json,
} from '../scripts/reset-password.mjs';
import { verifyPassword } from '../src/lib/crypto';

describe('reset-password script', () => {
  it('generates PBKDF2-SHA256 hashes verified by backend verifyPassword()', async () => {
    const hash = hashPasswordNode('rahasia-toko-123');
    expect(hash.startsWith(`pbkdf2$${PBKDF2_ITERATIONS}$`)).toBe(true);
    expect(hash.split('$')).toHaveLength(4);

    await expect(verifyPassword('rahasia-toko-123', hash)).resolves.toBe(true);
    await expect(verifyPassword('salah-sandi', hash)).resolves.toBe(false);
  });

  it('builds safe SQL queries and supports optional device revocation', () => {
    const findSql = buildFindStoreSql("  O'Brien@Toko.COM ");
    expect(findSql).toBe(
      "SELECT id, name, email FROM stores WHERE lower(email) = 'o''brien@toko.com' LIMIT 1;",
    );

    const sampleHash = 'pbkdf2$100000$abc$def';
    const updateOnly = buildUpdatePasswordSql('store-1', sampleHash, 123456.9, false);
    expect(updateOnly).toBe(
      "UPDATE stores SET password_hash = 'pbkdf2$100000$abc$def', updated_at = 123456 WHERE id = 'store-1';",
    );
    expect(updateOnly).not.toContain('UPDATE devices');
    expect(updateOnly).not.toContain('BEGIN TRANSACTION');

    const updateAndRevoke = buildUpdatePasswordSql(
      "store'2",
      sampleHash,
      999,
      true,
    );
    expect(updateAndRevoke).toContain(
      "UPDATE stores SET password_hash = 'pbkdf2$100000$abc$def', updated_at = 999 WHERE id = 'store''2';",
    );
    expect(updateAndRevoke).toContain(
      "UPDATE devices SET revoked_at = 999 WHERE store_id = 'store''2' AND revoked_at IS NULL;",
    );
  });

  it('parses Wrangler D1 JSON output with or without leading warnings', () => {
    const plain = JSON.stringify([
      { results: [{ id: 's1', name: 'barokah', email: 'a@b.com' }], success: true },
    ]);
    expect(parseWranglerD1Json(plain)[0].results?.[0].name).toBe('barokah');

    const withBanner = `WARNING: banner line\nSome info\n${plain}\n`;
    expect(parseWranglerD1Json(withBanner)[0].results?.[0].id).toBe('s1');

    expect(() => parseWranglerD1Json('no json here')).toThrow();
  });
});
