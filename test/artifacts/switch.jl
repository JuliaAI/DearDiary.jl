function artifact_config(backend, root, endpoint; bucket="bucket")
    return DearDiary.APIConfig(
        "127.0.0.1",
        UInt16(0),
        "switch_test.db",
        "secret",
        false,
        ["*"],
        backend,
        root,
        bucket,
        endpoint,
        "us-east-1",
        "key",
        "secret",
        false,
        "127.0.0.1",
        UInt16(0),
    )
end

# An S3 endpoint backed by a dictionary, so S3 rows go through the service layer.
function serve_test_bucket(objects::Dict{String,Vector{UInt8}})
    return HTTP.serve!("127.0.0.1", 0; listenany=true, verbose=-1) do request
        if request.method == "PUT"
            objects[request.target] = Vector{UInt8}(request.body)
            return HTTP.Response(200)
        elseif request.method == "DELETE"
            delete!(objects, request.target)
            return HTTP.Response(204)
        end
        haskey(objects, request.target) || return HTTP.Response(404)
        return HTTP.Response(200, objects[request.target])
    end
end

@testset verbose = true "artifacts after a storage switch" begin
    prior_config = DearDiary._DEARDIARY_APICONFIG
    objects = Dict{String,Vector{UInt8}}()
    server = serve_test_bucket(objects)
    endpoint = "http://127.0.0.1:$(HTTP.port(server))"
    root = mktempdir()

    configure(config) = (DearDiary._DEARDIARY_APICONFIG = config)
    files(dir=root) = [name for (_, _, names) in walkdir(dir) for name in names]
    stored_copies() = length(files()) + length(objects)

    v1 = Vector{UInt8}("first version")
    v2 = Vector{UInt8}("second version")

    DearDiary.initialize_database(; file_name="switch_test.db")
    try
        user = DearDiary.get_user_by_username("default")
        project_id, _ = DearDiary.create_project(user.id, "Switch Project")
        experiment_id, _ = DearDiary.create_experiment(
            project_id, DearDiary.IN_PROGRESS, "Switch Experiment"
        )
        backends = ("inline", "filesystem", "s3")

        @testset "$(before) to $(after)" for before in backends, after in backends
            configure(artifact_config(before, root, endpoint))
            id, _ = DearDiary.create_resource(experiment_id, "w.bin", v1)

            configure(artifact_config(after, root, endpoint))
            @test DearDiary.read_resource_data(id) == v1

            # Only new bytes move the artifact to the configured backend.
            @test DearDiary.update_resource(id, "renamed.bin", nothing, nothing) ===
                DearDiary.Updated
            @test DearDiary.get_resource(id).backend == before
            @test DearDiary.read_resource_data(id) == v1

            @test DearDiary.update_resource(id, nothing, nothing, v2) === DearDiary.Updated
            @test DearDiary.get_resource(id).backend == after
            @test stored_copies() == (after == "inline" ? 0 : 1)

            for configured in backends
                configure(artifact_config(configured, root, endpoint))
                @test DearDiary.read_resource_data(id) == v2
            end

            DearDiary.migrate_artifacts!(DearDiary.FilesystemStore(root))
            @test DearDiary.read_resource_data(id) == v2

            @test DearDiary.delete_resource(id)
            @test stored_copies() == 0
        end

        @testset "to another root or bucket" begin
            other_root = mktempdir()
            for (before, after) in (
                (
                    artifact_config("filesystem", other_root, endpoint),
                    artifact_config("filesystem", root, endpoint),
                ),
                (
                    artifact_config("s3", root, endpoint; bucket="old"),
                    artifact_config("s3", root, endpoint; bucket="new"),
                ),
            )
                configure(before)
                id, _ = DearDiary.create_resource(experiment_id, "w.bin", v1)
                old_uri = DearDiary.get_resource(id).uri

                configure(after)
                @test DearDiary.read_resource_data(id) == v1
                @test DearDiary.update_resource(id, nothing, nothing, v2) ===
                    DearDiary.Updated
                @test DearDiary.get_resource(id).uri != old_uri
                @test DearDiary.read_resource_data(id) == v2
                @test stored_copies() == 1
                @test DearDiary.delete_resource(id)
                @test stored_copies() == 0
            end
            @test isempty(files(other_root))
        end

        @testset "without any configuration" begin
            configure(artifact_config("filesystem", root, endpoint))
            file_id, _ = DearDiary.create_resource(experiment_id, "w.bin", v1)
            configure(artifact_config("s3", root, endpoint))
            object_id, _ = DearDiary.create_resource(experiment_id, "w.bin", v1)
            replaced_id, _ = DearDiary.create_resource(experiment_id, "w.bin", v1)

            configure(nothing)
            @test DearDiary.read_resource_data(file_id) == v1
            @test DearDiary.delete_resource(file_id)
            @test isempty(files())

            # The bucket cannot be reached, so the objects stay and their URIs are logged.
            @test_throws "DEARDIARY_ARTIFACT_S3_*" DearDiary.read_resource_data(object_id)
            uri = DearDiary.get_resource(object_id).uri
            @test_logs (:warn, r"were not removed") match_mode = :any begin
                @test DearDiary.delete_resource(object_id)
            end
            @test isnothing(DearDiary.get_resource(object_id))
            @test haskey(objects, replace(uri, "s3://" => "/"))

            @test_logs (:warn, r"were not removed") match_mode = :any begin
                @test DearDiary.update_resource(replaced_id, nothing, nothing, v2) ===
                    DearDiary.Updated
            end
            @test DearDiary.read_resource_data(replaced_id) == v2
            @test length(objects) == 2
        end

        @testset "a configured store that is down keeps the row" begin
            configure(artifact_config("s3", root, endpoint))
            id, _ = DearDiary.create_resource(experiment_id, "w.bin", v1)
            close(server)

            @test_throws HTTP.ConnectError DearDiary.delete_resource(id)
            @test DearDiary.get_resource(id) isa DearDiary.Resource

            configure(artifact_config("inline", root, endpoint))
            @test_logs (:warn, r"were not removed") match_mode = :any begin
                @test DearDiary.delete_resource(id)
            end
        end
    finally
        configure(prior_config)
        isopen(server) && close(server)
        DearDiary.close_database()
        rm("switch_test.db"; force=true)
    end
end
