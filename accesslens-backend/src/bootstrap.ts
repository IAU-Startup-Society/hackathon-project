import 'reflect-metadata';
import type { IncomingMessage } from 'node:http';
import { NestFactory } from '@nestjs/core';
import { FastifyAdapter, NestFastifyApplication } from '@nestjs/platform-fastify';
import fastifyMultipart from '@fastify/multipart';
import { Logger } from 'nestjs-pino';
import type { Type } from '@nestjs/common';
import { AppModule } from './app.module.js';
import { resolveRequestId } from './common/ids.js';
import { FRAME_MULTIPART_LIMITS } from './scans/scans.controller.js';
import type { AppConfig } from './config/config.js';

/** 07 §3.3: keyframe ≤ 1.5 MB; the multipart route raises its own limit in Phase 02. */
const DEFAULT_BODY_LIMIT_BYTES = 2 * 1024 * 1024;

export async function createApp(
  config: AppConfig,
  options: { bufferLogs?: boolean; extraControllers?: Type[] } = {},
): Promise<NestFastifyApplication> {
  const adapter = new FastifyAdapter({
    trustProxy: config.TRUST_PROXY,
    bodyLimit: DEFAULT_BODY_LIMIT_BYTES,
    requestIdHeader: false,
    genReqId: (req: IncomingMessage) => {
      const id = resolveRequestId(req.headers['x-request-id']);
      // Normalise the raw header so pino-http (which runs on the raw request) logs the same id.
      req.headers['x-request-id'] = id;
      return id;
    },
  });

  const app = await NestFactory.create<NestFastifyApplication>(
    AppModule.forRoot(config, options.extraControllers),
    adapter, {
    bufferLogs: options.bufferLogs ?? true,
  });
  app.useLogger(app.get(Logger));
  // multipart/form-data for POST /v1/scans/{scanId}/frames; file size capped at KEYFRAME_MAX_BYTES.
  await app.register(fastifyMultipart, { limits: FRAME_MULTIPART_LIMITS });
  app.setGlobalPrefix('v1');
  app.enableShutdownHooks();

  const fastify = app.getHttpAdapter().getInstance();
  // Every response carries the request id (07 §2), including errors and 404s.
  fastify.addHook('onSend', async (request, reply, payload) => {
    void reply.header('X-Request-Id', request.id);
    return payload;
  });
  // Errors raised by Fastify before routing (malformed JSON, body too large, unsupported
  // content type) reach ProblemDetailsFilter through the error handler Nest installs itself.

  return app;
}
