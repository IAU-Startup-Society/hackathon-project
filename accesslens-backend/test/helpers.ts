import { randomBytes } from 'node:crypto';
import type { NestFastifyApplication } from '@nestjs/platform-fastify';
import { ProblemDetails } from '@accesslens/contracts';
import type { InjectOptions, LightMyRequestResponse } from 'fastify';
import { expect } from 'vitest';
import type { z } from 'zod';

/**
 * Response validation against the contract: the body must parse with the contract schema AND
 * survive the parse unchanged (zod strips unknown keys, so any extra or renamed field fails).
 */
export function expectContract<S extends z.ZodType>(schema: S, body: unknown): z.infer<S> {
  const parsed = schema.parse(body);
  expect(parsed).toEqual(body);
  return parsed;
}

export function expectProblem(res: LightMyRequestResponse, status: number, code: string): ProblemDetails {
  expect(res.statusCode).toBe(status);
  expect(res.headers['content-type']).toMatch(/^application\/problem\+json/);
  const body = expectContract(ProblemDetails, res.json());
  expect(body.code).toBe(code);
  expect(body.requestId).toBe(res.headers['x-request-id']);
  return body;
}

export function injector(app: NestFastifyApplication) {
  return (opts: InjectOptions) => app.getHttpAdapter().getInstance().inject(opts);
}

/** Minimal byte stream that passes the JPEG magic/SOF checks (nothing decodes images in Phase 01). */
export function fakeJpeg(width: number, height: number, padding = 0): Buffer {
  const sof = Buffer.from([
    0xff, 0xc0, 0x00, 0x11, 0x08, height >> 8, height & 0xff, width >> 8, width & 0xff,
    0x03, 0x01, 0x22, 0x00, 0x02, 0x11, 0x01, 0x03, 0x11, 0x01,
  ]);
  const chunks = [Buffer.from([0xff, 0xd8]), sof];
  // Pad with COM segments (max 65 533 bytes of payload each).
  let left = padding;
  while (left > 0) {
    const n = Math.min(left, 65_533);
    const len = n + 2;
    chunks.push(Buffer.from([0xff, 0xfe, len >> 8, len & 0xff]), Buffer.alloc(n, 0x20));
    left -= n;
  }
  chunks.push(Buffer.from([0xff, 0xd9]));
  return Buffer.concat(chunks);
}

export interface Part {
  name: string;
  value: string | Buffer;
  filename?: string;
  contentType?: string;
}

/** multipart/form-data body for Fastify inject. */
export function multipart(parts: Part[]): { payload: Buffer; headers: Record<string, string> } {
  const boundary = `----accesslens${randomBytes(8).toString('hex')}`;
  const chunks: Buffer[] = [];
  for (const p of parts) {
    let head = `--${boundary}\r\nContent-Disposition: form-data; name="${p.name}"`;
    if (p.filename) head += `; filename="${p.filename}"`;
    head += '\r\n';
    if (p.contentType) head += `Content-Type: ${p.contentType}\r\n`;
    chunks.push(Buffer.from(`${head}\r\n`), Buffer.isBuffer(p.value) ? p.value : Buffer.from(p.value), Buffer.from('\r\n'));
  }
  chunks.push(Buffer.from(`--${boundary}--\r\n`));
  return { payload: Buffer.concat(chunks), headers: { 'content-type': `multipart/form-data; boundary=${boundary}` } };
}
