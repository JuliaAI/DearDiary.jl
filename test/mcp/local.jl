@testset verbose = true "mcp over a local database" begin
    file = joinpath(mktempdir(), "mcp_local.db")
    backend = DearDiary.MCPLocalBackend(file)
    specs = Dict(spec.name => spec for spec in DearDiary.mcp_tool_specs())
    call(name, args::Pair...) =
        DearDiary.mcp_call(specs[name], backend, Dict{String,Any}(args...))
    result(name, args::Pair...) = call(name, args...).result

    @testset "tool set" begin
        @test length(specs) == 50
        for spec in values(specs)
            @test spec.effect in (:read, :create, :update, :delete)
            @test spec.input_schema["type"] == "object"
            @test all(
                in(keys(spec.input_schema["properties"])), spec.input_schema["required"]
            )
        end
        @test specs["get_iteration"].effect == :read
        @test specs["delete_project"].effect == :delete
        @test specs["log_metrics"].effect == :create
        @test specs["update_model_version"].effect == :update
    end

    project_id = result("create_project", "name" => "MCP Project", "description" => "d")["project"]["id"]
    experiment_id = result(
        "create_experiment", "project_id" => project_id, "name" => "MCP Experiment"
    )["experiment"]["id"]
    finished = result(
        "create_experiment",
        "project_id" => project_id,
        "name" => "Done",
        "status" => "FINISHED",
    )["experiment"]
    @test finished["status"] == "FINISHED"
    @test !isnothing(finished["end_date"])
    call("delete_experiment", "experiment_id" => finished["id"])
    iteration_ids = map((3, 7)) do depth
        id = result("create_iteration", "experiment_id" => experiment_id)["iteration"]["id"]
        parameters = Dict{String,Any}("max_depth" => depth, "criterion" => "gini")
        call("log_parameters", "iteration_id" => id, "parameters" => parameters)
        for step in 0:4
            metrics = Dict{String,Any}("accuracy" => 0.8 + 0.01 * step)
            call("log_metrics", "iteration_id" => id, "metrics" => metrics, "step" => step)
        end
        id
    end

    @testset "projects and experiments" begin
        project = result("get_project", "project_id" => project_id)
        @test project["description"] == "d"
        @test only(project["experiments"])["status"] == "IN_PROGRESS"
        @test result("whoami")["user"]["username"] == "default"
        @test !haskey(result("whoami")["user"], "password")

        updated = result(
            "update_experiment", "experiment_id" => experiment_id, "status" => "STOPPED"
        )["experiment"]
        @test updated["status"] == "STOPPED"
        @test !isnothing(updated["end_date"])
        reopened = result(
            "update_experiment", "experiment_id" => experiment_id, "status" => "in_progress"
        )["experiment"]
        @test reopened["status"] == "IN_PROGRESS"
    end

    @testset "iterations, parameters, and metrics" begin
        iterations = result("list_iterations", "experiment_id" => experiment_id)["iterations"]
        @test length(iterations) == 2
        @test iterations[1]["parameters"] == Dict("max_depth" => "3", "criterion" => "gini")
        @test iterations[1]["final_metrics"] == Dict("accuracy" => 0.8 + 0.01 * 4)

        details = result("get_iteration", "iteration_id" => iteration_ids[1])
        @test details["metrics"]["accuracy"]["points"] == 5
        @test details["status"] == "RUNNING"
        @test !haskey(details, "manifest_toml")

        points = result(
            "get_metric_history", "iteration_id" => iteration_ids[1], "key" => "accuracy"
        )["points"]
        @test [p["step"] for p in points] == 0:4

        comparison = result("compare_iterations", "iteration_ids" => iteration_ids)
        @test comparison["differing_parameters"] == ["max_depth"]

        parameter = first(
            result("list_parameters", "iteration_id" => iteration_ids[1])["parameters"]
        )
        updated = result(
            "update_parameter", "parameter_id" => parameter["id"], "value" => 9
        )
        @test updated["parameter"]["value"] == "9"

        metric = first(
            result("list_metrics", "iteration_id" => iteration_ids[1])["metrics"]
        )
        updated = result("update_metric", "metric_id" => metric["id"], "value" => 0.5)
        @test updated["metric"]["value"] == 0.5
        @test !call("delete_metric", "metric_id" => metric["id"]).is_error

        tags = result(
            "add_tag",
            "target_type" => "iteration",
            "target_id" => iteration_ids[1],
            "value" => "baseline",
        )["tags"]
        @test only(tags)["value"] == "baseline"

        ended = result(
            "update_iteration",
            "iteration_id" => iteration_ids[2],
            "status" => "FAILED",
            "error_message" => "diverged",
        )["iteration"]
        @test ended["status"] == "FAILED"
        @test ended["error_message"] == "diverged"
        @test !isnothing(ended["end_date"])
        outcome = call(
            "log_metrics",
            "iteration_id" => iteration_ids[2],
            "metrics" => Dict{String,Any}("accuracy" => 1.0),
        )
        @test outcome.is_error
        @test call(
            "update_iteration", "iteration_id" => iteration_ids[2], "notes" => "x"
        ).is_error
    end

    @testset "a run that diverged" begin
        id = result("create_iteration", "experiment_id" => experiment_id)["iteration"]["id"]
        for (step, loss) in enumerate((0.9, 0.4, NaN, Inf))
            metrics = Dict{String,Any}("loss" => loss, "grad_norm" => Inf)
            call("log_metrics", "iteration_id" => id, "metrics" => metrics, "step" => step)
        end
        sent = [0.9, 0.4, "NaN", "Infinity"]

        metrics = result("list_metrics", "iteration_id" => id, "key" => "loss")["metrics"]
        @test [metric["value"] for metric in metrics] == sent
        history = result("get_metric_history", "iteration_id" => id, "key" => "loss")
        @test [point["value"] for point in history["points"]] == sent
        @test result("get_iteration", "iteration_id" => id)["metrics"] == Dict(
            "loss" =>
                Dict("points" => 4, "min" => 0.4, "max" => 0.9, "final" => "Infinity"),
            "grad_norm" => Dict(
                "points" => 4, "min" => nothing, "max" => nothing, "final" => "Infinity"
            ),
        )
        summary = last(
            result("list_iterations", "experiment_id" => experiment_id)["iterations"]
        )
        @test summary["final_metrics"] ==
            Dict("loss" => "Infinity", "grad_norm" => "Infinity")
        call("delete_iteration", "iteration_id" => id)
    end

    @testset "artifacts" begin
        text = result(
            "create_artifact",
            "experiment_id" => experiment_id,
            "name" => "notes.md",
            "content" => "# Notes",
            "description" => "summary",
        )["artifact"]
        @test text["description"] == "summary"
        @test !haskey(text, "data")
        fetched = result("read_artifact", "artifact_id" => text["id"])
        @test fetched["encoding"] == "text"
        @test fetched["content"] == "# Notes"
        @test fetched["mime_type"] == "text/markdown"

        bytes = UInt8[0x89, 0x50, 0x00, 0xff]
        binary = result(
            "create_artifact",
            "experiment_id" => experiment_id,
            "name" => "model.bin",
            "content" => base64encode(bytes),
            "encoding" => "base64",
        )["artifact"]
        fetched = result("read_artifact", "artifact_id" => binary["id"])
        @test fetched["encoding"] == "base64"
        @test base64decode(fetched["content"]) == bytes
        fetched = result("read_artifact", "artifact_id" => binary["id"], "max_bytes" => 2)
        @test isnothing(fetched["content"])

        outcome = call(
            "create_artifact",
            "experiment_id" => experiment_id,
            "name" => "x",
            "content" => "!!",
            "encoding" => "base64",
        )
        @test outcome.result["error"] == "`content` is not valid base64."

        updated = result(
            "update_artifact", "artifact_id" => text["id"], "content" => "# Notes v2"
        )
        @test result("read_artifact", "artifact_id" => text["id"])["content"] ==
            "# Notes v2"
        @test !call("delete_artifact", "artifact_id" => binary["id"]).is_error
    end

    @testset "model registry" begin
        model = result("create_model", "project_id" => project_id, "name" => "clf")["model"]
        version = result(
            "register_model_version",
            "model_id" => model["id"],
            "iteration_id" => iteration_ids[1],
        )["model_version"]
        @test version["stage"] == "NO_STAGE"
        @test version["version"] == 1
        promoted = result(
            "update_model_version",
            "model_version_id" => version["id"],
            "stage" => "PRODUCTION",
        )["model_version"]
        @test promoted["stage"] == "PRODUCTION"
        listed = only(result("list_models", "project_id" => project_id)["models"])
        @test only(listed["versions"])["stage"] == "PRODUCTION"

        outcome = call("delete_iteration", "iteration_id" => iteration_ids[1])
        @test outcome.is_error
        @test occursin("model version", outcome.result["error"])
    end

    @testset "users and permissions" begin
        user = result("create_user", "username" => "ana", "password" => "pw")["user"]
        @test !haskey(user, "password")
        @test all(u -> !haskey(u, "password"), result("list_users")["users"])
        permission = result(
            "grant_permission",
            "user_id" => user["id"],
            "project_id" => project_id,
            "update" => true,
        )["permission"]
        @test permission["read_permission"] && permission["update_permission"]
        @test !permission["delete_permission"]
        permission = result(
            "update_permission",
            "user_id" => user["id"],
            "project_id" => project_id,
            "delete" => true,
        )["permission"]
        @test permission["delete_permission"]
        @test call("list_permissions").is_error
        @test !call(
            "revoke_permission", "user_id" => user["id"], "project_id" => project_id
        ).is_error
        outcome = call(
            "revoke_permission", "user_id" => user["id"], "project_id" => project_id
        )
        @test outcome.result["error"] ==
            "User $(user["id"]) has no permission on project $(project_id)."
        @test !call("delete_user", "user_id" => user["id"]).is_error
    end

    @testset "refusals come back as tool errors" begin
        outcome = call("get_iteration", "iteration_id" => "missing")
        @test outcome.is_error
        @test outcome.result["error"] == "No iteration with id missing."
        @test occursin("project_id", call("list_experiments").result["error"])
        @test call("compare_iterations", "iteration_ids" => [iteration_ids[1]]).is_error
        outcome = call(
            "update_experiment", "experiment_id" => experiment_id, "status" => "DONE"
        )
        @test occursin("IN_PROGRESS, STOPPED, FINISHED", outcome.result["error"])
        outcome = call(
            "add_tag", "target_type" => "run", "target_id" => "x", "value" => "y"
        )
        @test outcome.is_error
    end

    @testset "resources" begin
        resources = Dict(spec.name => spec for spec in DearDiary.mcp_resource_specs())
        read_resource(name, vars::Pair...) =
            DearDiary.mcp_read(resources[name], backend, Dict{String,Any}(vars...))
        @test only(read_resource("projects")["projects"])["name"] == "MCP Project"
        history = read_resource(
            "metric history", "iteration_id" => iteration_ids[1], "key" => "accuracy"
        )
        # One point was deleted above.
        @test length(history["points"]) == 4
        artifact_id = only(
            result("list_artifacts", "experiment_id" => experiment_id)["artifacts"]
        )["id"]
        data, mime_type = read_resource("artifact", "artifact_id" => artifact_id)
        @test String(data) == "# Notes v2"
        @test mime_type == "text/markdown"
        @test_throws DearDiary.MCPToolError read_resource(
            "iteration", "iteration_id" => "missing"
        )
    end

    @testset "prompts" begin
        prompts = DearDiary.mcp_prompt_specs()
        @test length(prompts) == 4
        for prompt in prompts
            for (name, _, required) in prompt.arguments
                @test occursin("{$(name)}", prompt.template)
            end
        end
    end

    @testset "deletes" begin
        @test call("delete_experiment", "experiment_id" => experiment_id).is_error
        @test !call("delete_project", "project_id" => project_id).is_error
        @test call("get_project", "project_id" => project_id).is_error
    end

    @testset "the database is closed between calls" begin
        call("list_projects")
        @test isnothing(DearDiary.get_database())
    end

    @testset "extension server" begin
        server = DearDiary._mcp_server(backend)
        tools = Dict(tool.name => tool for tool in server.tools)
        @test Set(keys(tools)) == Set(keys(specs))
        @test tools["list_projects"].annotations["readOnlyHint"]
        @test tools["delete_project"].annotations["destructiveHint"]
        @test !tools["create_project"].annotations["destructiveHint"]
        @test length(server.resources) + length(server.resource_templates) == 10
        @test length(server.prompts) == 4

        call("create_project", "name" => "Listed")
        listing = tools["list_projects"].handler(Dict{String,Any}())
        @test !listing.is_error
        @test JSON.parse(listing.content[1]["text"])["projects"][1]["name"] == "Listed"
        @test listing.structured_content["projects"][1]["name"] == "Listed"

        missing_result = tools["get_iteration"].handler(
            Dict{String,Any}("iteration_id" => "x")
        )
        @test missing_result.is_error
        @test isnothing(missing_result.structured_content)
    end

    rm(file)
end
