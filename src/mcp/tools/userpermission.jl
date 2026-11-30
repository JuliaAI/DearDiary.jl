function _mcp_tool_list_permissions(target::Tuple, args::AbstractDict)
    project_id = _mcp_optional(args, "project_id")
    user_id = _mcp_optional(args, "user_id")
    if isnothing(project_id) == isnothing(user_id)
        throw(MCPToolError("Pass exactly one of `project_id` or `user_id`."))
    end
    permissions = if isnothing(project_id)
        get_userpermissions(target..., User, user_id)
    else
        get_userpermissions(target..., Project, project_id)
    end
    return Dict{String,Any}("permissions" => _mcp_record.(permissions))
end

function _mcp_flag(args::AbstractDict, key::String, default)
    return something(_mcp_optional(args, key), default)
end

function _mcp_tool_grant_permission(target::Tuple, args::AbstractDict)
    user_id = _mcp_required(args, "user_id")
    project_id = _mcp_required(args, "project_id")
    created = create_userpermission(
        target...,
        user_id,
        project_id,
        _mcp_flag(args, "create", false),
        _mcp_flag(args, "read", true),
        _mcp_flag(args, "update", false),
        _mcp_flag(args, "delete", false),
    )
    _mcp_created(created, "permission")
    permission = get_userpermission(target..., user_id, project_id)
    return Dict{String,Any}("permission" => _mcp_record(permission))
end

function _mcp_update_permission(::Tuple{}, id, c, r, u, d)
    return _mcp_updated(update_userpermission(id, c, r, u, d), "permission")
end
function _mcp_update_permission(target::Tuple{Client}, id, c, r, u, d)
    return update_userpermission(
        target...,
        id;
        create_permission=c,
        read_permission=r,
        update_permission=u,
        delete_permission=d,
    )
end

function _mcp_permission_found(
    permission, user_id::AbstractString, project_id::AbstractString
)
    if isnothing(permission)
        throw(MCPToolError("User $(user_id) has no permission on project $(project_id)."))
    end
    return permission
end

function _mcp_tool_update_permission(target::Tuple, args::AbstractDict)
    user_id = _mcp_required(args, "user_id")
    project_id = _mcp_required(args, "project_id")
    permission = get_userpermission(target..., user_id, project_id)
    _mcp_permission_found(permission, user_id, project_id)
    _mcp_update_permission(
        target,
        permission.id,
        _mcp_optional(args, "create"),
        _mcp_optional(args, "read"),
        _mcp_optional(args, "update"),
        _mcp_optional(args, "delete"),
    )
    permission = get_userpermission(target..., user_id, project_id)
    return Dict{String,Any}("permission" => _mcp_record(permission))
end

function _mcp_tool_revoke_permission(target::Tuple, args::AbstractDict)
    user_id = _mcp_required(args, "user_id")
    project_id = _mcp_required(args, "project_id")
    permission = get_userpermission(target..., user_id, project_id)
    _mcp_permission_found(permission, user_id, project_id)
    _mcp_deleted(
        delete_userpermission(target..., permission.id), "permission", permission.id
    )
    return Dict{String,Any}("deleted" => permission.id)
end

function _mcp_permission_args()
    return (
        "create" => _mcp_property("boolean", "May create records in the project."),
        "read" => _mcp_property("boolean", "May read the project."),
        "update" => _mcp_property("boolean", "May update records in the project."),
        "delete" => _mcp_property("boolean", "May delete records in the project."),
    )
end

function _mcp_userpermission_tools()::Vector{MCPToolSpec}
    return [
        _mcp_tool_spec(
            "list_permissions",
            "List per-project permissions, either of one project or of one user.",
            :read,
            _mcp_tool_list_permissions,
            _mcp_id_arg("project"),
            "user_id" => _mcp_id("user"),
        ),
        _mcp_tool_spec(
            "grant_permission",
            "Give a user access to a project. Read access is granted unless `read` is " *
            "false; create, update, and delete must be asked for.",
            :create,
            _mcp_tool_grant_permission,
            "user_id" => _mcp_id("user"),
            _mcp_id_arg("project"),
            _mcp_permission_args()...;
            required=["user_id", "project_id"],
        ),
        _mcp_tool_spec(
            "update_permission",
            "Change what a user may do in a project.",
            :update,
            _mcp_tool_update_permission,
            "user_id" => _mcp_id("user"),
            _mcp_id_arg("project"),
            _mcp_permission_args()...;
            required=["user_id", "project_id"],
        ),
        _mcp_tool_spec(
            "revoke_permission",
            "Remove a user's access to a project.",
            :delete,
            _mcp_tool_revoke_permission,
            "user_id" => _mcp_id("user"),
            _mcp_id_arg("project");
            required=["user_id", "project_id"],
        ),
    ]
end
