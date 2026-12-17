ALTER TABLE public.notification_preferences
  DROP CONSTRAINT notification_preferences_user_channel_scope_unique,
  ADD CONSTRAINT notification_preferences_tenant_user_channel_scope_unique
    UNIQUE (tenant_id, user_id, channel, preference_scope);
