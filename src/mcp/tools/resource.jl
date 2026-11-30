const _MCP_TEXT_EXTENSIONS = Dict(
    ".csv" => "text/csv",
    ".json" => "application/json",
    ".md" => "text/markdown",
    ".toml" => "application/toml",
    ".txt" => "text/plain",
    ".yaml" => "application/yaml",
    ".yml" => "application/yaml",
    ".jl" => "text/x-julia",
    ".html" => "text/html",
    ".svg" => "image/svg+xml",
)
const _MCP_BINARY_EXTENSIONS = Dict(
    ".png" => "image/png",
    ".jpg" => "image/jpeg",
    ".jpeg" => "image/jpeg",
    ".gif" => "image/gif",
    ".pdf" => "application/pdf",
)

function _mcp_mime_type(name::AbstractString, data::AbstractVector{UInt8})::String
    extension = lowercase(last(splitext(name)))
    haskey(_MCP_TEXT_EXTENSIONS, extension) && return _MCP_TEXT_EXTENSIONS[extension]
    haskey(_MCP_BINARY_EXTENSIONS, extension) && return _MCP_BINARY_EXTENSIONS[extension]
    return _mcp_is_text(data) ? "text/plain" : "application/octet-stream"
end

_mcp_is_text(data::AbstractVector{UInt8})::Bool = isvalid(String, data) && !(0x00 in data)

function _mcp_get_artifact(target::Tuple, id::AbstractString)::Resource
    return _mcp_found(get_resource(target..., id), "artifact", id)
end

function _mcp_artifact_bytes(target::Tuple, id::AbstractString)::Vector{UInt8}
    data = read_resource_data(target..., id)
    isnothing(data) && throw(MCPToolError("Artifact $(id) has no stored content."))
    return data
end

function _mcp_tool_list_artifacts(target::Tuple, args::AbstractDict)
    experiment = _mcp_get_experiment(target, _mcp_required(args, "experiment_id"))
    artifacts = _mcp_all(get_resources, target, experiment.id)
    return Dict{String,Any}("artifacts" => _mcp_record.(artifacts))
end

function _mcp_tool_read_artifact(target::Tuple, args::AbstractDict)
    artifact = _mcp_get_artifact(target, _mcp_required(args, "artifact_id"))
    max_bytes = something(_mcp_optional(args, "max_bytes"), 100_000)
    data = _mcp_artifact_bytes(target, artifact.id)
    result = _mcp_record(artifact)
    result["mime_type"] = _mcp_mime_type(artifact.name, data)
    if length(data) > max_bytes
        result["content"] = nothing
        result["note"] =
            "The artifact is $(length(data)) bytes, over max_bytes. Raise max_bytes " *
            "or read the resource deardiary://artifact/$(artifact.id)."
    elseif _mcp_is_text(data)
        result["encoding"] = "text"
        result["content"] = String(copy(data))
    else
        result["encoding"] = "base64"
        result["content"] = base64encode(data)
    end
    return result
end

function _mcp_artifact_content(args::AbstractDict)::Optional{Vector{UInt8}}
    content = _mcp_optional(args, "content")
    isnothing(content) && return nothing
    encoding = something(_mcp_optional(args, "encoding"), "text")
    encoding == "text" && return Vector{UInt8}(content)
    if encoding == "base64"
        # `base64decode` skips characters outside the alphabet instead of failing.
        cleaned = filter(!isspace, content)
        valid = length(cleaned) % 4 == 0 && occursin(r"^[A-Za-z0-9+/]*={0,2}$", cleaned)
        valid || throw(MCPToolError("`content` is not valid base64."))
        return base64decode(cleaned)
    end
    throw(MCPToolError("Unknown encoding $(repr(encoding)). Expected text or base64."))
end

function _mcp_update_artifact(::Tuple{}, id, name, description, data)
    return _mcp_updated(update_resource(id, name, description, data), "artifact")
end
function _mcp_update_artifact(target::Tuple{Client}, id, name, description, data)
    return update_resource(target..., id; name=name, description=description, data=data)
end

function _mcp_tool_create_artifact(target::Tuple, args::AbstractDict)
    experiment = _mcp_get_experiment(target, _mcp_required(args, "experiment_id"))
    name = _mcp_required(args, "name")
    _mcp_required(args, "content")
    data = _mcp_artifact_content(args)
    id = _mcp_created(create_resource(target..., experiment.id, name, data), "artifact")
    description = _mcp_optional(args, "description")
    if !(isnothing(description))
        _mcp_update_artifact(target, id, nothing, description, nothing)
    end
    return Dict{String,Any}("artifact" => _mcp_record(_mcp_get_artifact(target, id)))
end

function _mcp_tool_update_artifact(target::Tuple, args::AbstractDict)
    id = _mcp_required(args, "artifact_id")
    _mcp_get_artifact(target, id)
    _mcp_update_artifact(
        target,
        id,
        _mcp_optional(args, "name"),
        _mcp_optional(args, "description"),
        _mcp_artifact_content(args),
    )
    return Dict{String,Any}("artifact" => _mcp_record(_mcp_get_artifact(target, id)))
end

function _mcp_tool_delete_artifact(target::Tuple, args::AbstractDict)
    id = _mcp_required(args, "artifact_id")
    _mcp_deleted(delete_resource(target..., id), "artifact", id)
    return Dict{String,Any}("deleted" => id)
end

function _mcp_artifact_content_args()
    return (
        "content" => _mcp_property(
            "string", "The artifact's content, as text or base64 (see `encoding`)."
        ),
        "encoding" => _mcp_property(
            "string",
            "How `content` is encoded. Defaults to text.",
            "enum" => ["text", "base64"],
        ),
    )
end

function _mcp_resource_tools()::Vector{MCPToolSpec}
    return [
        _mcp_tool_spec(
            "list_artifacts",
            "List the artifacts (files) stored with an experiment.",
            :read,
            _mcp_tool_list_artifacts,
            _mcp_id_arg("experiment");
            required=["experiment_id"],
        ),
        _mcp_tool_spec(
            "read_artifact",
            "Read an artifact's content: as text when it is text, as base64 otherwise.",
            :read,
            _mcp_tool_read_artifact,
            "artifact_id" => _mcp_id("artifact"),
            "max_bytes" =>
                _mcp_property("integer", "Largest content to return. Defaults to 100000.");
            required=["artifact_id"],
        ),
        _mcp_tool_spec(
            "create_artifact",
            "Store a file with an experiment, such as a report, a config, or a plot.",
            :create,
            _mcp_tool_create_artifact,
            _mcp_id_arg("experiment"),
            "name" => _mcp_property("string", "File name, e.g. \"report.md\"."),
            _mcp_description_arg(),
            _mcp_artifact_content_args()...;
            required=["experiment_id", "name", "content"],
        ),
        _mcp_tool_spec(
            "update_artifact",
            "Rename an artifact, change its description, or replace its content.",
            :update,
            _mcp_tool_update_artifact,
            "artifact_id" => _mcp_id("artifact"),
            _mcp_name_arg(),
            _mcp_description_arg(),
            _mcp_artifact_content_args()...;
            required=["artifact_id"],
        ),
        _mcp_tool_spec(
            "delete_artifact",
            "Delete an artifact and its stored content. Refused while a model version " *
            "references it. This cannot be undone.",
            :delete,
            _mcp_tool_delete_artifact,
            "artifact_id" => _mcp_id("artifact");
            required=["artifact_id"],
        ),
    ]
end
