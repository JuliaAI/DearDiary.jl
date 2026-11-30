"""
    mcp_call(spec::MCPToolSpec, backend::MCPBackend, args::AbstractDict)::@NamedTuple{result::Dict{String,Any}, is_error::Bool}

Answer one tool call. A refusal or failure comes back with `is_error = true` and an
`"error"` message the model can act on, instead of throwing.
"""
function mcp_call(
    spec::MCPToolSpec, backend::MCPBackend, args::AbstractDict
)::@NamedTuple{result::Dict{String,Any}, is_error::Bool}
    try
        result = _mcp_with_backend(target -> spec.run(target, args), backend)
        return (result=result, is_error=false)
    catch err
        message = err isa MCPToolError ? err.message : sprint(showerror, err)
        if backend isa MCPLocalBackend && occursin("lock", lowercase(message))
            message *=
                "\nAnother process holds the database file. Run the MCP server against " *
                "a DearDiary server instead, with `DearDiary.run_mcp(url; ...)`."
        end
        return (result=Dict{String,Any}("error" => message), is_error=true)
    end
end

"""
    mcp_read(spec::MCPResourceSpec, backend::MCPBackend, vars::AbstractDict)

Read one resource. Returns a JSON-ready `Dict` or a `(bytes, mime_type)` tuple, and throws
[`MCPToolError`](@ref) for an unknown id.
"""
function mcp_read(spec::MCPResourceSpec, backend::MCPBackend, vars::AbstractDict)
    return _mcp_with_backend(target -> spec.run(target, vars), backend)
end

# Implemented by the ModelContextProtocol extension: `_mcp_server` builds the server and
# `_serve_mcp` builds it and blocks serving it.
function _mcp_server end
function _serve_mcp end

function _require_mcp_extension()
    if isnothing(Base.get_extension(@__MODULE__, :DearDiaryModelContextProtocolExt))
        throw(
            ErrorException(
                "The MCP server needs ModelContextProtocol.jl. Install it and run " *
                "`using ModelContextProtocol` before calling `DearDiary.run_mcp`.",
            ),
        )
    end
end

"""
    run_mcp(; file_name::String="deardiary.db", port=nothing)
    run_mcp(url::AbstractString; username=nothing, password=nothing, token=nothing, port=nothing)

Serve DearDiary to MCP clients such as Claude Code, and block until the client closes the
connection. The server exposes the whole tracking API as tools (projects, experiments,
iterations, parameters, metrics, artifacts, tags, the model registry, users, and
permissions), the records as `deardiary://` resources, and prompts for common analyses.
Tools that change or delete records are annotated so clients can ask before running them.

Without `url`, the tools work on the local database `file_name`, opening it for each call
and closing it right after. DuckDB lets a single process open a file at a time, so a call
fails while a training script has the database open. The local database has no
authentication, so the tools act as the default administrator. With `url`, the tools go
through a running DearDiary server with a [`Client`](@ref), so the server's permissions
apply. Pass `username` and `password` to sign in (and sign in again when the token
expires), or `token` for an already-issued token.

The server speaks stdio by default. Pass `port` to serve Streamable HTTP on
`127.0.0.1:port` instead. It only listens on the loopback interface; reach a shared
deployment through a DearDiary server with `url`.

Requires `using ModelContextProtocol`, which loads the `DearDiaryModelContextProtocolExt`
extension.
"""
function run_mcp(; file_name::String="deardiary.db", port::Optional{Integer}=nothing)
    _require_mcp_extension()
    return _serve_mcp(MCPLocalBackend(file_name); port=port)
end

function run_mcp(
    url::AbstractString;
    username::Optional{AbstractString}=nothing,
    password::Optional{AbstractString}=nothing,
    token::Optional{AbstractString}=nothing,
    port::Optional{Integer}=nothing,
)
    _require_mcp_extension()
    client = connect(url; username=username, password=password, token=token)
    backend = MCPRemoteBackend(
        client,
        String(url),
        isnothing(username) ? nothing : String(username),
        isnothing(password) ? nothing : String(password),
    )
    return _serve_mcp(backend; port=port)
end
