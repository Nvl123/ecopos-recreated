export interface Env {
  DB: D1Database;
  MEDIA_BUCKET: R2Bucket;
  APP_ENV: string;
  API_VERSION: string;
  SYNC_STRATEGY: string;
  MAX_SYNC_BATCH_SIZE: string;
  JWT_SECRET?: string;
}

/** Authenticated store + device extracted from a valid session token. */
export interface AuthContext {
  storeId: string;
  storeName: string;
  storeEmail: string;
  storeCreatedAt: number;
  deviceId: string;
  deviceName: string;
  platform: string;
  lastSyncAt: number | null;
  deviceCreatedAt: number;
}

export interface AppEnv {
  Bindings: Env;
  Variables: {
    auth: AuthContext;
  };
}
