"""
    MCPToolSpec

A tool served by [`run_mcp`](@ref): its name, the description shown to the model, the JSON
Schema of its arguments, its effect (`:read`, `:create`, `:update`, or `:delete`, which
becomes the tool annotations), and the function that answers a call. `run` receives the
backend target (`()` for the local database, `(client,)` for a remote server) and the call
arguments, and returns a JSON-ready `Dict`.
"""
struct MCPToolSpec
    name::String
    description::String
    input_schema::Dict{String,Any}
    effect::Symbol
    run::Function
end

"""
    MCPResourceSpec

A family of MCP resources served by [`run_mcp`](@ref) under `uri_template` (RFC 6570
`{var}` placeholders). `run` receives the backend target and the placeholder values and
returns a JSON-ready `Dict`, or a `(bytes, mime_type)` tuple for raw content.
"""
struct MCPResourceSpec
    uri_template::String
    name::String
    description::String
    mime_type::String
    run::Function
end

"""
    MCPPromptSpec

A prompt served by [`run_mcp`](@ref). `arguments` holds `(name, description, required)`
for each argument, and `template` is the user message, with `{name}` placeholders.
"""
struct MCPPromptSpec
    name::String
    description::String
    arguments::Vector{Tuple{String,String,Bool}}
    template::String
end

abstract type MCPBackend end

# A local database file, opened for each call and closed right after so training scripts
# can keep writing to it between calls. DuckDB allows one writer process per file.
struct MCPLocalBackend <: MCPBackend
    file_name::String
end

# A running DearDiary server reached through `Client`. The credentials are kept to sign in
# again once the token expires.
mutable struct MCPRemoteBackend <: MCPBackend
    client::Client
    url::String
    username::Optional{String}
    password::Optional{String}
end

"""
    MCPToolError(message::String)

A refusal the model should read, such as an unknown id. [`mcp_call`](@ref) returns it as a
tool error instead of failing the request.
"""
struct MCPToolError <: Exception
    message::String
end
