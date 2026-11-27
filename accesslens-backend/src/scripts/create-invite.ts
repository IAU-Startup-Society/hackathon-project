/**
 * Creates a contributor/verifier invite code (07 §3.1). Only the SHA-256 hash is
 * stored; the code is printed once and cannot be recovered.
 *
 *   pnpm invite:create [--role contributor|verifier] [--max-uses 1] [--expires-days 7]
 */
import { parseArgs } from 'node:util';
import { z } from 'zod';
import { generateInviteCode, hashInviteCode } from '../auth/invite-code.js';
import { uuidv7 } from '../common/ids.js';
import { createPool } from '../db/database.js';
import { INVITE_ROLES } from '../db/enums.js';
import { scriptEnv } from './script-env.js';

const { values } = parseArgs({
  options: {
    role: { type: 'string', default: 'contributor' },
    'max-uses': { type: 'string', default: '1' },
    'expires-days': { type: 'string', default: '7' },
  },
});

const args = z
  .object({
    role: z.enum(INVITE_ROLES),
    maxUses: z.coerce.number().int().min(1).max(1000),
    expiresDays: z.coerce.number().int().min(1).max(90),
  })
  .parse({ role: values.role, maxUses: values['max-uses'], expiresDays: values['expires-days'] });

const env = scriptEnv();
const pool = createPool(env.DATABASE_URL);
try {
  const code = generateInviteCode();
  const expiresAt = new Date(Date.now() + args.expiresDays * 86_400_000);
  await pool.query(
    `INSERT INTO invite_codes (id, code_hash, role_granted, max_uses, expires_at) VALUES ($1, $2, $3, $4, $5)`,
    [uuidv7(), hashInviteCode(code), args.role, args.maxUses, expiresAt],
  );
  process.stdout.write(
    `Invite code (shown once, not stored): ${code}\n` +
      `Role: ${args.role} · max uses: ${args.maxUses} · expires: ${expiresAt.toISOString()}\n`,
  );
} finally {
  await pool.end();
}
