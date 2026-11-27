import { mkdir, readFile, rm, writeFile } from 'node:fs/promises';
import { dirname, join, resolve } from 'node:path';
import { uuidv7 } from '../common/ids.js';
import { assertValidKey, StorageService } from './storage.service.js';

/** Stores objects as files under one root directory (development, tests, tunnel demo). */
export class LocalStorageAdapter implements StorageService {
  readonly driver = 'local';
  private readonly root: string;

  constructor(rootDir: string) {
    this.root = resolve(rootDir);
  }

  private pathFor(key: string): string {
    assertValidKey(key);
    return join(this.root, key);
  }

  async put(key: string, body: Buffer, _contentType: string): Promise<void> {
    const path = this.pathFor(key);
    await mkdir(dirname(path), { recursive: true });
    await writeFile(path, body, { mode: 0o600 });
  }

  async get(key: string): Promise<Buffer | null> {
    try {
      return await readFile(this.pathFor(key));
    } catch (e) {
      if ((e as NodeJS.ErrnoException).code === 'ENOENT') return null;
      throw e;
    }
  }

  async delete(key: string): Promise<void> {
    await rm(this.pathFor(key), { force: true });
  }

  async checkWritable(): Promise<void> {
    const key = `_ready/${uuidv7()}`;
    const payload = Buffer.from('ok');
    await this.put(key, payload, 'text/plain');
    const back = await this.get(key);
    await this.delete(key);
    if (!back || !back.equals(payload)) throw new Error('Storage probe read-back mismatch');
  }
}
