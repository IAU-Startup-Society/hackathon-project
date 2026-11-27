/**
 * Versioned analysis prompts (07 §5.4). Every `ai_analysis` records the prompt version; the text
 * for a version never changes once used. Prompts are `.ts` modules in `./prompts/` (not `.md`)
 * so `tsc` puts them into `dist/` without an asset-copy step.
 */
import { ANALYSIS_PROMPT_VERSION, type CheckpointType } from '@accesslens/contracts';
import { KF_2026_11_1 } from './prompts/kf-2026.11-1.js';

const PROMPTS: Readonly<Record<string, string>> = {
  'kf-2026.11-1': KF_2026_11_1,
};

/** System instructions for a prompt version; throws for an unknown version (a deployment error). */
export function loadPrompt(version: string = ANALYSIS_PROMPT_VERSION): string {
  const text = Object.hasOwn(PROMPTS, version) ? PROMPTS[version] : undefined;
  if (text === undefined) throw new Error(`Unknown analysis prompt version: ${version}`);
  return text;
}

export function promptVersions(): string[] {
  return Object.keys(PROMPTS);
}

/**
 * User-turn text sent next to the image. A user-chosen checkpoint type is labelled as a hint
 * (07 §5.4): it may be wrong and is never evidence. The value comes from the CheckpointType enum,
 * never from free text, so nothing user-written reaches the model.
 */
export function buildUserTurn(checkpointTypeHint?: CheckpointType): string {
  const lines = ['Analyse the attached photo and return the JSON object described in your instructions.'];
  if (checkpointTypeHint) {
    lines.push(
      `User hint (may be wrong; not evidence): the user selected the checkpoint type "${checkpointTypeHint}". ` +
        'Report only what the photo shows.',
    );
  } else {
    lines.push('No user hint was given.');
  }
  return lines.join('\n');
}
