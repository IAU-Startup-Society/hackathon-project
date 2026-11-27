/**
 * Text-enum value lists for the database CHECK constraints. Single source: the contract
 * registries in @accesslens/contracts (06 §1 principle 6). Adding a value there needs a
 * migration that widens the matching CHECK (drizzle-kit generate picks the change up).
 * Reconciled 2026-11-27: every list equals 06 §4 value for value.
 */
export {
  AUTH_PROVIDERS,
  CHECKPOINT_STATUSES,
  CHECKPOINT_TYPES,
  EXTERNAL_REF_PROVIDERS as EXTERNAL_PROVIDERS,
  INVITE_ROLES_GRANTED as INVITE_ROLES,
  LOCATION_SOURCES,
  PLACE_CATEGORIES,
  PLACE_STATUSES,
  USER_KINDS,
  USER_ROLES,
} from '@accesslens/contracts';

/** `col IN ('a','b')` for a CHECK constraint. Values are compile-time constants, never user input. */
export function inList(values: readonly string[]): string {
  return values.map((v) => `'${v.replace(/'/g, "''")}'`).join(', ');
}
