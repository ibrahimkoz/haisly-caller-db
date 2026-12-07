SET LOCAL lock_timeout='5s';
-- Refuse rollback while live publication records exist; do not discard their state.
DO $$ BEGIN IF EXISTS(SELECT 1 FROM ai_campaign_runs WHERE mode='live') THEN RAISE EXCEPTION 'Live campaign publications must be reconciled before rollback'; END IF; END $$;
DROP INDEX ai_campaign_schedule;
DROP INDEX ai_campaign_one_active;
ALTER TABLE ai_campaign_runs DROP CONSTRAINT ai_campaign_runs_state_check;
ALTER TABLE ai_campaign_runs ADD CONSTRAINT ai_campaign_runs_state_check CHECK(state IN ('starting','accepted','unknown','rejected','stopped','completed'));
CREATE UNIQUE INDEX ai_campaign_one_active ON ai_campaign_runs(tenant_id,campaign_id) WHERE state IN ('starting','accepted','unknown');
ALTER TABLE ai_campaign_runs DROP COLUMN dispatch_id, DROP COLUMN mode;
