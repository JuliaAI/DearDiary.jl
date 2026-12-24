function _mcp_get_iteration(target::Tuple, iteration_id::AbstractString)::Iteration
    return _mcp_found(get_iteration(target..., iteration_id), "iteration", iteration_id)
end

function _mcp_iteration_summary(target::Tuple, iteration::Iteration)::Dict{String,Any}
    metrics = _mcp_all(get_metrics, target, iteration.id)
    summary = _mcp_record(iteration)
    summary["parameters"] = _mcp_parameters(target, iteration.id)
    summary["final_metrics"] = _mcp_final_metrics(metrics)
    return summary
end

function _mcp_tool_list_iterations(target::Tuple, args::AbstractDict)
    experiment = _mcp_get_experiment(target, _mcp_required(args, "experiment_id"))
    iterations = _mcp_all(get_iterations, target, experiment.id)
    return Dict{String,Any}(
        "iterations" => [_mcp_iteration_summary(target, it) for it in iterations]
    )
end

function _mcp_tool_get_iteration(target::Tuple, args::AbstractDict)
    iteration = _mcp_get_iteration(target, _mcp_required(args, "iteration_id"))
    metrics = _mcp_all(get_metrics, target, iteration.id)
    summary = Dict{String,Any}()
    for key in unique(metric.key for metric in metrics)
        values = [metric.value for metric in metrics if metric.key == key]
        finite = filter(isfinite, values)
        lo, hi = isempty(finite) ? (nothing, nothing) : extrema(finite)
        summary[key] = Dict{String,Any}(
            "points" => length(values), "min" => lo, "max" => hi
        )
    end
    for (key, value) in _mcp_final_metrics(metrics)
        summary[key]["final"] = value
    end
    result = _mcp_record(iteration)
    result["parameters"] = _mcp_parameters(target, iteration.id)
    result["metrics"] = summary
    result["tags"] = _mcp_tags(target, Iteration, iteration.id)
    result["child_iteration_ids"] = [
        child.id for child in get_child_iterations(target..., iteration.id)
    ]
    result["has_environment_snapshot"] = !(isempty(iteration.manifest_toml))
    return result
end

function _mcp_tool_get_environment(target::Tuple, args::AbstractDict)
    iteration = _mcp_get_iteration(target, _mcp_required(args, "iteration_id"))
    if isempty(iteration.manifest_toml)
        throw(MCPToolError("Iteration $(iteration.id) has no environment snapshot."))
    end
    return Dict{String,Any}(
        "iteration_id" => iteration.id,
        "julia_version" => iteration.julia_version,
        "git_sha" => iteration.git_sha,
        "git_dirty" => iteration.git_dirty,
        "entrypoint" => iteration.entrypoint,
        "project_toml" => iteration.project_toml,
        "manifest_toml" => iteration.manifest_toml,
        "restore" => "using DearDiary; DearDiary.restore(\"$(iteration.id)\")",
    )
end

function _mcp_tool_create_iteration(target::Tuple, args::AbstractDict)
    experiment = _mcp_get_experiment(target, _mcp_required(args, "experiment_id"))
    if experiment.status_id != Integer(IN_PROGRESS)
        throw(
            MCPToolError(
                "Experiment $(experiment.id) is not IN_PROGRESS, so it takes no new " *
                "iterations. Reopen it with update_experiment first.",
            ),
        )
    end
    parent_id = _mcp_optional(args, "parent_iteration_id")
    created = create_iteration(target..., experiment.id; parent_iteration_id=parent_id)
    id = _mcp_created(created, "iteration")
    return Dict{String,Any}("iteration" => _mcp_record(_mcp_get_iteration(target, id)))
end

function _mcp_update_iteration(::Tuple{}, id, notes, end_date, status, error_message)
    return _mcp_updated(
        update_iteration(
            id,
            notes,
            end_date;
            status_id=isnothing(status) ? nothing : Integer(status),
            error_message=error_message,
        ),
        "iteration",
    )
end
function _mcp_update_iteration(
    target::Tuple{Client}, id, notes, end_date, status, error_message
)
    return update_iteration(
        target...,
        id;
        notes=notes,
        end_date=end_date,
        status=status,
        error_message=error_message,
    )
end

function _mcp_tool_update_iteration(target::Tuple, args::AbstractDict)
    id = _mcp_required(args, "iteration_id")
    iteration = _mcp_get_iteration(target, id)
    if !(isnothing(iteration.end_date))
        throw(MCPToolError("Iteration $(id) has ended and can no longer change."))
    end
    status = _mcp_enum(IterationStatus, _mcp_optional(args, "status"))
    # A terminal status ends the iteration, which locks it.
    end_date = isnothing(status) || status == RUNNING ? nothing : now()
    _mcp_update_iteration(
        target,
        id,
        _mcp_optional(args, "notes"),
        end_date,
        status,
        _mcp_optional(args, "error_message"),
    )
    return Dict{String,Any}("iteration" => _mcp_record(_mcp_get_iteration(target, id)))
end

function _mcp_tool_delete_iteration(target::Tuple, args::AbstractDict)
    id = _mcp_required(args, "iteration_id")
    _mcp_deleted(delete_iteration(target..., id), "iteration", id)
    return Dict{String,Any}("deleted" => id)
end

function _mcp_tool_compare_iterations(target::Tuple, args::AbstractDict)
    ids = _mcp_required(args, "iteration_ids")
    length(ids) < 2 && throw(MCPToolError("Pass at least two iteration ids to compare."))
    summaries = [
        _mcp_iteration_summary(target, _mcp_get_iteration(target, id)) for id in ids
    ]
    parameter_keys = sort!(
        unique(vcat([collect(keys(s["parameters"])) for s in summaries]...))
    )
    differing = filter(parameter_keys) do key
        length(unique(get(s["parameters"], key, nothing) for s in summaries)) > 1
    end
    metric_keys = sort!(
        unique(vcat([collect(keys(s["final_metrics"])) for s in summaries]...))
    )
    return Dict{String,Any}(
        "iterations" => summaries,
        "differing_parameters" => differing,
        "metric_keys" => metric_keys,
    )
end

function _mcp_iteration_tools()::Vector{MCPToolSpec}
    return [
        _mcp_tool_spec(
            "list_iterations",
            "List the iterations (training runs) of an experiment with their status, " *
            "parameters, and final metric values. A metric's final value is the one " *
            "logged at its highest step.",
            :read,
            _mcp_tool_list_iterations,
            _mcp_id_arg("experiment");
            required=["experiment_id"],
        ),
        _mcp_tool_spec(
            "get_iteration",
            "Get one iteration in detail: status, parameters, a summary of each metric " *
            "(points, min and max of the finite values, final), notes, the captured " *
            "error, tags, child iterations, and the Julia version, git commit, and " *
            "entrypoint it ran with.",
            :read,
            _mcp_tool_get_iteration,
            _mcp_id_arg("iteration");
            required=["iteration_id"],
        ),
        _mcp_tool_spec(
            "get_environment",
            "Get the environment snapshot of an iteration: the full Project.toml and " *
            "Manifest.toml it ran with, and the call that restores it.",
            :read,
            _mcp_tool_get_environment,
            _mcp_id_arg("iteration");
            required=["iteration_id"],
        ),
        _mcp_tool_spec(
            "create_iteration",
            "Start an iteration (a training run) in an IN_PROGRESS experiment, " *
            "optionally as the child of another iteration. It starts as RUNNING.",
            :create,
            _mcp_tool_create_iteration,
            _mcp_id_arg("experiment"),
            "parent_iteration_id" => _mcp_id("parent iteration");
            required=["experiment_id"],
        ),
        _mcp_tool_spec(
            "update_iteration",
            "Change a running iteration's notes, or end it by setting a terminal " *
            "status (SUCCEEDED, FAILED, or KILLED) and an optional error message. An " *
            "ended iteration is locked and can no longer change.",
            :update,
            _mcp_tool_update_iteration,
            _mcp_id_arg("iteration"),
            "notes" => _mcp_property("string", "Free-text notes."),
            "status" => _mcp_enum_property(IterationStatus, "Iteration status."),
            "error_message" => _mcp_property("string", "Why the iteration failed.");
            required=["iteration_id"],
        ),
        _mcp_tool_spec(
            "delete_iteration",
            "Delete an iteration with its parameters and metrics. Its child iterations " *
            "are kept as standalone runs. Refused while a model version references it. " *
            "This cannot be undone.",
            :delete,
            _mcp_tool_delete_iteration,
            _mcp_id_arg("iteration");
            required=["iteration_id"],
        ),
        _mcp_tool_spec(
            "compare_iterations",
            "Compare iterations side by side: their parameters and final metric values, " *
            "plus the parameter names whose values differ between them.",
            :read,
            _mcp_tool_compare_iterations,
            "iteration_ids" => _mcp_property(
                "array",
                "Ids of the iterations to compare.",
                "items" => Dict{String,Any}("type" => "string"),
                "minItems" => 2,
            );
            required=["iteration_ids"],
        ),
    ]
end
