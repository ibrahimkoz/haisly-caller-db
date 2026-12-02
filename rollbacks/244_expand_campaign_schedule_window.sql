-- Intentionally fails atomically if schedules outside the old window remain.
-- Reconcile those schedules explicitly before rolling back; never silently change them.
SET LOCAL lock_timeout='5s';
ALTER TABLE caller_campaign_versions DROP CONSTRAINT caller_campaign_versions_window;
ALTER TABLE caller_campaign_versions ADD CONSTRAINT caller_campaign_versions_window
 CHECK (window_start_minute >= 540 AND window_start_minute < window_end_minute AND window_end_minute <= 1200);
