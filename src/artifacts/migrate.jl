"""
    MigrateArtifactsResult

Return value of [`migrate_artifacts!`](@ref).

Fields
- `migrated::Int64`: Number of rows successfully moved off the inline backend.
- `skipped::Int64`: Number of rows that another request moved, replaced, or deleted during
  the pass. Their newer state is kept, and a row that is still inline moves on the next pass.
- `failed::Int64`: Number of rows where the move could not be completed. Each failure is
  logged via `@error` so the operator can inspect the offending row.
"""
struct MigrateArtifactsResult
    migrated::Int64
    skipped::Int64
    failed::Int64
end

"""
    migrate_artifacts!(target::AbstractArtifactStore = current_artifact_store())::MigrateArtifactsResult

Walk every [`Resource`](@ref) row whose bytes are inline, replay them through `target`, and
update the row to point at the new artifact. Use this for one-shot backfill after switching
`DEARDIARY_ARTIFACT_BACKEND` away from `"inline"`:

```julia
using DearDiary
DearDiary.run(; env_file=".env")
DearDiary.migrate_artifacts!()   # uses the now-configured target store
```

The migration is **idempotent and restartable**: rows that have already been migrated are no
longer inline, so subsequent passes leave them alone. A row that fails (e.g. S3 returns 503)
is left untouched, so re-running the function picks up where it stopped. The server can stay
in use meanwhile: an artifact that is replaced while its bytes are being copied keeps the new
content.

Refuses to do anything when `target` is itself a [`InlineStore`](@ref): there is nowhere to
move the bytes to.

# Arguments
- `target::AbstractArtifactStore`: Destination store. Defaults to the server's currently
  configured store.

# Returns
A [`MigrateArtifactsResult`](@ref) summarising the pass.
"""
function migrate_artifacts!(
    target::AbstractArtifactStore=current_artifact_store()
)::MigrateArtifactsResult
    if target isa InlineStore
        @warn "migrate_artifacts!: target is InlineStore, nothing to do"
        return MigrateArtifactsResult(0, 0, 0)
    end

    db = get_database()
    ids = execute_query(
        db, "SELECT id FROM resource WHERE uri = '' ORDER BY created_date"
    ) do rows
        [row.id for row in Tables.namedtupleiterator(rows)]
    end

    target_backend = backend_id(target)
    migrated = 0
    skipped = 0
    failed = 0

    for id in ids
        resource = fetch(Resource, id)
        if (isnothing(resource)) || !(isempty(resource.uri))
            skipped += 1
            continue
        end

        bytes = (isnothing(resource.data)) ? UInt8[] : (Vector{UInt8}(resource.data))
        try
            write_result = write_artifact(target, bytes)
            # Commit the move in a single UPDATE: flip the backend, point at the new URI,
            # blank out the inline bytes (an empty BLOB), and stamp the metadata columns. It
            # matches only while the row still holds the bytes that were copied.
            moved = execute_query(
                db,
                """
                UPDATE resource
                SET backend = :backend,
                    uri = :uri,
                    size_bytes = :size_bytes,
                    content_hash = :content_hash,
                    data = :data,
                    updated_date = :updated_date
                WHERE id = :id AND uri = '' AND content_hash = :copied_hash
                """,
                (
                    backend=target_backend,
                    uri=write_result.uri,
                    size_bytes=write_result.size_bytes,
                    content_hash=write_result.content_hash,
                    data=UInt8[],
                    updated_date=(string(now())),
                    id=id,
                    copied_hash=resource.content_hash,
                ),
            ) do result
                first(Tables.namedtupleiterator(result)).Count == 1
            end
            if moved
                migrated += 1
            else
                delete_artifact(target, write_result.uri)
                skipped += 1
            end
        catch err
            @error "migrate_artifacts!: failed for resource $(id)" exception = err
            failed += 1
        end
    end

    @info(
        "migrate_artifacts! complete",
        migrated = migrated,
        skipped = skipped,
        failed = failed,
        target = target_backend,
    )
    return MigrateArtifactsResult(migrated, skipped, failed)
end
