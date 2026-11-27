import { ConfigError, loadConfig, type AppConfig } from './config/config.js';
import { createApp } from './bootstrap.js';

let config: AppConfig;
try {
  config = loadConfig();
} catch (e) {
  if (e instanceof ConfigError) {
    // Names the variables, never their values.
    process.stderr.write(`AccessLens API refused to start.\n${e.message}\n`);
    process.exit(1);
  }
  throw e;
}

const app = await createApp(config);
await app.listen({ port: config.PORT, host: config.HOST });
process.stdout.write(`AccessLens API listening on http://${config.HOST}:${config.PORT}/v1 (${config.APP_ENV})\n`);
