function _mcp_resource_artifact(target::Tuple, vars::AbstractDict)
    artifact = _mcp_get_artifact(target, vars["artifact_id"])
    data = _mcp_artifact_bytes(target, artifact.id)
    return (data, _mcp_mime_type(artifact.name, data))
end

function _mcp_resource_file(field::Symbol)
    return function (target::Tuple, vars::AbstractDict)
        iteration = _mcp_get_iteration(target, vars["iteration_id"])
        text = getfield(iteration, field)
        isempty(text) && throw(MCPToolError("Iteration $(iteration.id) has no snapshot."))
        return (Vector{UInt8}(text), "application/toml")
    end
end

"""
    mcp_resource_specs()::Vector{MCPResourceSpec}

The MCP resources [`run_mcp`](@ref) serves. They expose the same records as the read
tools under `deardiary://` URIs, plus the raw content of artifacts and environment
snapshots.
"""
function mcp_resource_specs()::Vector{MCPResourceSpec}
    json = "application/json"
    return [
        MCPResourceSpec(
            "deardiary://projects",
            "projects",
            "Every project the connection can read.",
            json,
            (target, _) -> _mcp_tool_list_projects(target, Dict{String,Any}()),
        ),
        MCPResourceSpec(
            "deardiary://project/{project_id}",
            "project",
            "A project with its tags, experiments, and registered models.",
            json,
            _mcp_tool_get_project,
        ),
        MCPResourceSpec(
            "deardiary://experiment/{experiment_id}",
            "experiment",
            "An experiment with its tags and artifacts.",
            json,
            _mcp_tool_get_experiment,
        ),
        MCPResourceSpec(
            "deardiary://experiment/{experiment_id}/iterations",
            "iterations",
            "The iterations of an experiment with their parameters and final metrics.",
            json,
            _mcp_tool_list_iterations,
        ),
        MCPResourceSpec(
            "deardiary://iteration/{iteration_id}",
            "iteration",
            "An iteration with its parameters, metric summary, tags, and children.",
            json,
            _mcp_tool_get_iteration,
        ),
        MCPResourceSpec(
            "deardiary://iteration/{iteration_id}/metrics/{key}",
            "metric history",
            "Every logged value of one metric of an iteration, ordered by step.",
            json,
            _mcp_tool_get_metric_history,
        ),
        MCPResourceSpec(
            "deardiary://iteration/{iteration_id}/Project.toml",
            "Project.toml",
            "The Project.toml an iteration ran with.",
            "application/toml",
            _mcp_resource_file(:project_toml),
        ),
        MCPResourceSpec(
            "deardiary://iteration/{iteration_id}/Manifest.toml",
            "Manifest.toml",
            "The Manifest.toml an iteration ran with.",
            "application/toml",
            _mcp_resource_file(:manifest_toml),
        ),
        MCPResourceSpec(
            "deardiary://artifact/{artifact_id}",
            "artifact",
            "The stored content of an artifact.",
            "application/octet-stream",
            _mcp_resource_artifact,
        ),
        MCPResourceSpec(
            "deardiary://project/{project_id}/models",
            "models",
            "The registered models of a project with their versions.",
            json,
            _mcp_tool_list_models,
        ),
    ]
end
