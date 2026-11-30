"""
    mcp_tool_specs()::Vector{MCPToolSpec}

Every tool [`run_mcp`](@ref) serves, covering the whole tracking API: projects,
experiments, iterations, parameters, metrics, artifacts, tags, the model registry, users,
and permissions.
"""
function mcp_tool_specs()::Vector{MCPToolSpec}
    return vcat(
        _mcp_user_tools(),
        _mcp_project_tools(),
        _mcp_userpermission_tools(),
        _mcp_experiment_tools(),
        _mcp_iteration_tools(),
        _mcp_parameter_tools(),
        _mcp_metric_tools(),
        _mcp_resource_tools(),
        _mcp_tag_tools(),
        _mcp_model_tools(),
        _mcp_modelversion_tools(),
    )
end
