function _mcp_get_project(target::Tuple, project_id::AbstractString)::Project
    return _mcp_found(get_project(target..., project_id), "project", project_id)
end

function _mcp_tool_list_projects(target::Tuple, ::AbstractDict)
    return Dict{String,Any}("projects" => _mcp_record.(get_projects(target...)))
end

function _mcp_tool_get_project(target::Tuple, args::AbstractDict)
    project = _mcp_get_project(target, _mcp_required(args, "project_id"))
    result = _mcp_record(project)
    result["tags"] = _mcp_tags(target, Project, project.id)
    result["experiments"] = _mcp_record.(_mcp_all(get_experiments, target, project.id))
    result["models"] = _mcp_record.(_mcp_all(get_models, target, project.id))
    return result
end

function _mcp_tool_create_project(target::Tuple, args::AbstractDict)
    name = _mcp_required(args, "name")
    description = _mcp_optional(args, "description")
    id = _mcp_created(create_project(target..., name), "project")
    if !(isnothing(description))
        _mcp_update_project(target, id, nothing, description)
    end
    return Dict{String,Any}("project" => _mcp_record(_mcp_get_project(target, id)))
end

function _mcp_update_project(::Tuple{}, id, name, description)
    return _mcp_updated(update_project(id, name, description), "project")
end
function _mcp_update_project(target::Tuple{Client}, id, name, description)
    return update_project(target..., id; name=name, description=description)
end

function _mcp_tool_update_project(target::Tuple, args::AbstractDict)
    id = _mcp_required(args, "project_id")
    _mcp_get_project(target, id)
    _mcp_update_project(
        target, id, _mcp_optional(args, "name"), _mcp_optional(args, "description")
    )
    return Dict{String,Any}("project" => _mcp_record(_mcp_get_project(target, id)))
end

function _mcp_tool_delete_project(target::Tuple, args::AbstractDict)
    id = _mcp_required(args, "project_id")
    _mcp_deleted(delete_project(target..., id), "project", id)
    return Dict{String,Any}("deleted" => id)
end

function _mcp_project_tools()::Vector{MCPToolSpec}
    return [
        _mcp_tool_spec(
            "list_projects",
            "List the projects the connection can read, with their ids.",
            :read,
            _mcp_tool_list_projects,
        ),
        _mcp_tool_spec(
            "get_project",
            "Get a project with its tags, experiments, and registered models.",
            :read,
            _mcp_tool_get_project,
            _mcp_id_arg("project");
            required=["project_id"],
        ),
        _mcp_tool_spec(
            "create_project",
            "Create a project. Only administrators can create projects.",
            :create,
            _mcp_tool_create_project,
            _mcp_name_arg(),
            _mcp_description_arg();
            required=["name"],
        ),
        _mcp_tool_spec(
            "update_project",
            "Rename a project or change its description.",
            :update,
            _mcp_tool_update_project,
            _mcp_id_arg("project"),
            _mcp_name_arg(),
            _mcp_description_arg();
            required=["project_id"],
        ),
        _mcp_tool_spec(
            "delete_project",
            "Delete a project with its model registry, experiments, iterations, " *
            "parameters, metrics, artifacts, and permissions. This cannot be undone.",
            :delete,
            _mcp_tool_delete_project,
            _mcp_id_arg("project");
            required=["project_id"],
        ),
    ]
end
