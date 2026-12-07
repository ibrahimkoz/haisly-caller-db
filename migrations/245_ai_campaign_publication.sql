SET LOCAL lock_timeout='5s';
ALTER TABLE ai_campaign_runs ADD COLUMN mode text NOT NULL DEFAULT 'test' CHECK(mode IN ('test','live'));
ALTER TABLE ai_campaign_runs ADD COLUMN dispatch_id uuid;
ALTER TABLE ai_campaign_runs DROP CONSTRAINT ai_campaign_runs_state_check;
ALTER TABLE ai_campaign_runs ADD CONSTRAINT ai_campaign_runs_state_check CHECK(state IN ('published','scheduled','paused','expired','starting','accepted','unknown','rejected','stopped','completed'));
DROP INDEX ai_campaign_one_active;
CREATE UNIQUE INDEX ai_campaign_one_active ON ai_campaign_runs(tenant_id,campaign_id) WHERE state IN ('published','scheduled','paused','starting','accepted','unknown');
CREATE INDEX ai_campaign_schedule ON ai_campaign_runs(id) WHERE mode='live' AND state IN ('scheduled','accepted');
