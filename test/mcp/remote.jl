@with_deardiary_test_db begin
    @testset verbose = true "mcp over a remote server" begin
        url = "http://127.0.0.1:9000"
        backend = DearDiary.MCPRemoteBackend(DearDiary.connect(url), url, nothing, nothing)
        specs = Dict(spec.name => spec for spec in DearDiary.mcp_tool_specs())
        call(name, args::Pair...) =
            DearDiary.mcp_call(specs[name], backend, Dict{String,Any}(args...))
        result(name, args::Pair...) = call(name, args...).result

        project_id = result("create_project", "name" => "Remote", "description" => "d")["project"]["id"]
        finished_id = result(
            "create_experiment",
            "project_id" => project_id,
            "name" => "Finished Experiment",
            "status" => "FINISHED",
        )["experiment"]["id"]
        @test result("get_experiment", "experiment_id" => finished_id)["status"] ==
            "FINISHED"
        outcome = call("create_iteration", "experiment_id" => finished_id)
        @test outcome.is_error
        @test occursin("not IN_PROGRESS", outcome.result["error"])
        experiment_id = result(
            "create_experiment", "project_id" => project_id, "name" => "Remote Experiment"
        )["experiment"]["id"]
        iteration_id = result("create_iteration", "experiment_id" => experiment_id)["iteration"]["id"]

        @testset "every page is read" begin
            # More points than one REST page holds, so the tools must walk every page.
            for step in 1:250
                DearDiary.create_metric(iteration_id, "loss", 1 / step; step=step)
            end
            points = result(
                "get_metric_history", "iteration_id" => iteration_id, "key" => "loss"
            )["points"]
            @test length(points) == 250
            @test last(points)["step"] == 250
        end

        @testset "child iterations" begin
            @test isempty(
                result("get_iteration", "iteration_id" => iteration_id)["child_iteration_ids"],
            )
            child_id = result(
                "create_iteration",
                "experiment_id" => experiment_id,
                "parent_iteration_id" => iteration_id,
            )["iteration"]["id"]
            outcome = call("get_iteration", "iteration_id" => iteration_id)
            @test !outcome.is_error
            @test outcome.result["child_iteration_ids"] == [child_id]
        end

        @testset "writes go through the client" begin
            parameters = Dict{String,Any}("lr" => 0.01, "optimizer" => "adam")
            @test length(
                result(
                    "log_parameters",
                    "iteration_id" => iteration_id,
                    "parameters" => parameters,
                )["parameter_ids"],
            ) == 2
            metrics = Dict{String,Any}("acc" => 0.9)
            @test length(
                result(
                    "log_metrics",
                    "iteration_id" => iteration_id,
                    "metrics" => metrics,
                    "step" => 1,
                )["metric_ids"],
            ) == 1
            artifact = result(
                "create_artifact",
                "experiment_id" => experiment_id,
                "name" => "notes.txt",
                "content" => "hello",
                "description" => "remote",
            )["artifact"]
            @test artifact["description"] == "remote"
            @test result("read_artifact", "artifact_id" => artifact["id"])["content"] ==
                "hello"

            ended = result(
                "update_iteration", "iteration_id" => iteration_id, "status" => "SUCCEEDED"
            )["iteration"]
            @test ended["status"] == "SUCCEEDED"

            model = result(
                "create_model",
                "project_id" => project_id,
                "name" => "m",
                "description" => "x",
            )["model"]
            @test model["description"] == "x"
            version = result(
                "register_model_version",
                "model_id" => model["id"],
                "iteration_id" => iteration_id,
                "artifact_id" => artifact["id"],
            )["model_version"]
            staged = result(
                "update_model_version",
                "model_version_id" => version["id"],
                "stage" => "STAGING",
            )["model_version"]
            @test staged["stage"] == "STAGING"

            outcome = call("delete_artifact", "artifact_id" => artifact["id"])
            @test outcome.is_error
            @test occursin("409", outcome.result["error"])
        end

        @testset "refusals" begin
            outcome = call(
                "get_iteration", "iteration_id" => "00000000-0000-0000-0000-000000000000"
            )
            @test outcome.is_error
            @test startswith(outcome.result["error"], "No iteration with id")
        end

        @test !call("delete_project", "project_id" => project_id).is_error
    end
end
