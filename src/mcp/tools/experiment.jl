function _mcp_get_experiment(target::Tuple, experiment_id::AbstractString)::Experiment
    return _mcp_found(get_experiment(target..., experiment_id), "experiment", experiment_id)
end

function _mcp_tool_list_experiments(target::Tuple, args::AbstractDict)
    project = _mcp_get_project(target, _mcp_required(args, "project_id"))
    experiments = _mcp_all(get_experiments, target, project.id)
    return Dict{String,Any}("experiments" => _mcp_record.(experiments))
end

function _mcp_tool_get_experiment(target::Tuple, args::AbstractDict)
    experiment = _mcp_get_experiment(target, _mcp_required(args, "experiment_id"))
    result = _mcp_record(experiment)
    result["tags"] = _mcp_tags(target, Experiment, experiment.id)
    result["iteration_count"] = length(_mcp_all(get_iterations, target, experiment.id))
    result["artifacts"] = _mcp_record.(_mcp_all(get_resources, target, experiment.id))
    return result
end

# Stopping or finishing an experiment records when it ended; reopening clears it.
function _mcp_end_date(status::Optional{ExperimentStatus})::Optional{DateTime}
    return status in (STOPPED, FINISHED) ? now() : nothing
end

function _mcp_update_experiment(::Tuple{}, id, status, name, description)
    return _mcp_updated(
        update_experiment(
            id,
            isnothing(status) ? nothing : Integer(status),
            name,
            description,
            _mcp_end_date(status),
        ),
        "experiment",
    )
end
function _mcp_update_experiment(target::Tuple{Client}, id, status, name, description)
    return update_experiment(
        target...,
        id;
        status_id=isnothing(status) ? nothing : Integer(status),
        name=name,
        description=description,
        end_date=_mcp_end_date(status),
    )
end

function _mcp_tool_create_experiment(target::Tuple, args::AbstractDict)
    project = _mcp_get_project(target, _mcp_required(args, "project_id"))
    name = _mcp_required(args, "name")
    status = something(
        _mcp_enum(ExperimentStatus, _mcp_optional(args, "status")), IN_PROGRESS
    )
    # Experiments are always created IN_PROGRESS; any other status is set right after.
    created = create_experiment(target..., project.id, IN_PROGRESS, name)
    id = _mcp_created(created, "experiment")
    description = _mcp_optional(args, "description")
    if !(isnothing(description)) || status != IN_PROGRESS
        _mcp_update_experiment(target, id, status, nothing, description)
    end
    return Dict{String,Any}("experiment" => _mcp_record(_mcp_get_experiment(target, id)))
end

function _mcp_tool_update_experiment(target::Tuple, args::AbstractDict)
    id = _mcp_required(args, "experiment_id")
    _mcp_get_experiment(target, id)
    _mcp_update_experiment(
        target,
        id,
        _mcp_enum(ExperimentStatus, _mcp_optional(args, "status")),
        _mcp_optional(args, "name"),
        _mcp_optional(args, "description"),
    )
    return Dict{String,Any}("experiment" => _mcp_record(_mcp_get_experiment(target, id)))
end

function _mcp_tool_delete_experiment(target::Tuple, args::AbstractDict)
    id = _mcp_required(args, "experiment_id")
    _mcp_deleted(delete_experiment(target..., id), "experiment", id)
    return Dict{String,Any}("deleted" => id)
end

function _mcp_experiment_status_arg()
    return "status" => _mcp_enum_property(
        ExperimentStatus,
        "Experiment status. STOPPED and FINISHED record the end date; " *
        "IN_PROGRESS reopens the experiment.",
    )
end

function _mcp_experiment_tools()::Vector{MCPToolSpec}
    return [
        _mcp_tool_spec(
            "list_experiments",
            "List the experiments of a project with their status.",
            :read,
            _mcp_tool_list_experiments,
            _mcp_id_arg("project");
            required=["project_id"],
        ),
        _mcp_tool_spec(
            "get_experiment",
            "Get an experiment with its tags, iteration count, and artifacts.",
            :read,
            _mcp_tool_get_experiment,
            _mcp_id_arg("experiment");
            required=["experiment_id"],
        ),
        _mcp_tool_spec(
            "create_experiment",
            "Create an experiment in a project.",
            :create,
            _mcp_tool_create_experiment,
            _mcp_id_arg("project"),
            _mcp_name_arg(),
            _mcp_description_arg(),
            _mcp_experiment_status_arg();
            required=["project_id", "name"],
        ),
        _mcp_tool_spec(
            "update_experiment",
            "Rename an experiment, change its description, or change its status.",
            :update,
            _mcp_tool_update_experiment,
            _mcp_id_arg("experiment"),
            _mcp_name_arg(),
            _mcp_description_arg(),
            _mcp_experiment_status_arg();
            required=["experiment_id"],
        ),
        _mcp_tool_spec(
            "delete_experiment",
            "Delete an experiment with its iterations, parameters, metrics, and " *
            "artifacts. Refused while a model version references one of its " *
            "iterations or artifacts. This cannot be undone.",
            :delete,
            _mcp_tool_delete_experiment,
            _mcp_id_arg("experiment");
            required=["experiment_id"],
        ),
    ]
end
