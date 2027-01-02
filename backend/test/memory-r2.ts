interface StoredObject {
  data: ArrayBuffer;
  contentType?: string;
  httpEtag: string;
}

/**
 * Lightweight in-memory R2Bucket shim for Vitest route tests.
 */
export class InMemoryR2Bucket {
  private readonly objects = new Map<string, StoredObject>();
  private etagCounter = 0;

  async put(
    key: string,
    value: ArrayBuffer | ArrayBufferView | string | Blob | ReadableStream | null,
    options?: R2PutOptions,
  ): Promise<R2Object> {
    let buffer: ArrayBuffer;
    if (value === null) {
      buffer = new ArrayBuffer(0);
    } else if (value instanceof ArrayBuffer) {
      buffer = value.slice(0);
    } else if (ArrayBuffer.isView(value)) {
      const view = new Uint8Array(value.buffer, value.byteOffset, value.byteLength);
      buffer = view.slice().buffer;
    } else if (typeof value === 'string') {
      buffer = new TextEncoder().encode(value).buffer;
    } else if (value instanceof Blob) {
      buffer = await value.arrayBuffer();
    } else {
      buffer = await new Response(value).arrayBuffer();
    }

    const contentType =
      options?.httpMetadata && !(options.httpMetadata instanceof Headers)
        ? options.httpMetadata.contentType
        : options?.httpMetadata instanceof Headers
          ? (options.httpMetadata.get('content-type') ?? undefined)
          : undefined;

    this.etagCounter += 1;
    const httpEtag = `"etag-${this.etagCounter}"`;
    this.objects.set(key, { data: buffer, contentType, httpEtag });

    return {
      key,
      size: buffer.byteLength,
      httpEtag,
    } as unknown as R2Object;
  }

  async get(key: string): Promise<R2ObjectBody | null> {
    const entry = this.objects.get(key);
    if (!entry) return null;
    const copy = entry.data.slice(0);
    return {
      key,
      size: copy.byteLength,
      httpEtag: entry.httpEtag,
      httpMetadata: entry.contentType
        ? { contentType: entry.contentType }
        : undefined,
      arrayBuffer: async () => copy,
    } as unknown as R2ObjectBody;
  }

  async delete(keys: string | string[]): Promise<void> {
    if (Array.isArray(keys)) {
      for (const key of keys) {
        this.objects.delete(key);
      }
      return;
    }
    this.objects.delete(keys);
  }

  async list(options?: R2ListOptions): Promise<R2Objects> {
    const limit = options?.limit ?? 1000;
    const prefix = options?.prefix ?? '';
    const entries = [...this.objects.entries()]
      .filter(([key]) => key.startsWith(prefix))
      .slice(0, limit)
      .map(([key, value]) => ({
        key,
        size: value.data.byteLength,
        httpEtag: value.httpEtag,
      }));
    return {
      objects: entries as unknown as R2Object[],
      truncated: false,
      delimitedPrefixes: [],
    };
  }

  has(key: string): boolean {
    return this.objects.has(key);
  }

  asR2Bucket(): R2Bucket {
    return this as unknown as R2Bucket;
  }
}
