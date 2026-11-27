-- Extensions required by the schema (06 §4). IF NOT EXISTS so this is a no-op on the
-- local Docker database, whose init script already created them.
CREATE EXTENSION IF NOT EXISTS postgis;--> statement-breakpoint
CREATE EXTENSION IF NOT EXISTS pg_trgm;--> statement-breakpoint
CREATE EXTENSION IF NOT EXISTS citext;
