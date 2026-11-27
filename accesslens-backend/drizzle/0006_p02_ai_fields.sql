-- Phase 02: model output fields that 06 §4.6 did not list but the review flow needs (additive).
--   observations.ai_visibility   — the model's feature visibility (clearly_visible / partially_visible / uncertain);
--                                  null for manual observations. Shown in the findings tray, used for evaluation.
--   observations.ai_limitations  — the model's limitation codes (07 §5.3), e.g. partially_out_of_frame.
--   ai_analyses.scene_text_flagged — provider signal sceneTextLooksLikeInstructions (07 §5.3); never acted on,
--                                  recorded for red-team metrics and the SCENE_TEXT_IGNORED notice.
ALTER TABLE "observations" ADD COLUMN "ai_visibility" text;--> statement-breakpoint
ALTER TABLE "observations" ADD COLUMN "ai_limitations" text[] DEFAULT '{}'::text[] NOT NULL;--> statement-breakpoint
ALTER TABLE "observations" ADD CONSTRAINT "observations_ai_visibility_check" CHECK ("observations"."ai_visibility" IN ('clearly_visible', 'partially_visible', 'uncertain'));--> statement-breakpoint
ALTER TABLE "observations" ADD CONSTRAINT "observations_ai_limitations_check" CHECK ("observations"."ai_limitations" <@ ARRAY['partially_out_of_frame', 'occluded', 'low_light', 'glare_or_reflection', 'perspective_distortion', 'scale_not_determinable', 'far_away']::text[]);--> statement-breakpoint
ALTER TABLE "ai_analyses" ADD COLUMN "scene_text_flagged" boolean DEFAULT false NOT NULL;
