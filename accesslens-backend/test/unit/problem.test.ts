import { BadRequestException, ForbiddenException, NotFoundException } from '@nestjs/common';
import { ThrottlerException } from '@nestjs/throttler';
import { describe, expect, it } from 'vitest';
import { resolveRequestId, stableUuid, uuidv7 } from '../../src/common/ids.js';
import {
  ProblemException,
  ValidationProblemException,
  toPointer,
} from '../../src/common/problem/problem.js';
import { toProblem } from '../../src/common/problem/problem.filter.js';

const RID = 'req-12345678';

describe('toProblem (RFC 9457, 07 §6)', () => {
  it('maps validation issues to 400 validation_failed with JSON pointers', () => {
    const body = toProblem(
      new ValidationProblemException([{ pointer: '/location/lat', message: 'Too big' }]),
      RID,
      '/v1/places',
    );
    expect(body).toEqual({
      type: 'urn:accesslens:problem:validation_failed',
      title: 'Request validation failed',
      status: 400,
      code: 'validation_failed',
      retryable: false,
      requestId: RID,
      detail: 'One or more fields are invalid.',
      instance: '/v1/places',
      errors: [{ pointer: '/location/lat', message: 'Too big' }],
    });
  });

  it('keeps explicit problem codes, their status, retryability and extras', () => {
    const body = toProblem(new ProblemException('possible_duplicate', 'Similar place nearby', { candidates: [] }), RID);
    expect(body).toMatchObject({ status: 409, code: 'possible_duplicate', retryable: false, candidates: [] });
    expect(toProblem(new ProblemException('analysis_timeout'), RID)).toMatchObject({
      status: 504,
      retryable: true,
      title: 'Analysis took too long',
    });
  });

  it('maps Nest HTTP exceptions by status', () => {
    expect(toProblem(new NotFoundException(), RID)).toMatchObject({ status: 404, code: 'not_found' });
    expect(toProblem(new ForbiddenException(), RID)).toMatchObject({ status: 403, code: 'forbidden' });
    expect(toProblem(new BadRequestException(['a', 'b']), RID)).toMatchObject({
      status: 400,
      code: 'validation_failed',
      detail: 'a; b',
    });
    expect(toProblem(new ThrottlerException(), RID)).toMatchObject({
      status: 429,
      code: 'rate_limited',
      retryable: true,
    });
  });

  it('maps Fastify client errors that carry a statusCode', () => {
    const err = Object.assign(new Error('Request body is too large'), { statusCode: 413 });
    expect(toProblem(err, RID)).toMatchObject({ status: 413, code: 'payload_too_large' });
  });

  it('hides details of unexpected errors', () => {
    const body = toProblem(new Error('connection string postgres://secret'), RID);
    expect(body).toMatchObject({ status: 500, code: 'internal_error', retryable: true, requestId: RID });
    expect(JSON.stringify(body)).not.toContain('secret');
  });
});

describe('toPointer', () => {
  it('builds RFC 6901 pointers and escapes ~ and /', () => {
    expect(toPointer(['location', 'lat'])).toBe('/location/lat');
    expect(toPointer([{ key: 'items' }, 0, 'a/b~c'])).toBe('/items/0/a~1b~0c');
    expect(toPointer([])).toBe('');
  });
});

describe('ids', () => {
  it('uuidv7 is a version-7 UUID ordered by time', () => {
    const a = uuidv7(1_700_000_000_000);
    const b = uuidv7(1_700_000_000_001);
    expect(a).toMatch(/^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/);
    expect(a < b).toBe(true);
  });

  it('stableUuid is deterministic and a valid version-8 UUID', () => {
    expect(stableUuid('place:fixture:FX-01')).toBe(stableUuid('place:fixture:FX-01'));
    expect(stableUuid('a')).not.toBe(stableUuid('b'));
    expect(stableUuid('a')).toMatch(/^[0-9a-f]{8}-[0-9a-f]{4}-8[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/);
  });

  it('resolveRequestId accepts safe client ids and replaces unsafe ones', () => {
    expect(resolveRequestId('client-req-12345')).toBe('client-req-12345');
    expect(resolveRequestId('<script>')).not.toBe('<script>');
    expect(resolveRequestId('short')).not.toBe('short');
    expect(resolveRequestId(undefined)).toMatch(/^[0-9a-f-]{36}$/);
    expect(resolveRequestId('x'.repeat(200))).toHaveLength(36);
  });
});
