import { createHash, randomInt } from 'node:crypto';

// Crockford-style alphabet without I, L, O, U: easy to read aloud and type.
const ALPHABET = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

/** Random invite code like `AL-7K2QH-M9XWD` (50 random bits). Shown once, stored only as a hash. */
export function generateInviteCode(): string {
  const chars = Array.from({ length: 10 }, () => ALPHABET[randomInt(ALPHABET.length)]).join('');
  return `AL-${chars.slice(0, 5)}-${chars.slice(5)}`;
}

/** Case-, space- and hyphen-insensitive, so codes typed on a phone still match. */
export function normalizeInviteCode(code: string): string {
  return code.toUpperCase().replace(/[\s-]/g, '');
}

/** SHA-256 of the normalised code (`invite_codes.code_hash`). Redemption must use the same function. */
export function hashInviteCode(code: string): Buffer {
  return createHash('sha256').update(normalizeInviteCode(code)).digest();
}
