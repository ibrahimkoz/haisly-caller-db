SET LOCAL lock_timeout='5s';
ALTER TABLE caller_campaign_targets ALTER COLUMN customer_id DROP NOT NULL;
ALTER TABLE caller_dispatch_intents ALTER COLUMN customer_id DROP NOT NULL;
ALTER TABLE caller_inbound_bindings ALTER COLUMN customer_id DROP NOT NULL;
ALTER TABLE cases ALTER COLUMN customer_id DROP NOT NULL;
ALTER TABLE consent_records ALTER COLUMN customer_id DROP NOT NULL;
ALTER TABLE external_object_references ALTER COLUMN customer_id DROP NOT NULL;
ALTER TABLE follow_up_tasks ALTER COLUMN customer_id DROP NOT NULL;
ALTER TABLE handoff_requests ALTER COLUMN customer_id DROP NOT NULL;
ALTER TABLE leads ALTER COLUMN customer_id DROP NOT NULL;
ALTER TABLE workflow_runs ALTER COLUMN customer_id DROP NOT NULL;
ALTER TABLE ai_campaign_contacts ALTER COLUMN customer_id DROP NOT NULL;
ALTER TABLE customer_interactions ALTER COLUMN customer_id DROP NOT NULL;
ALTER TABLE contact_change_events ALTER COLUMN customer_id DROP NOT NULL;
DO $$ DECLARE r record; BEGIN
 FOR r IN SELECT conrelid::regclass AS tbl,conname FROM pg_constraint
 WHERE contype='f' AND confrelid='customers'::regclass LOOP
  IF r.tbl::text = ANY(ARRAY['customer_contacts','contact_list_members','contact_consents','contact_identity_revisions']) THEN
   EXECUTE format('ALTER TABLE %s DROP CONSTRAINT %I',r.tbl,r.conname);
   EXECUTE format('ALTER TABLE %s ADD CONSTRAINT %I FOREIGN KEY(customer_id,tenant_id) REFERENCES customers(id,tenant_id) ON DELETE CASCADE',r.tbl,r.conname);
  ELSE
   EXECUTE format('ALTER TABLE %s DROP CONSTRAINT %I',r.tbl,r.conname);
   EXECUTE format('ALTER TABLE %s ADD CONSTRAINT %I FOREIGN KEY(customer_id,tenant_id) REFERENCES customers(id,tenant_id) ON DELETE SET NULL (customer_id)',r.tbl,r.conname);
  END IF;
 END LOOP;
END $$;

-- Immutable history guards must allow the FK's customer-only detachment.
-- This exception cannot be used to change history or detach a living contact.
CREATE FUNCTION public.is_deleted_contact_detachment(old_row jsonb,new_row jsonb)
RETURNS boolean LANGUAGE sql VOLATILE AS $$
 SELECT pg_trigger_depth()>1
   AND old_row->>'customer_id' IS NOT NULL
   AND new_row->>'customer_id' IS NULL
   AND old_row-'customer_id'=new_row-'customer_id'
   AND NOT EXISTS(SELECT 1 FROM customers WHERE id=(old_row->>'customer_id')::bigint AND tenant_id=(old_row->>'tenant_id')::bigint)
$$;
DO $$ DECLARE r record; definition text; BEGIN
 FOR r IN SELECT DISTINCT p.oid FROM pg_trigger t JOIN pg_proc p ON p.oid=t.tgfoid
 JOIN pg_language l ON l.oid=p.prolang
 WHERE NOT t.tgisinternal AND l.lanname='plpgsql' AND t.tgrelid IN
 (SELECT conrelid FROM pg_constraint WHERE confrelid='customers'::regclass AND confdeltype='n') LOOP
  definition:=pg_get_functiondef(r.oid);
  definition:=regexp_replace(definition,'\mBEGIN\M', E'BEGIN\n IF TG_OP = ''UPDATE'' AND public.is_deleted_contact_detachment(to_jsonb(OLD),to_jsonb(NEW)) THEN RETURN NEW; END IF;\n','i');
  EXECUTE definition;
 END LOOP;
END $$;
-- Detached history retains its identity revision snapshot.
DO $$ DECLARE t text; BEGIN
 FOREACH t IN ARRAY ARRAY['cases','consent_records','external_object_references','follow_up_tasks','handoff_requests','leads','workflow_runs'] LOOP
  EXECUTE format('ALTER TABLE %I DROP CONSTRAINT %I',t,t||'_customer_revision_check');
  EXECUTE format('ALTER TABLE %I ADD CONSTRAINT %I CHECK ((customer_id IS NULL OR customer_identity_revision IS NOT NULL) AND (customer_identity_revision IS NULL OR customer_identity_revision>0))',t,t||'_customer_revision_check');
 END LOOP;
END $$;
ALTER TABLE caller_inbound_bindings DROP CONSTRAINT caller_inbound_bindings_check;
ALTER TABLE caller_inbound_bindings ADD CONSTRAINT caller_inbound_bindings_check CHECK(customer_id IS NULL OR identity_revision IS NOT NULL);
ALTER TABLE follow_up_tasks DROP CONSTRAINT follow_up_tasks_link_required_check;
ALTER TABLE follow_up_tasks ADD CONSTRAINT follow_up_tasks_link_required_check CHECK(call_id IS NOT NULL OR case_id IS NOT NULL OR customer_id IS NOT NULL OR lead_id IS NOT NULL OR caller_transfer_attempt_id IS NOT NULL OR customer_identity_revision IS NOT NULL);
