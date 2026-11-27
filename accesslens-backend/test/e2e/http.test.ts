/**
 * HTTP behaviour of the real app (Fastify inject, no network port). The database URL points
 * at a closed port, so this suite runs without Docker and also checks that /v1/ready reports
 * the database as down. Every response is validated against the contract schemas.
 */
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { Body, Controller, Post } from '@nestjs/common';
import type { NestFastifyApplication } from '@nestjs/platform-fastify';
import { HealthResponse, ReadinessResponse } from '@accesslens/contracts';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { z } from 'zod';
import { Public } from '../../src/auth/auth-user.js';
import { createApp } from '../../src/bootstrap.js';
import { loadConfig } from '../../src/config/config.js';
import { expectContract, expectProblem, injector } from '../helpers.js';

const echoSchema = z.object({ name: z.string().min(1), location: z.object({ lat: z.number().max(90) }) });

@Public()
@Controller('test-probe')
class ProbeController {
  @Post()
  echo(@Body({ schema: echoSchema }) body: z.infer<typeof echoSchema>) {
    return body;
  }
}

let app: NestFastifyApplication;
let inject: ReturnType<typeof injector>;
let storageDir: string;

beforeAll(async () => {
  storageDir = await mkdtemp(join(tmpdir(), 'accesslens-e2e-'));
  const config = loadConfig({
    APP_ENV: 'test',
    DATABASE_URL: 'postgres://nobody:nothing@127.0.0.1:1/none',
    JWT_ACCESS_SECRET: 'e2e-'.repeat(10),
    STORAGE_LOCAL_DIR: storageDir,
    RATE_LIMIT_PER_MINUTE: '5',
    LOG_LEVEL: 'silent',
  });
  app = await createApp(config, { extraControllers: [ProbeController] });
  await app.init();
  await app.getHttpAdapter().getInstance().ready();
  inject = injector(app);
});

afterAll(async () => {
  await app?.close();
  await rm(storageDir, { recursive: true, force: true });
});

describe('health and readiness', () => {
  it('GET /v1/health is 200 and echoes a valid client request id', async () => {
    const res = await inject({ method: 'GET', url: '/v1/health', headers: { 'x-request-id': 'client-abc-123' } });
    expect(res.statusCode).toBe(200);
    expectContract(HealthResponse, res.json());
    expect(res.headers['x-request-id']).toBe('client-abc-123');
  });

  it('generates a request id when the client sends an unsafe one', async () => {
    const res = await inject({ method: 'GET', url: '/v1/health', headers: { 'x-request-id': 'bad id <x>' } });
    expect(res.headers['x-request-id']).toMatch(/^[0-9a-f]{8}-[0-9a-f]{4}-7/);
  });

  it('GET /v1/ready is 503 with the contract body when the database is down; no secrets', async () => {
    const res = await inject({ method: 'GET', url: '/v1/ready' });
    expect(res.statusCode).toBe(503);
    expect(expectContract(ReadinessResponse, res.json())).toEqual({
      status: 'not_ready',
      checks: { database: 'error', storage: 'ok', aiProvider: 'ok' },
      aiProviderId: 'fixture',
    });
    expect(res.body).not.toContain('nothing');
  });
});

describe('problem details', () => {
  it('unknown routes return problem+json 404 with the request id', async () => {
    const body = expectProblem(await inject({ method: 'GET', url: '/v1/does-not-exist' }), 404, 'not_found');
    expect(body.instance).toBe('/v1/does-not-exist');
  });

  it('bearer routes without a token are 401 unauthorized', async () => {
    expectProblem(await inject({ method: 'GET', url: '/v1/me' }), 401, 'unauthorized');
    expectProblem(
      await inject({ method: 'GET', url: '/v1/me', headers: { authorization: 'Bearer not-a-jwt' } }),
      401,
      'unauthorized',
    );
  });

  it('zod (Standard Schema) validation errors become validation_failed with /body pointers', async () => {
    const body = expectProblem(
      await inject({ method: 'POST', url: '/v1/test-probe', payload: { name: '', location: { lat: 91 } } }),
      400,
      'validation_failed',
    );
    expect(body.errors!.map((e) => e.pointer).sort()).toEqual(['/body/location/lat', '/body/name']);
  });

  it('valid bodies pass through', async () => {
    const res = await inject({ method: 'POST', url: '/v1/test-probe', payload: { name: 'x', location: { lat: 41 } } });
    expect(res.statusCode).toBe(201);
    expect(res.json()).toEqual({ name: 'x', location: { lat: 41 } });
  });

  it('malformed JSON is a 400 problem', async () => {
    expectProblem(
      await inject({
        method: 'POST',
        url: '/v1/test-probe',
        headers: { 'content-type': 'application/json' },
        payload: '{bad',
      }),
      400,
      'validation_failed',
    );
  });
});

describe('rate limiting', () => {
  it('returns 429 rate_limited with Retry-After after the per-minute limit', async () => {
    const statuses: number[] = [];
    let last;
    for (let i = 0; i < 8; i++) {
      last = await inject({ method: 'POST', url: '/v1/test-probe', payload: { name: 'x', location: { lat: 1 } } });
      statuses.push(last.statusCode);
    }
    expect(statuses).toContain(429);
    const body = expectProblem(last!, 429, 'rate_limited');
    expect(body.retryable).toBe(true);
    expect(last!.headers['retry-after']).toBeDefined();
  });

  it('health is not rate limited', async () => {
    for (let i = 0; i < 10; i++) {
      expect((await inject({ method: 'GET', url: '/v1/health' })).statusCode).toBe(200);
    }
  });
});
