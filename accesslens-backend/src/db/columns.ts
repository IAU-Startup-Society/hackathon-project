import { customType } from 'drizzle-orm/pg-core';

/** PostGIS `geography(Point, 4326)`. Read and write through raw SQL in the spatial repository (ADR-004). */
export const geographyPoint = customType<{ data: string; driverData: string }>({
  dataType() {
    return 'geography(Point, 4326)';
  },
});

export const bytea = customType<{ data: Buffer; driverData: Buffer }>({
  dataType() {
    return 'bytea';
  },
});

export const citext = customType<{ data: string; driverData: string }>({
  dataType() {
    return 'citext';
  },
});
