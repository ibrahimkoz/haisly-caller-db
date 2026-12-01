SET LOCAL lock_timeout='5s';
-- Preserve challenge/response proof; add a distinct trusted-observer proof for an
-- unsolicited, explicit request for HUMAN sales follow-up. Never an LLM endpoint.
DO $$ DECLARE c record; BEGIN
 FOR c IN SELECT conname FROM pg_constraint WHERE conrelid='public.caller_marketing_interest_confirmations'::regclass
 AND contype='c' AND (pg_get_constraintdef(oid) LIKE '%prompt_version%' OR pg_get_constraintdef(oid) LIKE '%prompt_completed_at%') LOOP
 EXECUTE format('ALTER TABLE public.caller_marketing_interest_confirmations DROP CONSTRAINT %I',c.conname);
 END LOOP;
END $$;
ALTER TABLE public.caller_marketing_interest_confirmations
 ADD CONSTRAINT marketing_confirmation_proof_version CHECK(prompt_version IN ('marketing-interest-v1','marketing-explicit-request-v1')),
 ADD CONSTRAINT marketing_confirmation_proof CHECK(COALESCE(
 (prompt_version='marketing-interest-v1' AND ((decision IS NULL AND prompt_event_ref IS NULL AND response_event_ref IS NULL AND prompt_completed_at IS NULL AND response_observed_at IS NULL AND resolved_at IS NULL)
 OR (decision IS NOT NULL AND prompt_event_ref IS NOT NULL AND response_event_ref IS NOT NULL AND prompt_event_ref<>response_event_ref AND prompt_completed_at IS NOT NULL AND response_observed_at IS NOT NULL AND resolved_at IS NOT NULL
 AND prompt_completed_at>=issued_at AND response_observed_at>prompt_completed_at AND resolved_at>=response_observed_at AND resolved_at<expires_at))) OR
 (prompt_version='marketing-explicit-request-v1' AND decision='granted' AND prompt_event_ref IS NULL AND prompt_completed_at IS NULL
  AND response_event_ref IS NOT NULL AND response_observed_at IS NOT NULL AND resolved_at IS NOT NULL
  AND response_observed_at<=resolved_at AND response_observed_at>=resolved_at-interval '5 minutes'
  AND resolved_at<expires_at),false));
CREATE OR REPLACE FUNCTION public.guard_marketing_interest_confirmation() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF TG_OP='DELETE' THEN RAISE EXCEPTION 'Marketing confirmation history is immutable' USING ERRCODE='23514'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('caller-contact:'||NEW.tenant_id::text,0));
 IF TG_OP='UPDATE' THEN
  IF OLD.decision IS NOT NULL OR ROW(NEW.id,NEW.public_id,NEW.tenant_id,NEW.result_id,NEW.runtime_binding_id,NEW.subject,NEW.request,NEW.language,NEW.prompt,NEW.prompt_version,NEW.intent_digest,NEW.issued_at,NEW.expires_at)
   IS DISTINCT FROM ROW(OLD.id,OLD.public_id,OLD.tenant_id,OLD.result_id,OLD.runtime_binding_id,OLD.subject,OLD.request,OLD.language,OLD.prompt,OLD.prompt_version,OLD.intent_digest,OLD.issued_at,OLD.expires_at)
   OR NEW.decision IS NULL OR clock_timestamp()>=OLD.expires_at THEN
   RAISE EXCEPTION 'Marketing confirmation requires an unchanged unexpired challenge' USING ERRCODE='23514';
  END IF;
 END IF;
 PERFORM r.id FROM public.caller_marketing_result_revisions r
 JOIN public.caller_runtime_release_bindings b ON b.id=r.runtime_binding_id AND b.tenant_id=r.tenant_id
 JOIN public.caller_dispatch_intents d ON d.id=b.dispatch_id AND d.tenant_id=b.tenant_id
 JOIN public.call_sessions s ON s.id=b.call_session_id AND s.tenant_id=b.tenant_id
 JOIN public.calls c ON c.id=s.call_id AND c.tenant_id=s.tenant_id
 JOIN public.caller_campaign_snapshots snap ON snap.id=r.snapshot_id AND snap.tenant_id=r.tenant_id
 JOIN public.customers person ON person.id=d.customer_id AND person.tenant_id=d.tenant_id
 WHERE r.id=NEW.result_id AND r.tenant_id=NEW.tenant_id AND r.runtime_binding_id=NEW.runtime_binding_id
 AND r.outcome='interested' AND r.connection_outcome='human' AND r.request=NEW.request
 AND snap.document->>'campaign_type'='marketing' AND snap.document->>'name'=NEW.subject AND snap.document->>'language'=NEW.language
 AND d.state='accepted' AND s.status='active' AND s.ended_at IS NULL
 AND c.status='in_progress' AND c.ended_at IS NULL AND c.direction='outbound' AND c.provider_call_id=d.provider_call_ref
 AND person.identity_revision=d.identity_revision AND person.archived_at IS NULL
 AND NOT EXISTS(SELECT 1 FROM public.caller_marketing_result_revisions later WHERE later.tenant_id=r.tenant_id AND later.target_id=r.target_id AND later.snapshot_id=r.snapshot_id AND later.version>r.version)
 AND NOT EXISTS(SELECT 1 FROM public.caller_marketing_interest_confirmations settled WHERE settled.tenant_id=r.tenant_id AND settled.result_id=r.id AND settled.decision IS NOT NULL)
 FOR SHARE OF r,b,d,s,c,snap,person;
 IF NOT FOUND THEN RAISE EXCEPTION 'Marketing confirmation must match current human interest in its active call' USING ERRCODE='23514'; END IF;
 IF TG_OP='INSERT' THEN
  IF NEW.prompt_version='marketing-explicit-request-v1' THEN
   IF NEW.decision IS DISTINCT FROM 'granted' OR NEW.response_observed_at IS NULL
    OR NEW.response_observed_at>clock_timestamp() OR NEW.response_observed_at<clock_timestamp()-interval '5 minutes'
    OR NOT EXISTS(SELECT 1 FROM public.caller_marketing_result_revisions r WHERE r.id=NEW.result_id AND r.tenant_id=NEW.tenant_id
      AND r.observation_phase='active' AND r.evidence_reference=NEW.response_event_ref AND r.observed_at=NEW.response_observed_at)
   THEN RAISE EXCEPTION 'Explicit request must match fresh active human result evidence' USING ERRCODE='23514'; END IF;
   NEW.resolved_at:=clock_timestamp();
  ELSIF NEW.decision IS NOT NULL THEN RAISE EXCEPTION 'Marketing confirmation must start unresolved' USING ERRCODE='23514'; END IF;
  NEW.issued_at:=clock_timestamp(); NEW.expires_at:=NEW.issued_at+interval '5 minutes';
 ELSE NEW.resolved_at:=clock_timestamp(); END IF;
 RETURN NEW;
END $$;
