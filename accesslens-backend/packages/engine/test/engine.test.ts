import { describe, expect, it } from 'vitest';
import { CATALOG_VERSION, ENGINE_VERSION, engineInfo } from '../src/index.js';

describe('engine skeleton', () => {
  it('reports its versions', () => {
    expect(engineInfo()).toEqual({ engineVersion: ENGINE_VERSION, catalogVersion: CATALOG_VERSION });
  });
});
