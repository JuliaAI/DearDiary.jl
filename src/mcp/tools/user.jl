_mcp_whoami(::Tuple{}) = sanitize_user(get_user_by_username("default"))
_mcp_whoami(target::Tuple{Client}) = whoami(target...)

function _mcp_tool_whoami(target::Tuple, ::AbstractDict)
    return Dict{String,Any}("user" => _mcp_record(_mcp_whoami(target)))
end

_mcp_user_record(user::User) = _mcp_record(sanitize_user(user))
_mcp_user_record(user::UserResponse) = _mcp_record(user)

function _mcp_get_user(target::Tuple, id::AbstractString)
    return _mcp_found(get_user(target..., id), "user", id)
end

function _mcp_tool_list_users(target::Tuple, ::AbstractDict)
    return Dict{String,Any}("users" => _mcp_user_record.(get_users(target...)))
end

function _mcp_tool_create_user(target::Tuple, args::AbstractDict)
    created = create_user(
        target...,
        something(_mcp_optional(args, "first_name"), ""),
        something(_mcp_optional(args, "last_name"), ""),
        _mcp_required(args, "username"),
        _mcp_required(args, "password"),
    )
    id = _mcp_created(created, "user")
    return Dict{String,Any}("user" => _mcp_user_record(_mcp_get_user(target, id)))
end

function _mcp_update_user(::Tuple{}, id, first, last, password, is_admin)
    return _mcp_updated(update_user(id, first, last, password, is_admin), "user")
end
function _mcp_update_user(target::Tuple{Client}, id, first, last, password, is_admin)
    return update_user(
        target...,
        id;
        first_name=first,
        last_name=last,
        password=password,
        is_admin=is_admin,
    )
end

function _mcp_tool_update_user(target::Tuple, args::AbstractDict)
    id = _mcp_required(args, "user_id")
    _mcp_get_user(target, id)
    _mcp_update_user(
        target,
        id,
        _mcp_optional(args, "first_name"),
        _mcp_optional(args, "last_name"),
        _mcp_optional(args, "password"),
        _mcp_optional(args, "is_admin"),
    )
    return Dict{String,Any}("user" => _mcp_user_record(_mcp_get_user(target, id)))
end

function _mcp_tool_delete_user(target::Tuple, args::AbstractDict)
    id = _mcp_required(args, "user_id")
    _mcp_deleted(delete_user(target..., id), "user", id)
    return Dict{String,Any}("deleted" => id)
end

function _mcp_user_tools()::Vector{MCPToolSpec}
    return [
        _mcp_tool_spec(
            "whoami",
            "Show the DearDiary user this connection acts as, and whether it is an " *
            "administrator.",
            :read,
            _mcp_tool_whoami,
        ),
        _mcp_tool_spec(
            "list_users",
            "List the user accounts. Administrators only.",
            :read,
            _mcp_tool_list_users,
        ),
        _mcp_tool_spec(
            "create_user",
            "Create a user account. Administrators only.",
            :create,
            _mcp_tool_create_user,
            "username" => _mcp_property("string", "Sign-in name."),
            "password" => _mcp_property("string", "Initial password."),
            "first_name" => _mcp_property("string", "First name."),
            "last_name" => _mcp_property("string", "Last name.");
            required=["username", "password"],
        ),
        _mcp_tool_spec(
            "update_user",
            "Change a user's name, password, or administrator flag. Users can change " *
            "their own account; only administrators can change others or the flag.",
            :update,
            _mcp_tool_update_user,
            "user_id" => _mcp_id("user"),
            "first_name" => _mcp_property("string", "First name."),
            "last_name" => _mcp_property("string", "Last name."),
            "password" => _mcp_property("string", "New password."),
            "is_admin" => _mcp_property("boolean", "Whether the user is an administrator.");
            required=["user_id"],
        ),
        _mcp_tool_spec(
            "delete_user",
            "Delete a user account and its permissions. The default administrator " *
            "cannot be deleted. This cannot be undone.",
            :delete,
            _mcp_tool_delete_user,
            "user_id" => _mcp_id("user");
            required=["user_id"],
        ),
    ]
end
