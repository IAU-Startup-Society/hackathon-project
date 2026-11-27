/**
 * Object storage abstraction (05 §4.3, ADR-010). Phase 01 ships only the local
 * filesystem adapter; an S3-compatible adapter (Cloudflare R2) comes with deployment.
 */
export interface StorageService {
  readonly driver: string;
  put(key: string, body: Buffer, contentType: string): Promise<void>;
  get(key: string): Promise<Buffer | null>;
  delete(key: string): Promise<void>;
  /** Write, read back and delete a probe object. Used by /v1/ready. */
  checkWritable(): Promise<void>;
}

export const STORAGE_SERVICE = Symbol('STORAGE_SERVICE');

/** Keys are relative, slash-separated, no `..`, no leading slash. */
export function assertValidKey(key: string): void {
  if (
    key.length === 0 ||
    key.length > 512 ||
    key.startsWith('/') ||
    key.split('/').some((part) => part === '' || part === '.' || part === '..') ||
    !/^[A-Za-z0-9._\-/]+$/.test(key)
  ) {
    throw new Error('Invalid storage key');
  }
}
