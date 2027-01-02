export function deterministicUuid(namespaceKey: string): string;
export function parseCsvText(rawText: string): string[][];
export function parseMoney(raw: unknown): number | null;
export function parseNumber(raw: unknown): number | null;
export function parseYesNo(raw: unknown): boolean | null;

export interface ImportOp {
  opId: string;
  entityType: 'categories' | 'units' | 'products';
  entityId: string;
  operation: 'UPSERT';
  payload: Record<string, unknown>;
}

export interface ImportPlan {
  ops: ImportOp[];
  stats: {
    totalDataRows: number;
    categories: number;
    units: number;
    products: number;
    duplicateMerged: number;
    skipped: number;
    duplicatesMode: 'dedup' | 'keep-all';
  };
  skipped: Array<{ row: number; name?: string; reason: string }>;
}

export function buildImportPlan(
  csvText: string,
  options?: {
    storeId?: string;
    deviceId?: string;
    duplicates?: 'dedup' | 'keep-all';
    now?: number;
  },
): ImportPlan;

export function sqlLiteral(value: unknown): string;

export function buildDirectD1SqlStatements(
  ops: ImportOp[],
  options: {
    storeId: string;
    serverTime?: number;
  },
): string[];
