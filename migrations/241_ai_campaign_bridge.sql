SET LOCAL lock_timeout='5s';
CREATE TABLE ai_campaign_runs (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 public_id uuid NOT NULL DEFAULT gen_random_uuid() UNIQUE,
 tenant_id bigint NOT NULL REFERENCES tenants(id),
 campaign_id bigint NOT NULL,
 request_id uuid NOT NULL,
 caller_phone varchar(32) NOT NULL CHECK(caller_phone ~ '^\+[1-9][0-9]{7,14}$'),
 definition jsonb NOT NULL,
 state text NOT NULL DEFAULT 'starting' CHECK(state IN ('starting','accepted','unknown','rejected','stopped','completed')),
 created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(tenant_id, campaign_id, request_id), UNIQUE(tenant_id,id),
 FOREIGN KEY(tenant_id,campaign_id) REFERENCES caller_campaigns(tenant_id,id)
);
CREATE UNIQUE INDEX ai_campaign_one_active ON ai_campaign_runs(tenant_id,campaign_id) WHERE state IN ('starting','accepted','unknown');
CREATE TABLE ai_campaign_contacts (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 public_id uuid NOT NULL DEFAULT gen_random_uuid() UNIQUE,
 tenant_id bigint NOT NULL, run_id bigint NOT NULL, customer_id bigint NOT NULL,
 queued_at timestamptz NOT NULL,
 state text NOT NULL DEFAULT 'queued' CHECK(state IN ('queued','preparing','calling','completed','failed','skipped','canceled')),
 request_id uuid, contact jsonb, identity_revision integer,
 updated_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(run_id,customer_id), UNIQUE(run_id,request_id),
 FOREIGN KEY(tenant_id,run_id) REFERENCES ai_campaign_runs(tenant_id,id),
 FOREIGN KEY(tenant_id,customer_id) REFERENCES customers(tenant_id,id)
);
CREATE INDEX ai_campaign_fifo ON ai_campaign_contacts(run_id,queued_at,customer_id) WHERE state='queued';
