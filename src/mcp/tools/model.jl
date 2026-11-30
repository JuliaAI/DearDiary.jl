function _mcp_model_record(target::Tuple, model::Model)::Dict{String,Any}
    result = _mcp_record(model)
    result["versions"] = _mcp_record.(_mcp_all(get_modelversions, target, model.id))
    return result
end

function _mcp_get_model(target::Tuple, id::AbstractString)::Model
    return _mcp_found(get_model(target..., id), "model", id)
end

function _mcp_tool_list_models(target::Tuple, args::AbstractDict)
    project = _mcp_get_project(target, _mcp_required(args, "project_id"))
    models = _mcp_all(get_models, target, project.id)
    return Dict{String,Any}("models" => [_mcp_model_record(target, m) for m in models])
end

function _mcp_update_model(::Tuple{}, id, name, description)
    return _mcp_updated(update_model(id, name, description), "model")
end
function _mcp_update_model(target::Tuple{Client}, id, name, description)
    return update_model(target..., id; name=name, description=description)
end

function _mcp_tool_create_model(target::Tuple, args::AbstractDict)
    project = _mcp_get_project(target, _mcp_required(args, "project_id"))
    name = _mcp_required(args, "name")
    id = _mcp_created(create_model(target..., project.id, name), "model")
    description = _mcp_optional(args, "description")
    if !(isnothing(description))
        _mcp_update_model(target, id, nothing, description)
    end
    return Dict{String,Any}(
        "model" => _mcp_model_record(target, _mcp_get_model(target, id))
    )
end

function _mcp_tool_update_model(target::Tuple, args::AbstractDict)
    id = _mcp_required(args, "model_id")
    _mcp_get_model(target, id)
    _mcp_update_model(
        target, id, _mcp_optional(args, "name"), _mcp_optional(args, "description")
    )
    return Dict{String,Any}(
        "model" => _mcp_model_record(target, _mcp_get_model(target, id))
    )
end

function _mcp_tool_delete_model(target::Tuple, args::AbstractDict)
    id = _mcp_required(args, "model_id")
    _mcp_deleted(delete_model(target..., id), "model", id)
    return Dict{String,Any}("deleted" => id)
end

function _mcp_model_tools()::Vector{MCPToolSpec}
    return [
        _mcp_tool_spec(
            "list_models",
            "List the registered models of a project with their versions, stages, and " *
            "source iterations.",
            :read,
            _mcp_tool_list_models,
            _mcp_id_arg("project");
            required=["project_id"],
        ),
        _mcp_tool_spec(
            "create_model",
            "Register a model name in a project. Versions are added with " *
            "register_model_version.",
            :create,
            _mcp_tool_create_model,
            _mcp_id_arg("project"),
            _mcp_name_arg(),
            _mcp_description_arg();
            required=["project_id", "name"],
        ),
        _mcp_tool_spec(
            "update_model",
            "Rename a model or change its description.",
            :update,
            _mcp_tool_update_model,
            "model_id" => _mcp_id("model"),
            _mcp_name_arg(),
            _mcp_description_arg();
            required=["model_id"],
        ),
        _mcp_tool_spec(
            "delete_model",
            "Delete a model with all its versions. This cannot be undone.",
            :delete,
            _mcp_tool_delete_model,
            "model_id" => _mcp_id("model");
            required=["model_id"],
        ),
    ]
end
