SET LOCAL lock_timeout='5s';
ALTER TABLE ai_campaign_contacts
 ADD COLUMN session_id bigint UNIQUE REFERENCES ai_call_sessions(id),
 ADD COLUMN call_id bigint UNIQUE REFERENCES calls(id),
 ADD COLUMN calling_at timestamptz,
 ADD COLUMN finalized_payload jsonb,
 ADD COLUMN callback_task_id bigint REFERENCES follow_up_tasks(id),
 ADD COLUMN callback_payload jsonb,
 ADD COLUMN dnc_event_id bigint REFERENCES contact_change_events(id),
 ADD COLUMN dnc_payload jsonb;
