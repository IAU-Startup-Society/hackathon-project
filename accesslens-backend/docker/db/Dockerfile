# PostgreSQL 18 + PostGIS from the PGDG apt repository that the official
# postgres image already configures. Native arm64 and amd64 — the official
# postgis/postgis images are amd64-only.
FROM postgres:18

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      postgresql-18-postgis-3 \
      postgresql-18-postgis-3-scripts \
 && apt-get clean \
 && rm -rf /var/lib/apt/lists/*

COPY init/ /docker-entrypoint-initdb.d/
