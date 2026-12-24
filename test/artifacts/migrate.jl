# Runs `during` once the copy is written, like a request that arrives during a slow upload.
struct InterruptedStore <: DearDiary.AbstractArtifactStore
    store::DearDiary.FilesystemStore
    during::Function
end
DearDiary.backend_id(target::InterruptedStore) = DearDiary.backend_id(target.store)
function DearDiary.write_artifact(target::InterruptedStore, data::AbstractVector{UInt8})
    result = DearDiary.write_artifact(target.store, data)
    target.during()
    return result
end
function DearDiary.delete_artifact(target::InterruptedStore, uri::AbstractString)
    return DearDiary.delete_artifact(target.store, uri)
end

@testset verbose = true "migrate_artifacts!" begin
    @testset "refuses when target is InlineStore" begin
        result = mktempdir() do _
            inline_store = DearDiary.InlineStore()
            DearDiary.migrate_artifacts!(inline_store)
        end
        @test result.migrated == 0
        @test result.skipped == 0
        @test result.failed == 0
    end

    @testset "moves inline-backed rows to a filesystem target" begin
        mktempdir() do root
            DearDiary.initialize_database(; file_name="migrate_test.db")
            try
                user = DearDiary.get_user_by_username("default")
                project_id, _ = DearDiary.create_project(user.id, "Migrate Project")
                experiment_id, _ = DearDiary.create_experiment(
                    project_id, DearDiary.IN_PROGRESS, "Migrate Experiment"
                )

                # Seed two inline-backed resources (the current default for offline tests).
                payload_a = UInt8[0x01, 0x02, 0x03, 0x04]
                payload_b = UInt8[0xAA, 0xBB, 0xCC]
                id_a, _ = DearDiary.create_resource(experiment_id, "a", payload_a)
                id_b, _ = DearDiary.create_resource(experiment_id, "b", payload_b)

                target = DearDiary.FilesystemStore(root)
                result = DearDiary.migrate_artifacts!(target)

                @test result.migrated == 2
                @test result.skipped == 0
                @test result.failed == 0

                migrated_a = DearDiary.get_resource(id_a)
                migrated_b = DearDiary.get_resource(id_b)
                @test migrated_a.backend == "filesystem"
                @test migrated_b.backend == "filesystem"
                @test startswith("file://")(migrated_a.uri)
                @test startswith("file://")(migrated_b.uri)
                @test (isnothing(migrated_a.data)) || (isempty(migrated_a.data))

                # The bytes on disk match the original payloads.
                path_a = migrated_a.uri[(length("file://") + 1):end]
                path_b = migrated_b.uri[(length("file://") + 1):end]
                @test read(path_a) == payload_a
                @test read(path_b) == payload_b
                @test migrated_a.content_hash == (bytes2hex(SHA.sha256(payload_a)))
                @test migrated_b.content_hash == (bytes2hex(SHA.sha256(payload_b)))
            finally
                DearDiary.close_database()
                rm("migrate_test.db"; force=true)
            end
        end
    end

    @testset "second call is a no-op (idempotent)" begin
        mktempdir() do root
            DearDiary.initialize_database(; file_name="migrate_test.db")
            try
                user = DearDiary.get_user_by_username("default")
                project_id, _ = DearDiary.create_project(user.id, "Migrate Project")
                experiment_id, _ = DearDiary.create_experiment(
                    project_id, DearDiary.IN_PROGRESS, "Migrate Experiment"
                )
                DearDiary.create_resource(experiment_id, "a", UInt8[0x01])

                target = DearDiary.FilesystemStore(root)
                first = DearDiary.migrate_artifacts!(target)
                second = DearDiary.migrate_artifacts!(target)

                @test first.migrated == 1
                @test second.migrated == 0
            finally
                DearDiary.close_database()
                rm("migrate_test.db"; force=true)
            end
        end
    end

    @testset "a change made during the copy wins" begin
        mktempdir() do root
            DearDiary.initialize_database(; file_name="migrate_test.db")
            try
                user = DearDiary.get_user_by_username("default")
                project_id, _ = DearDiary.create_project(user.id, "Migrate Project")
                experiment_id, _ = DearDiary.create_experiment(
                    project_id, DearDiary.IN_PROGRESS, "Migrate Experiment"
                )
                files() = [name for (_, _, names) in walkdir(root) for name in names]

                replaced_id, _ = DearDiary.create_resource(experiment_id, "a", UInt8[0x01])
                target = InterruptedStore(
                    DearDiary.FilesystemStore(root),
                    () -> DearDiary.update_resource(
                        replaced_id, nothing, nothing, UInt8[0x02, 0x03]
                    ),
                )
                result = DearDiary.migrate_artifacts!(target)
                @test (result.migrated, result.skipped, result.failed) == (0, 1, 0)
                @test DearDiary.read_resource_data(replaced_id) == UInt8[0x02, 0x03]
                @test isempty(files())
                @test DearDiary.delete_resource(replaced_id)

                deleted_id, _ = DearDiary.create_resource(experiment_id, "b", UInt8[0x01])
                target = InterruptedStore(
                    DearDiary.FilesystemStore(root),
                    () -> DearDiary.delete_resource(deleted_id),
                )
                result = DearDiary.migrate_artifacts!(target)
                @test (result.migrated, result.skipped, result.failed) == (0, 1, 0)
                @test isnothing(DearDiary.get_resource(deleted_id))
                @test isempty(files())
            finally
                DearDiary.close_database()
                rm("migrate_test.db"; force=true)
            end
        end
    end
end
