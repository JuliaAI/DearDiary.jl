"""
    MIGRATION_004_RESOURCE_BACKEND_REPAIR

Sets `backend` on every artifact to the store its `uri` points at. Replacing the content of
an artifact after a backend switch used to store the new `uri` and keep the old `backend`, so
the two could disagree. `uri` was always written together with the bytes, which makes it the
column to trust.
"""
const MIGRATION_004_RESOURCE_BACKEND_REPAIR = Migration(
    4,
    "resource_backend_repair",
    [
        "UPDATE resource SET backend = 'inline' WHERE uri = ''",
        "UPDATE resource SET backend = 'filesystem' WHERE uri LIKE 'file://%'",
        "UPDATE resource SET backend = 's3' WHERE uri LIKE 's3://%'",
    ],
)
