function _mcp_tags(target::Tuple, ::Type{T}, id::AbstractString) where {T}
    return [_mcp_record(tag) for tag in get_tags(target..., T, id)]
end

const _MCP_TAG_TARGETS = Dict(
    "project" => Project, "experiment" => Experiment, "iteration" => Iteration
)

function _mcp_tag_target(args::AbstractDict)
    kind = _mcp_required(args, "target_type")
    haskey(_MCP_TAG_TARGETS, kind) || throw(
        MCPToolError(
            "Unknown target_type $(repr(kind)). Expected project, experiment, or iteration.",
        ),
    )
    return _MCP_TAG_TARGETS[kind], _mcp_required(args, "target_id")
end

function _mcp_tool_list_tags(target::Tuple, args::AbstractDict)
    kind, id = _mcp_tag_target(args)
    return Dict{String,Any}("tags" => _mcp_tags(target, kind, id))
end

function _mcp_tool_add_tag(target::Tuple, args::AbstractDict)
    kind, id = _mcp_tag_target(args)
    value = _mcp_required(args, "value")
    _mcp_created(add_tag(target..., kind, id, value), "tag")
    return Dict{String,Any}("tags" => _mcp_tags(target, kind, id))
end

function _mcp_tool_delete_tag(target::Tuple, args::AbstractDict)
    id = _mcp_required(args, "tag_id")
    _mcp_deleted(delete_tag(target..., id), "tag", id)
    return Dict{String,Any}("deleted" => id)
end

function _mcp_tag_target_args()
    return (
        "target_type" => _mcp_property(
            "string",
            "Kind of record.",
            "enum" => ["project", "experiment", "iteration"],
        ),
        "target_id" => _mcp_property("string", "Id of the record."),
    )
end

function _mcp_tag_tools()::Vector{MCPToolSpec}
    return [
        _mcp_tool_spec(
            "list_tags",
            "List the tags attached to a project, experiment, or iteration.",
            :read,
            _mcp_tool_list_tags,
            _mcp_tag_target_args()...;
            required=["target_type", "target_id"],
        ),
        _mcp_tool_spec(
            "add_tag",
            "Attach a tag to a project, experiment, or running iteration.",
            :create,
            _mcp_tool_add_tag,
            _mcp_tag_target_args()...,
            "value" => _mcp_property("string", "Tag text, e.g. \"baseline\".");
            required=["target_type", "target_id", "value"],
        ),
        _mcp_tool_spec(
            "delete_tag",
            "Delete a tag that is no longer attached to anything. Tags cannot be " *
            "detached, so a tag still in use is refused.",
            :delete,
            _mcp_tool_delete_tag,
            "tag_id" => _mcp_id("tag");
            required=["tag_id"],
        ),
    ]
end
