export const PBKDF2_ITERATIONS: number;

export function hashPasswordNode(
  password: string,
  options?: { salt?: Uint8Array },
): string;

export function escapeSqlString(value: unknown): string;

export function buildFindStoreSql(email: string): string;

export function buildUpdatePasswordSql(
  storeId: string,
  passwordHash: string,
  nowMs?: number,
  revokeDevices?: boolean,
): string;

export interface WranglerD1ResultEntry {
  results?: Array<Record<string, unknown>>;
  success?: boolean;
  meta?: Record<string, unknown>;
}

export function parseWranglerD1Json(stdoutText: string): WranglerD1ResultEntry[];

export interface ResetPasswordArgs {
  email: string;
  db: string;
  local: boolean;
  revokeDevices: boolean;
  help: boolean;
}

export function parseArgs(argv: string[]): ResetPasswordArgs;
