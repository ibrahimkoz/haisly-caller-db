-- Deleted customer identities cannot be reconstructed from retained call records.
DO $$ BEGIN RAISE EXCEPTION 'Contact hard deletion is irreversible; restore a pre-migration backup or apply a forward migration.'; END $$;
