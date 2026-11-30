const _MCP_LOCAL_LOCK = ReentrantLock()

# Calls are serialised so one call's close cannot pull the database from under another.
# Opening and closing log at info level, which the MCP logger would forward to the client
# on every call, so those two run without a logger. Failures still throw.
function _mcp_with_backend(f::Function, backend::MCPLocalBackend)
    quiet = Base.CoreLogging.NullLogger()
    return lock(_MCP_LOCAL_LOCK) do
        Base.CoreLogging.with_logger(quiet) do
            initialize_database(; file_name=backend.file_name)
        end
        try
            f(())
        finally
            Base.CoreLogging.with_logger(close_database, quiet)
        end
    end
end

function _mcp_with_backend(f::Function, backend::MCPRemoteBackend)
    try
        return f((backend.client,))
    catch err
        can_sign_in = !(isnothing(backend.username)) && !(isnothing(backend.password))
        (err isa ClientError && err.status == 401 && can_sign_in) || rethrow()
        backend.client = connect(
            backend.url; username=backend.username, password=backend.password
        )
        return f((backend.client,))
    end
end

# The client listings stop at the first page, so walk every page on a remote server. The
# REST API caps a page at 200 rows.
_mcp_all(f::Function, ::Tuple{}, args...) = f(args...)
function _mcp_all(f::Function, target::Tuple{Client}, args...)
    page = f(target..., args..., Pagination(200, 0))
    records = copy(page.data)
    while !(isempty(page.data)) && length(records) < page.total
        page = f(target..., args..., Pagination(200, length(records)))
        append!(records, page.data)
    end
    return records
end
