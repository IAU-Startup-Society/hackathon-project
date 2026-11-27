/**
 * FX-01 "Fixture Hall" (docs/accesslens/08-accessibility-engine.md §12.1) — synthetic
 * demo data. Always `is_fixture = true`, named "Demo fixture …", and located in open
 * water in the Sea of Marmara so it can never be mistaken for a real building (06 §9).
 * Observations for these checkpoints arrive with the observation tables (Phase 02/03).
 */
import type { SeedPlace } from './pilot-file.js';

export const FX01_LOCATION = { lat: 40.85, lon: 28.85 } as const;

export const FX01: SeedPlace = {
  key: 'fixture:FX-01',
  name: 'Demo fixture · Fixture Hall (FX-01)',
  category: 'education',
  location: FX01_LOCATION,
  addressText: 'Demo fixture — not a real place',
  floors: [
    { levelIndex: 0, label: 'Ground floor' },
    { levelIndex: 1, label: 'First floor' },
    { levelIndex: 2, label: 'Second floor' },
  ],
  checkpoints: [
    {
      key: 'E1',
      type: 'entrance',
      name: 'E1 Main entrance (north)',
      isPrimaryEntrance: true,
      levelIndex: 0,
      location: { lat: FX01_LOCATION.lat + 0.0002, lon: FX01_LOCATION.lon },
    },
    {
      key: 'E2',
      type: 'entrance',
      name: 'E2 Side entrance (east)',
      levelIndex: 0,
      location: { lat: FX01_LOCATION.lat, lon: FX01_LOCATION.lon + 0.0003 },
    },
    { key: 'L1', type: 'elevator', name: 'L1 Lobby elevator', levelIndex: 0 },
    { key: 'C1', type: 'corridor', name: 'C1 Ground-floor corridor', levelIndex: 0 },
    { key: 'S1', type: 'seating_area', name: 'S1 Lobby seating', levelIndex: 0, onMainRoute: false },
    { key: 'RR1', type: 'restroom', name: 'RR1 Ground-floor restroom', levelIndex: 0, onMainRoute: false },
  ],
};
