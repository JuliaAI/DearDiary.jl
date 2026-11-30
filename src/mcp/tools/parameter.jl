function _mcp_parameters(target::Tuple, iteration_id::AbstractString)::Dict{String,String}
    parameters = _mcp_all(get_parameters, target, iteration_id)
    return Dict(parameter.key => parameter.value for parameter in parameters)
end

function _mcp_tool_list_parameters(target::Tuple, args::AbstractDict)
    iteration = _mcp_get_iteration(target, _mcp_required(args, "iteration_id"))
    parameters = _mcp_all(get_parameters, target, iteration.id)
    return Dict{String,Any}("parameters" => _mcp_record.(parameters))
end

function _mcp_parameter_value(value)::Union{String,Real}
    value isa Bool && return string(value)
    value isa Union{AbstractString,Real} && return value isa Real ? value : String(value)
    throw(MCPToolError("Parameter values must be strings, numbers, or booleans."))
end

function _mcp_tool_log_parameters(target::Tuple, args::AbstractDict)
    iteration = _mcp_get_iteration(target, _mcp_required(args, "iteration_id"))
    parameters = _mcp_required(args, "parameters")
    ids = [
        _mcp_created(
            create_parameter(
                target..., iteration.id, String(key), _mcp_parameter_value(value)
            ),
            "parameter",
        ) for (key, value) in parameters
    ]
    return Dict{String,Any}("parameter_ids" => ids)
end

function _mcp_update_parameter(::Tuple{}, id, key, value)
    return _mcp_updated(update_parameter(id, key, value), "parameter")
end
function _mcp_update_parameter(target::Tuple{Client}, id, key, value)
    return update_parameter(target..., id; key=key, value=value)
end

function _mcp_tool_update_parameter(target::Tuple, args::AbstractDict)
    id = _mcp_required(args, "parameter_id")
    _mcp_found(get_parameter(target..., id), "parameter", id)
    value = _mcp_optional(args, "value")
    value = isnothing(value) ? nothing : string(_mcp_parameter_value(value))
    _mcp_update_parameter(target, id, _mcp_optional(args, "key"), value)
    return Dict{String,Any}("parameter" => _mcp_record(get_parameter(target..., id)))
end

function _mcp_tool_delete_parameter(target::Tuple, args::AbstractDict)
    id = _mcp_required(args, "parameter_id")
    _mcp_deleted(delete_parameter(target..., id), "parameter", id)
    return Dict{String,Any}("deleted" => id)
end

function _mcp_parameter_tools()::Vector{MCPToolSpec}
    return [
        _mcp_tool_spec(
            "list_parameters",
            "List the parameters of an iteration with their ids.",
            :read,
            _mcp_tool_list_parameters,
            _mcp_id_arg("iteration");
            required=["iteration_id"],
        ),
        _mcp_tool_spec(
            "log_parameters",
            "Record parameters (hyperparameters, settings) on a running iteration.",
            :create,
            _mcp_tool_log_parameters,
            _mcp_id_arg("iteration"),
            "parameters" => _mcp_property(
                "object",
                "Parameter names mapped to string, number, or boolean values.",
                "additionalProperties" =>
                    Dict{String,Any}("type" => ["string", "number", "boolean"]),
            );
            required=["iteration_id", "parameters"],
        ),
        _mcp_tool_spec(
            "update_parameter",
            "Rename a parameter or change its value. Only on a running iteration.",
            :update,
            _mcp_tool_update_parameter,
            "parameter_id" => _mcp_id("parameter"),
            "key" => _mcp_property("string", "New parameter name."),
            "value" => Dict{String,Any}(
                "type" => ["string", "number", "boolean"], "description" => "New value."
            );
            required=["parameter_id"],
        ),
        _mcp_tool_spec(
            "delete_parameter",
            "Delete a parameter. Only on a running iteration.",
            :delete,
            _mcp_tool_delete_parameter,
            "parameter_id" => _mcp_id("parameter");
            required=["parameter_id"],
        ),
    ]
end
