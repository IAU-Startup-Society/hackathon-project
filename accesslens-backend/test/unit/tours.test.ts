import { describe, expect, it } from 'vitest';
import { loadConfig } from '../../src/config/config.js';
import { MediaUrlSigner, stagingKey, thumbnailKey } from '../../src/media/uploads.signing.js';
import { inReadingOrder } from '../../src/tours/tour-order.js';

describe('tour reading order', () => {
  const img = (id: string, x: number, y: number) => ({ id, anchor: { kind: 'image' as const, x, y } });
  it('reads image hotspots top to bottom, then left to right within a 5 % band', () => {
    const order = inReadingOrder([img('a', 0.9, 0.71), img('b', 0.1, 0.74), img('c', 0.5, 0.1), img('d', 0.2, 0.9)]);
    expect(order.map((h) => h.id)).toEqual(['c', 'b', 'a', 'd']);
  });
  it('reads spherical hotspots left to right by yaw, then top to bottom; ties by id', () => {
    const sph = (id: string, yawDeg: number, pitchDeg: number) => ({ id, anchor: { kind: 'spherical' as const, yawDeg, pitchDeg } });
    expect(inReadingOrder([sph('z', 10, 0), sph('y', -90, 0), sph('x', 10, 20), sph('w', 10, 20)]).map((h) => h.id)).toEqual([
      'y',
      'w',
      'x',
      'z',
    ]);
  });
  it('does not mutate its input', () => {
    const input = [img('b', 0, 0.9), img('a', 0, 0.1)];
    inReadingOrder(input);
    expect(input.map((h) => h.id)).toEqual(['b', 'a']);
  });
});

describe('media URL signer', () => {
  const signer = new MediaUrlSigner(loadConfig({ DATABASE_URL: 'postgres://x@127.0.0.1:5433/x', JWT_ACCESS_SECRET: 'unit-'.repeat(8) }));
  const id = '01970000-0000-7000-8000-000000000001';
  const parse = (url: string) => Object.fromEntries(new URL(url, 'http://x').searchParams);

  it('signs read URLs per variant and expiry', () => {
    const now = Date.UTC(2026, 10, 27, 12);
    const { url, expiresAt } = signer.readUrl(id, 'display', now);
    expect(url.startsWith(`/v1/media/${id}/content?v=display&`)).toBe(true);
    expect(expiresAt.getTime()).toBe(now + 15 * 60 * 1000);
    const q = parse(url);
    expect(signer.verify(id, 'display', Number(q.exp), q.sig!, null, now)).toBe(true);
    expect(signer.verify(id, 'thumb', Number(q.exp), q.sig!, null, now)).toBe(false);
    expect(signer.verify(id.replace(/1$/, '2'), 'display', Number(q.exp), q.sig!, null, now)).toBe(false);
    expect(signer.verify(id, 'display', Number(q.exp), q.sig!, null, now + 16 * 60 * 1000)).toBe(false);
    expect(signer.verify(id, 'display', Number(q.exp) + 60, q.sig!, null, now)).toBe(false);
  });

  it('binds upload URLs to the declared size and type', () => {
    const now = Date.now();
    const q = parse(signer.uploadUrl(id, 1234, 'image/jpeg', now).url);
    expect(signer.verify(id, 'upload', Number(q.exp), q.sig!, { byteSize: 1234, mimeType: 'image/jpeg' }, now)).toBe(true);
    expect(signer.verify(id, 'upload', Number(q.exp), q.sig!, { byteSize: 1235, mimeType: 'image/jpeg' }, now)).toBe(false);
    expect(signer.verify(id, 'upload', Number(q.exp), q.sig!, { byteSize: 1234, mimeType: 'image/png' }, now)).toBe(false);
  });

  it('derives thumbnail and staging keys', () => {
    expect(thumbnailKey('media/photo/abc.jpg')).toBe('media/photo/abc-thumb.jpg');
    expect(stagingKey(id)).toBe(`uploads/raw/${id}`);
  });
});
