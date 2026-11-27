import { describe, expect, it } from 'vitest';
import { ConfigError, loadConfig } from '../../src/config/config.js';

const valid = {
  DATABASE_URL: 'postgres://u:supersecretpassword@127.0.0.1:5433/accesslens',
  JWT_ACCESS_SECRET: 'x'.repeat(40),
};

function problemsOf(env: Record<string, string>): string[] {
  try {
    loadConfig(env);
  } catch (e) {
    expect(e).toBeInstanceOf(ConfigError);
    return (e as ConfigError).problems;
  }
  throw new Error('expected ConfigError');
}

describe('loadConfig', () => {
  it('applies defaults', () => {
    const cfg = loadConfig(valid);
    expect(cfg).toMatchObject({
      APP_ENV: 'development',
      HOST: '127.0.0.1',
      PORT: 3310,
      AI_PROVIDER: 'fixture',
      STORAGE_DRIVER: 'local',
      RATE_LIMIT_PER_MINUTE: 120,
      ACCESS_TOKEN_TTL_SECONDS: 900,
      REFRESH_TOKEN_TTL_DAYS: 30,
    });
  });

  it('names every missing required variable', () => {
    expect(problemsOf({})).toEqual(['DATABASE_URL: is required', 'JWT_ACCESS_SECRET: is required']);
  });

  it('treats empty strings as missing', () => {
    expect(problemsOf({ ...valid, DATABASE_URL: '' })).toEqual(['DATABASE_URL: is required']);
  });

  it('never includes the value of an invalid variable', () => {
    const secret = 'mysql://admin:topsecret-value@db/x';
    const problems = problemsOf({ ...valid, DATABASE_URL: secret, JWT_ACCESS_SECRET: 'short-secret-value' });
    const text = problems.join('\n');
    expect(text).toContain('DATABASE_URL');
    expect(text).toContain('JWT_ACCESS_SECRET');
    expect(text).not.toContain('topsecret');
    expect(text).not.toContain('short-secret-value');
  });

  it('rejects a non-numeric port', () => {
    expect(problemsOf({ ...valid, PORT: 'abc' })[0]).toMatch(/^PORT: /);
  });

  it('requires GEMINI_API_KEY when AI_PROVIDER=gemini, without echoing anything', () => {
    expect(problemsOf({ ...valid, AI_PROVIDER: 'gemini' })).toEqual([
      'GEMINI_API_KEY: is required when AI_PROVIDER=gemini',
    ]);
    expect(loadConfig({ ...valid, AI_PROVIDER: 'gemini', GEMINI_API_KEY: 'k' }).GEMINI_MODEL).toBe(
      'gemini-4-hydrogen',
    );
  });

  it('refuses the fixture provider in production (07 §5.6)', () => {
    expect(problemsOf({ ...valid, APP_ENV: 'production' })).toEqual([
      'AI_PROVIDER: fixture is not allowed when APP_ENV=production (07 §5.6)',
    ]);
  });

  it('parses booleans strictly', () => {
    expect(loadConfig({ ...valid, LOG_PRETTY: 'true', TRUST_PROXY: '0' })).toMatchObject({
      LOG_PRETTY: true,
      TRUST_PROXY: false,
    });
    expect(problemsOf({ ...valid, LOG_PRETTY: 'yes' })[0]).toMatch(/^LOG_PRETTY: /);
  });
});
