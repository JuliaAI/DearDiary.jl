function _mcp_create_modelversion(
    ::Tuple{}, model_id, iteration_id, resource_id, description
)
    return create_modelversion(model_id, iteration_id, resource_id, description)
end
function _mcp_create_modelversion(
    target::Tuple{Client}, model_id, iteration_id, resource_id, description
)
    return create_modelversion(
        target..., model_id, iteration_id; resource_id=resource_id, description=description
    )
end

function _mcp_update_modelversion(::Tuple{}, id, stage, description, resource_id)
    return _mcp_updated(
        update_modelversion(
            id, isnothing(stage) ? nothing : Integer(stage), description, resource_id
        ),
        "model version",
    )
end
function _mcp_update_modelversion(
    target::Tuple{Client}, id, stage, description, resource_id
)
    return update_modelversion(
        target...,
        id;
        stage_id=isnothing(stage) ? nothing : Integer(stage),
        description=description,
        resource_id=resource_id,
    )
end

function _mcp_get_modelversion(target::Tuple, id::AbstractString)::ModelVersion
    return _mcp_found(get_modelversion(target..., id), "model version", id)
end

function _mcp_tool_register_model_version(target::Tuple, args::AbstractDict)
    model = _mcp_get_model(target, _mcp_required(args, "model_id"))
    iteration = _mcp_get_iteration(target, _mcp_required(args, "iteration_id"))
    created = _mcp_create_modelversion(
        target,
        model.id,
        iteration.id,
        _mcp_optional(args, "artifact_id"),
        something(_mcp_optional(args, "description"), ""),
    )
    id = _mcp_created(created, "model version")
    return Dict{String,Any}(
        "model_version" => _mcp_record(_mcp_get_modelversion(target, id))
    )
end

function _mcp_tool_update_model_version(target::Tuple, args::AbstractDict)
    id = _mcp_required(args, "model_version_id")
    _mcp_get_modelversion(target, id)
    _mcp_update_modelversion(
        target,
        id,
        _mcp_enum(Stage, _mcp_optional(args, "stage")),
        _mcp_optional(args, "description"),
        _mcp_optional(args, "artifact_id"),
    )
    return Dict{String,Any}(
        "model_version" => _mcp_record(_mcp_get_modelversion(target, id))
    )
end

function _mcp_tool_delete_model_version(target::Tuple, args::AbstractDict)
    id = _mcp_required(args, "model_version_id")
    _mcp_deleted(delete_modelversion(target..., id), "model version", id)
    return Dict{String,Any}("deleted" => id)
end

function _mcp_modelversion_tools()::Vector{MCPToolSpec}
    return [
        _mcp_tool_spec(
            "register_model_version",
            "Register the next version of a model from an iteration, optionally " *
            "pointing at the artifact that holds the trained model. It starts as " *
            "NO_STAGE.",
            :create,
            _mcp_tool_register_model_version,
            "model_id" => _mcp_id("model"),
            _mcp_id_arg("iteration"),
            "artifact_id" => _mcp_id("artifact holding the model"),
            _mcp_description_arg();
            required=["model_id", "iteration_id"],
        ),
        _mcp_tool_spec(
            "update_model_version",
            "Move a model version to another stage, or change its description or " *
            "artifact. Promoting a version to PRODUCTION archives the previous " *
            "production version.",
            :update,
            _mcp_tool_update_model_version,
            "model_version_id" => _mcp_id("model version"),
            "stage" => _mcp_enum_property(Stage, "Lifecycle stage."),
            _mcp_description_arg(),
            "artifact_id" => _mcp_id("artifact holding the model");
            required=["model_version_id"],
        ),
        _mcp_tool_spec(
            "delete_model_version",
            "Delete a model version. This cannot be undone.",
            :delete,
            _mcp_tool_delete_model_version,
            "model_version_id" => _mcp_id("model version");
            required=["model_version_id"],
        ),
    ]
end
