-- Runs once, on first start of an empty data volume.
-- Migrations also create these extensions (IF NOT EXISTS), so a managed
-- database (e.g. Neon) works without this file.
CREATE EXTENSION IF NOT EXISTS postgis;
CREATE EXTENSION IF NOT EXISTS pg_trgm;
CREATE EXTENSION IF NOT EXISTS citext;

-- Separate database for integration tests (same server, same credentials).
CREATE DATABASE accesslens_test;
\connect accesslens_test
CREATE EXTENSION IF NOT EXISTS postgis;
CREATE EXTENSION IF NOT EXISTS pg_trgm;
CREATE EXTENSION IF NOT EXISTS citext;
