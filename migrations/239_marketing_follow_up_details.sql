SET LOCAL lock_timeout='5s';
ALTER TABLE public.caller_marketing_result_revisions
 ADD COLUMN preferred_phone text CHECK(preferred_phone ~ '^\+[1-9][0-9]{7,14}$'),
 ADD COLUMN preferred_time text CHECK(char_length(preferred_time) BETWEEN 1 AND 500),
 ADD COLUMN conversation_summary text CHECK(char_length(conversation_summary) BETWEEN 1 AND 4000);
