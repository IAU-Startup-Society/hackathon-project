import type { IncomingMessage } from 'node:http';
import type { Params } from 'nestjs-pino';
import type { AppConfig } from '../config/config.js';

/**
 * Paths removed from every log line: credentials, tokens, invite codes, needs
 * profiles and image payloads (05 §7, 10). Bodies are not logged by default;
 * the body paths guard against code that logs objects explicitly.
 */
export const REDACT_PATHS = [
  'req.headers.authorization',
  'req.headers.cookie',
  'req.headers["x-api-key"]',
  'res.headers["set-cookie"]',
  '*.authorization',
  '*.accessToken',
  '*.refreshToken',
  '*.password',
  '*.inviteCode',
  '*.profile',
  '*.image',
  '*.imageBase64',
  '*.apiKey',
  '*.GEMINI_API_KEY',
  '*.JWT_ACCESS_SECRET',
  '*.DATABASE_URL',
];

export function loggerParams(config: AppConfig): Params {
  return {
    pinoHttp: {
      level: config.LOG_LEVEL,
      redact: { paths: REDACT_PATHS, censor: '[redacted]' },
      // The id is resolved once by Fastify's genReqId (main.ts), which also writes it
      // back to the raw header so this middleware logs the same value.
      genReqId: (req: IncomingMessage) => String(req.headers['x-request-id'] ?? ''),
      customProps: () => ({ service: 'accesslens-api', env: config.APP_ENV }),
      serializers: {
        req: (req: { id: string; method: string; url: string }) => ({
          id: req.id,
          method: req.method,
          url: req.url,
        }),
        res: (res: { statusCode: number }) => ({ statusCode: res.statusCode }),
      },
      ...(config.LOG_PRETTY
        ? { transport: { target: 'pino-pretty', options: { singleLine: true, colorize: true } } }
        : {}),
    },
  };
}
