import { Controller, Get, Header } from '@nestjs/common';
import type { Catalog } from '@accesslens/contracts';
import {
  CATALOG_VERSION,
  CHECKPOINT_TYPES,
  ENGINE_VERSION,
  FEATURE_TYPE_DEFINITIONS,
  MITIGATIONS,
  PROFILE_SCHEMA_VERSION,
  REFERENCE_VALUES,
  REQUIREMENTS,
  TEMPLATES,
} from '@accesslens/engine';

/** Built once: the catalog is static per deployment (catalogVersion changes need a release, 08 §11). */
export const CATALOG: Catalog = {
  catalogVersion: CATALOG_VERSION,
  engineVersion: ENGINE_VERSION,
  profileSchemaVersion: PROFILE_SCHEMA_VERSION,
  requirements: REQUIREMENTS.map((r) => ({
    id: r.id,
    scope: r.scope,
    parameters: [...r.parameters],
    group: r.group,
    labelKey: r.labelKey,
    defaultLabel: r.defaultLabel,
  })),
  templates: TEMPLATES.map((t) => ({
    key: t.key,
    labelKey: t.labelKey,
    defaultLabel: t.defaultLabel,
    settings: { ...t.settings },
    parameters: {
      ...t.parameters,
      acceptedEntryDoorOperations: t.parameters.acceptedEntryDoorOperations ? [...t.parameters.acceptedEntryDoorOperations] as Catalog['templates'][number]['parameters']['acceptedEntryDoorOperations'] : null,
    },
  })),
  featureTypes: FEATURE_TYPE_DEFINITIONS.map((f) => ({ key: f.key, temporalClass: f.temporalClass, attributes: [...f.attributes] })),
  checkpointTypes: [...CHECKPOINT_TYPES],
  mitigations: MITIGATIONS.map((m) => ({ key: m.key, appliesTo: [...m.appliesTo], labelKey: m.labelKey, defaultLabel: m.defaultLabel })),
  referenceValues: REFERENCE_VALUES.map((v) => ({ ...v })),
};

@Controller('catalog')
export class CatalogController {
  /** getCatalog — versioned, identical for every caller. */
  @Get()
  @Header('Cache-Control', 'private, max-age=3600')
  get(): Catalog {
    return CATALOG;
  }
}
