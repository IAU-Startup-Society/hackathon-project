import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, join } from 'node:path';
import { KeyframeAnalysisV1 } from '@accesslens/contracts';
import {
  type KeyframeAnalysisProvider,
  type KeyframeInput,
  type ProviderResult,
  ProviderUnavailableError,
} from './provider.js';

export const FIXTURE_MODEL = 'fixture-entrance-stairs-v0';

/**
 * Loads the frozen canonical example shipped with the contract
 * (packages/contracts/examples/keyframe-analysis-canonical.fixture.json). The package does not
 * export `examples/`, so the file is located next to its exported `openapi.json`.
 */
export function loadCanonicalFixture(): KeyframeAnalysisV1 {
  const require = createRequire(import.meta.url);
  const contractsRoot = dirname(require.resolve('@accesslens/contracts/openapi.json'));
  const raw: unknown = JSON.parse(
    readFileSync(join(contractsRoot, 'examples', 'keyframe-analysis-canonical.fixture.json'), 'utf8'),
  );
  return KeyframeAnalysisV1.parse(raw);
}

/**
 * Fixture provider (P01-T14): returns the same recorded/synthetic analysis for every frame so
 * Track A can build the Lens before a real provider key exists. Responses carry
 * `provider: "fixture"` and `isFixture: true`; the app labels them "Recorded demo result".
 * Refused in production by config validation (07 §5.6).
 */
export class FixtureAnalysisProvider implements KeyframeAnalysisProvider {
  readonly id = 'fixture' as const;
  private readonly canonical = loadCanonicalFixture();

  readiness() {
    return 'ok' as const;
  }

  async analyze(_input: KeyframeInput, ctx: { signal: AbortSignal }): Promise<ProviderResult> {
    ctx.signal.throwIfAborted();
    return {
      canonical: structuredClone(this.canonical),
      raw: { fixture: 'keyframe-analysis-canonical.fixture.json' },
      model: FIXTURE_MODEL,
      usage: {},
      latencyMs: 0,
    };
  }
}

/**
 * Placeholder while AI_PROVIDER=gemini has no adapter yet (Phase 02): readiness reports
 * `error` and every analysis answers 503 analysis_provider_unavailable — never a fake result.
 */
export class NotImplementedProvider implements KeyframeAnalysisProvider {
  constructor(readonly id: 'gemini') {}

  readiness() {
    return 'error' as const;
  }

  async analyze(): Promise<ProviderResult> {
    throw new ProviderUnavailableError(`The ${this.id} adapter is not implemented yet (Phase 02).`);
  }
}
