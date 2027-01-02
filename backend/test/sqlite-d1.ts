import initSql from '../migrations/0001_init.sql?raw';

interface SqliteStatement {
  all: (...params: unknown[]) => unknown[];
  get: (...params: unknown[]) => unknown;
  run: (...params: unknown[]) => {
    changes: number | bigint;
    lastInsertRowid: number | bigint;
  };
}

interface SqliteDatabase {
  exec: (sql: string) => void;
  prepare: (sql: string) => SqliteStatement;
  close: () => void;
}

type SqliteDatabaseCtor = new (path: string) => SqliteDatabase;

function loadDatabaseSync(): SqliteDatabaseCtor {
  const proc = (
    globalThis as {
      process?: { getBuiltinModule?: (id: string) => unknown };
    }
  ).process;
  const builtin = proc?.getBuiltinModule?.('node:sqlite') as
    | { DatabaseSync?: SqliteDatabaseCtor }
    | undefined;
  if (!builtin?.DatabaseSync) {
    throw new Error(
      'node:sqlite tidak tersedia (butuh Node 22.3+ untuk menjalankan test backend).',
    );
  }
  return builtin.DatabaseSync;
}

/**
 * D1-compatible in-memory shim backed by Node's `node:sqlite` for tests.
 * Applies `0001_init.sql` so route tests exercise the real SQL schema.
 */
export class InMemoryD1 {
  private readonly sqlite: SqliteDatabase;

  constructor() {
    const DatabaseSync = loadDatabaseSync();
    this.sqlite = new DatabaseSync(':memory:');
    this.sqlite.exec('PRAGMA foreign_keys = ON;');
    this.sqlite.exec(initSql);
  }

  prepare(query: string): D1PreparedStatement {
    return new SqliteD1Statement(
      this.sqlite,
      query,
    ) as unknown as D1PreparedStatement;
  }

  async batch<T = unknown>(
    statements: D1PreparedStatement[],
  ): Promise<D1Result<T>[]> {
    this.sqlite.exec('BEGIN');
    try {
      const results: D1Result<T>[] = [];
      for (const statement of statements) {
        results.push(await statement.run<T>());
      }
      this.sqlite.exec('COMMIT');
      return results;
    } catch (error) {
      this.sqlite.exec('ROLLBACK');
      throw error;
    }
  }

  async exec(_query: string): Promise<{ count: number; duration: number }> {
    this.sqlite.exec(_query);
    return { count: 1, duration: 0 };
  }

  close(): void {
    this.sqlite.close();
  }

  asD1Database(): D1Database {
    return this as unknown as D1Database;
  }
}

class SqliteD1Statement {
  constructor(
    private readonly sqlite: SqliteDatabase,
    private readonly query: string,
    private readonly params: unknown[] = [],
  ) {}

  bind(...values: unknown[]): D1PreparedStatement {
    return new SqliteD1Statement(
      this.sqlite,
      this.query,
      values.map((value) => (value === undefined ? null : value)),
    ) as unknown as D1PreparedStatement;
  }

  async first<T = unknown>(columnName?: string): Promise<T | null> {
    const row = this.statement().get(...this.params) as
      | Record<string, unknown>
      | undefined;
    if (!row) return null;
    if (columnName) return (row[columnName] as T) ?? null;
    return row as T;
  }

  async all<T = unknown>(): Promise<D1Result<T>> {
    const rows = this.statement().all(...this.params) as T[];
    return {
      results: rows,
      success: true,
      meta: {
        duration: 0,
        changes: 0,
        last_row_id: 0,
        changed_db: false,
        size_after: 0,
        rows_read: rows.length,
        rows_written: 0,
      },
    } as D1Result<T>;
  }

  async run<T = unknown>(): Promise<D1Result<T>> {
    const info = this.statement().run(...this.params);
    return {
      results: [] as T[],
      success: true,
      meta: {
        duration: 0,
        changes: Number(info.changes),
        last_row_id: Number(info.lastInsertRowid),
        changed_db: Number(info.changes) > 0,
        size_after: 0,
        rows_read: 0,
        rows_written: Number(info.changes),
      },
    } as D1Result<T>;
  }

  private statement(): SqliteStatement {
    return this.sqlite.prepare(this.query);
  }
}
