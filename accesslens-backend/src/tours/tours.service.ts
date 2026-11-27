/**
 * AccessView tours (07 §4.9, 09 §6). Rules enforced here (06 §5 service-layer rules):
 * - Published tours are readable by every signed-in user; drafts and archived versions only by their author.
 * - A published tour's hotspots point to published observations of the same place.
 * - Restroom stops are published only after the contributor's explicit manual review.
 * - Fixture tours are never served in production and are always flagged `isFixture`.
 * - Tour links never carry suitability: they are not traversability evidence (09 §6.4).
 */
import { Inject, Injectable } from '@nestjs/common';
import {
  ANCHOR_KIND_FOR_PROJECTION,
  type CreateHotspotRequest,
  type CreateTourLinkRequest,
  type CreateTourNodeRequest,
  type CreateTourRequest,
  ObservationAttributes,
  filterAttributes,
  type FeatureType,
  type Hotspot,
  type PublicationState,
  type PublishTourRequest,
  type TourAnchor,
  type TourDetail,
  type TourItemCreated,
  type TourKind,
  type TourLink,
  type TourList,
  type TourNode,
  type TourNodeProjection,
  type TourPublishProblem,
  type TourStatus,
  type TourSummary,
  type CheckpointType,
  TOUR_MAX_NODES,
} from '@accesslens/contracts';
import type { AuthUser } from '../auth/auth-user.js';
import { CheckpointsRepository } from '../checkpoints/checkpoints.repository.js';
import { CheckpointsService } from '../checkpoints/checkpoints.service.js';
import { requireContributor } from '../checkpoints/contributor.js';
import { ProblemException, ValidationProblemException } from '../common/problem/problem.js';
import { APP_CONFIG, type AppConfig } from '../config/config.js';
import { MediaUrlSigner } from '../media/uploads.signing.js';
import { PlacesRepository } from '../places/places.repository.js';
import { inReadingOrder } from './tour-order.js';
import { type HotspotRow, type LinkRow, type TourRow, ToursRepository } from './tours.repository.js';

/** Media kind each projection needs (09 §6.5). */
const MEDIA_KIND_FOR_PROJECTION: Record<TourNodeProjection, string> = {
  flat: 'photo',
  equirectangular: 'panorama_equirect',
  cylindrical_partial: 'panorama_equirect',
};
/** Tour kind each projection belongs to. */
const TOUR_KIND_FOR_PROJECTION: Record<TourNodeProjection, TourKind> = {
  flat: 'photo_walkthrough',
  equirectangular: 'panorama_360',
  cylindrical_partial: 'panorama_360',
};

const iso = (d: Date | null) => (d ? d.toISOString() : null);

@Injectable()
export class ToursService {
  constructor(
    private readonly repo: ToursRepository,
    private readonly placesRepo: PlacesRepository,
    private readonly checkpoints: CheckpointsService,
    private readonly checkpointsRepo: CheckpointsRepository,
    private readonly signer: MediaUrlSigner,
    @Inject(APP_CONFIG) private readonly config: AppConfig,
  ) {}

  private get includeFixtures(): boolean {
    return this.config.APP_ENV !== 'production';
  }

  // ── Reads ──────────────────────────────────────────────────────────────────

  async listForPlace(placeId: string): Promise<TourList> {
    await this.checkpoints.visiblePlace(placeId);
    const rows = await this.repo.publishedOf(placeId, this.includeFixtures);
    return { items: rows.map((r) => this.toSummary(r, r.stop_count)) };
  }

  async get(user: AuthUser, tourId: string): Promise<TourDetail> {
    const tour = await this.readableTour(user, tourId);
    return this.detail(tour, user);
  }

  /** Published → everyone; draft/archived → author only. Others get 404 (no existence leak). */
  private async readableTour(user: AuthUser, tourId: string): Promise<TourRow> {
    const tour = await this.repo.findTour(tourId);
    if (!tour || (tour.is_fixture && !this.includeFixtures)) throw new ProblemException('not_found', 'No such tour.');
    if (tour.status !== 'published' && tour.created_by !== user.id) throw new ProblemException('not_found', 'No such tour.');
    if (!(await this.placesRepo.findById(tour.place_id, this.includeFixtures))) {
      throw new ProblemException('not_found', 'No such tour.');
    }
    return tour;
  }

  private toSummary(t: TourRow, stopCount: number): TourSummary {
    return {
      id: t.id,
      placeId: t.place_id,
      kind: t.kind as TourKind,
      title: t.title,
      status: t.status as TourStatus,
      version: t.version,
      stopCount,
      publishedAt: iso(t.published_at),
      isFixture: t.is_fixture,
    };
  }

  private async detail(tour: TourRow, viewer: AuthUser): Promise<TourDetail> {
    const [nodes, links, hotspots] = await Promise.all([
      this.repo.nodesOf(tour.id),
      this.repo.linksOf(tour.id),
      this.repo.hotspotsOf(tour.id),
    ]);
    const isAuthorView = tour.created_by === viewer.id && tour.status !== 'published';
    const sortIndexOf = new Map(nodes.map((n) => [n.id, n.sort_index]));
    const stopCount = nodes.length;

    const outNodes: TourNode[] = nodes.map((n, i) => {
      const nodeHotspots = inReadingOrder(
        hotspots
          .filter((h) => h.node_id === n.id)
          // In a published tour, a hotspot whose observation is no longer published disappears.
          .filter((h) => h.kind !== 'observation' || h.obs_visibility === 'published' || isAuthorView),
      ).map((h) => toHotspot(h, tour.is_fixture));
      const nodeLinks = links
        .filter((l) => l.from_node_id === n.id)
        .sort((a, b) => (sortIndexOf.get(a.to_node_id) ?? 0) - (sortIndexOf.get(b.to_node_id) ?? 0) || cmp(a.id, b.id))
        .map(toLink);
      const display = this.signer.readUrl(n.media_id, 'display');
      const thumb = this.signer.readUrl(n.media_id, 'thumb');
      return {
        id: n.id,
        sortIndex: n.sort_index,
        caption: n.caption,
        checkpoint:
          n.checkpoint_id && n.checkpoint_type && n.checkpoint_name
            ? { id: n.checkpoint_id, type: n.checkpoint_type as CheckpointType, name: n.checkpoint_name }
            : null,
        floorLabel: n.floor_label,
        projection: n.projection as TourNodeProjection,
        initialYawDeg: n.initial_yaw_deg,
        initialPitchDeg: n.initial_pitch_deg,
        horizontalFovDeg: n.horizontal_fov_deg,
        northOffsetDeg: n.north_offset_deg,
        media: {
          mediaId: n.media_id,
          url: display.url,
          thumbnailUrl: thumb.url,
          width: n.media_width ?? 1,
          height: n.media_height ?? 1,
          expiresAt: display.expiresAt.toISOString(),
        },
        hotspots: nodeHotspots,
        links: nodeLinks,
        summary: {
          stopNumber: i + 1,
          stopCount,
          observationHotspotCount: nodeHotspots.filter((h) => h.kind === 'observation').length,
          infoHotspotCount: nodeHotspots.filter((h) => h.kind === 'info').length,
          exitCount: nodeLinks.length,
        },
      };
    });

    return {
      id: tour.id,
      placeId: tour.place_id,
      placeName: tour.place_name,
      kind: tour.kind as TourKind,
      title: tour.title,
      status: tour.status as TourStatus,
      version: tour.version,
      startNodeId: tour.start_node_id ?? nodes[0]?.id ?? null,
      capturePermission: tour.capture_permission,
      publishedAt: iso(tour.published_at),
      isFixture: tour.is_fixture,
      nodes: outNodes,
    };
  }

  // ── Authoring ──────────────────────────────────────────────────────────────

  async create(user: AuthUser, body: CreateTourRequest): Promise<TourDetail> {
    requireContributor(user);
    const place = await this.checkpoints.visiblePlace(body.placeId);
    if (place.status !== 'active') throw new ProblemException('conflict', 'The place is not active.');
    const id = await this.repo.insertTour({
      placeId: place.id,
      kind: body.kind,
      title: body.title,
      version: await this.repo.nextVersion(place.id, body.kind),
      capturePermission: body.capturePermission,
      isFixture: place.is_fixture,
      createdBy: user.id,
    });
    return this.get(user, id);
  }

  /** The caller's own draft (404 for others, 409 when no longer a draft). */
  private async ownDraft(user: AuthUser, tourId: string): Promise<TourRow> {
    requireContributor(user);
    const tour = await this.readableTour(user, tourId);
    if (tour.created_by !== user.id) throw new ProblemException('forbidden', 'Only the author can edit this tour.');
    if (tour.status !== 'draft') {
      throw new ProblemException('conflict', 'Only draft tours can be edited; editing a published tour needs a new version.');
    }
    return tour;
  }

  async addNode(user: AuthUser, tourId: string, body: CreateTourNodeRequest): Promise<TourItemCreated> {
    const tour = await this.ownDraft(user, tourId);
    if (TOUR_KIND_FOR_PROJECTION[body.projection] !== tour.kind) {
      throw new ValidationProblemException([
        { pointer: '/body/projection', message: `a ${tour.kind} tour cannot have ${body.projection} stops` },
      ]);
    }
    const media = await this.repo.findMedia(body.mediaId);
    if (!media || media.owner_id !== user.id || media.deleted_at) throw new ProblemException('not_found', 'No such media.');
    if (media.kind !== MEDIA_KIND_FOR_PROJECTION[body.projection]) {
      throw new ValidationProblemException([
        { pointer: '/body/mediaId', message: `must be a ${MEDIA_KIND_FOR_PROJECTION[body.projection]} upload` },
      ]);
    }
    if (media.status !== 'ready') throw new ProblemException('conflict', 'The media upload is not complete.');

    let floorId: string | null = null;
    if (body.checkpointId) {
      const [cp] = await this.checkpointsRepo.activeCheckpointsIn(tour.place_id, [body.checkpointId]);
      if (!cp) throw new ProblemException('not_found', 'The checkpoint is not an active checkpoint of this place.');
      floorId = cp.floor_id;
    }
    const max = await this.repo.maxSortIndex(tour.id);
    if (max !== null && (await this.repo.nodesOf(tour.id)).length >= TOUR_MAX_NODES) {
      throw new ProblemException('conflict', `A tour can have at most ${TOUR_MAX_NODES} stops.`);
    }
    try {
      const id = await this.repo.insertNode({
        tourId: tour.id,
        checkpointId: body.checkpointId ?? null,
        floorId,
        mediaId: media.id,
        projection: body.projection,
        caption: body.caption,
        sortIndex: body.sortIndex ?? (max === null ? 0 : max + 1),
        initialYawDeg: body.initialYawDeg ?? 0,
        initialPitchDeg: body.initialPitchDeg ?? 0,
        horizontalFovDeg: body.horizontalFovDeg ?? null,
        northOffsetDeg: body.northOffsetDeg ?? null,
      });
      return { id };
    } catch (e) {
      if ((e as { constraint?: string }).constraint === 'tour_nodes_tour_id_sort_index_unique') {
        throw new ProblemException('conflict', 'Another stop already has this sortIndex.');
      }
      throw e;
    }
  }

  private async nodeOf(tourId: string, nodeId: string, pointer: string) {
    const node = await this.repo.findNode(tourId, nodeId);
    if (!node) throw new ValidationProblemException([{ pointer, message: 'is not a stop of this tour' }]);
    return node;
  }

  private checkAnchor(projection: TourNodeProjection, anchor: TourAnchor, pointer: string): void {
    const want = ANCHOR_KIND_FOR_PROJECTION[projection];
    if (anchor.kind !== want) {
      throw new ValidationProblemException([{ pointer, message: `a ${projection} stop needs a ${want} anchor` }]);
    }
  }

  async addLink(user: AuthUser, tourId: string, body: CreateTourLinkRequest): Promise<TourItemCreated> {
    const tour = await this.ownDraft(user, tourId);
    if (body.fromNodeId === body.toNodeId) {
      throw new ValidationProblemException([{ pointer: '/body/toNodeId', message: 'must differ from fromNodeId' }]);
    }
    const from = await this.nodeOf(tour.id, body.fromNodeId, '/body/fromNodeId');
    await this.nodeOf(tour.id, body.toNodeId, '/body/toNodeId');
    this.checkAnchor(from.projection, body.anchor, '/body/anchor');
    if (body.checkpointConnectionId) {
      const conn = await this.checkpointsRepo.findConnection(body.checkpointConnectionId);
      if (!conn || conn.place_id !== tour.place_id) {
        throw new ProblemException('not_found', 'The connection does not belong to this place.');
      }
    }
    const id = await this.repo.insertLink({
      tourId: tour.id,
      fromNodeId: body.fromNodeId,
      toNodeId: body.toNodeId,
      label: body.label,
      anchor: body.anchor,
      checkpointConnectionId: body.checkpointConnectionId ?? null,
    });
    if (!id) throw new ProblemException('conflict', 'A link between these stops already exists.');
    return { id };
  }

  async addHotspot(user: AuthUser, tourId: string, body: CreateHotspotRequest): Promise<TourItemCreated> {
    const tour = await this.ownDraft(user, tourId);
    const node = await this.nodeOf(tour.id, body.nodeId, '/body/nodeId');
    this.checkAnchor(node.projection, body.anchor, '/body/anchor');
    let observationId: string | null = null;
    if (body.kind === 'observation') {
      if (!body.observationId) {
        throw new ValidationProblemException([{ pointer: '/body/observationId', message: 'required for an observation hotspot' }]);
      }
      const obs = await this.repo.findObservation(body.observationId);
      // Others' unpublished observations are invisible (404); own drafts may be linked and published later.
      if (!obs || (obs.visibility !== 'published' && obs.created_by !== user.id)) {
        throw new ProblemException('not_found', 'No such observation.');
      }
      if (obs.place_id !== tour.place_id) {
        throw new ValidationProblemException([{ pointer: '/body/observationId', message: 'must be an observation of the same place' }]);
      }
      observationId = obs.id;
    } else {
      if (body.observationId) {
        throw new ValidationProblemException([{ pointer: '/body/observationId', message: 'an info hotspot has no observation' }]);
      }
      if (!body.label) throw new ValidationProblemException([{ pointer: '/body/label', message: 'required for an info hotspot' }]);
    }
    const id = await this.repo.insertHotspot({
      nodeId: node.id,
      kind: body.kind,
      observationId,
      anchor: body.anchor,
      label: body.label ?? null,
      createdBy: user.id,
    });
    return { id };
  }

  /** Publish checks (07 §4.9, 09 §6.3 step 6); all problems are reported at once. */
  async publish(user: AuthUser, tourId: string, body: PublishTourRequest): Promise<TourDetail> {
    const draft = await this.ownDraft(user, tourId);
    await this.repo.transaction(async (client) => {
      const tour = await this.repo.findTour(draft.id, client, true);
      const problems: Array<{ pointer: string; message: TourPublishProblem }> = [];
      if (!tour || tour.status !== 'draft') {
        problems.push({ pointer: '/tour', message: 'tour_not_draft' });
        throw publishConflict(problems);
      }
      const nodes = await this.repo.nodesOf(tour.id, client);
      const hotspots = await this.repo.hotspotsOf(tour.id, client);
      if (nodes.length === 0) problems.push({ pointer: '/tour/nodes', message: 'tour_has_no_nodes' });
      nodes.forEach((n, i) => {
        if (n.media_status !== 'ready') problems.push({ pointer: `/tour/nodes/${i}/media`, message: 'media_not_ready' });
        if (!n.media_metadata_stripped) {
          problems.push({ pointer: `/tour/nodes/${i}/media`, message: 'media_not_metadata_stripped' });
        }
        if (n.checkpoint_type === 'restroom' && body.restroomImagesReviewed !== true) {
          problems.push({ pointer: `/tour/nodes/${i}/media`, message: 'restroom_images_not_reviewed' });
        }
        hotspots
          .filter((h) => h.node_id === n.id && h.kind === 'observation')
          .forEach((h) => {
            const pointer = `/tour/nodes/${i}/hotspots/${h.id}`;
            if (h.obs_visibility !== 'published') problems.push({ pointer, message: 'hotspot_observation_not_published' });
            else if (h.obs_place_id !== tour.place_id) problems.push({ pointer, message: 'hotspot_observation_other_place' });
          });
      });
      if (problems.length > 0) throw publishConflict(problems);
      await this.repo.publish(client, {
        id: tour.id,
        placeId: tour.place_id,
        kind: tour.kind,
        startNodeId: nodes[0]!.id,
        mediaIds: nodes.map((n) => n.media_id),
      });
    });
    return this.get(user, tourId);
  }
}

function publishConflict(problems: Array<{ pointer: string; message: string }>): ProblemException {
  return new ProblemException('conflict', 'The tour cannot be published yet; see errors.', { errors: problems });
}

function cmp(a: string, b: string): number {
  return a < b ? -1 : a > b ? 1 : 0;
}

function toLink(l: LinkRow): TourLink {
  return {
    id: l.id,
    toNodeId: l.to_node_id,
    label: l.label,
    anchor: l.anchor,
    checkpointConnectionId: l.checkpoint_connection_id,
    connectionMode: (l.connection_mode as TourLink['connectionMode']) ?? null,
  };
}

/** Observations shown inside a fixture tour are always labelled as fixture data. */
function toHotspot(h: HotspotRow, inFixtureTour: boolean): Hotspot {
  return {
    id: h.id,
    kind: h.kind as Hotspot['kind'],
    anchor: h.anchor,
    label: h.label_override,
    observation:
      h.kind === 'observation' && h.observation_id && h.obs_feature_type && h.obs_observed_at
        ? {
            id: h.observation_id,
            featureType: h.obs_feature_type as FeatureType,
            // Only the documented attribute keys leave the server (unknown keys are stripped).
            attributes: filterAttributes(
              h.obs_feature_type as FeatureType,
              ObservationAttributes.safeParse(h.obs_attributes ?? {}).data ?? {},
            ),
            checkpointId: h.obs_checkpoint_id,
            verificationLevel: (h.obs_verification_level ?? 'none') as NonNullable<Hotspot['observation']>['verificationLevel'],
            publicationState: (h.obs_visibility ?? 'private') as PublicationState,
            observedAt: h.obs_observed_at.toISOString(),
            publishedAt: iso(h.obs_published_at),
            isFixture: (h.obs_is_fixture ?? false) || inFixtureTour,
          }
        : null,
  };
}

