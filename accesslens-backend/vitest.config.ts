import { readFileSync } from 'node:fs';
import { parseEnv } from 'node:util';
import swc from 'unplugin-swc';
import { defineConfig } from 'vitest/config';

// Only TEST_DATABASE_URL is taken from .env, so integration tests run with plain `pnpm test`
// and can never pick up the development DATABASE_URL by accident.
if (!process.env.TEST_DATABASE_URL) {
  try {
    const fromFile = parseEnv(readFileSync('.env', 'utf8')).TEST_DATABASE_URL;
    if (fromFile) process.env.TEST_DATABASE_URL = fromFile;
  } catch {
    // no .env: integration tests are skipped
  }
}

// SWC instead of esbuild so NestJS decorators and emitDecoratorMetadata work in tests.
export default defineConfig({
  plugins: [
    swc.vite({
      module: { type: 'es6' },
      jsc: {
        target: 'es2022',
        parser: { syntax: 'typescript', decorators: true },
        transform: { legacyDecorator: true, decoratorMetadata: true },
      },
    }),
  ],
  test: {
    include: ['test/**/*.test.ts'],
    environment: 'node',
    // Integration tests share one test database; run files one at a time.
    fileParallelism: false,
    testTimeout: 20_000,
    hookTimeout: 60_000,
  },
});
