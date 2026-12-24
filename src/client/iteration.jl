"""
    get_iteration(client::Client, id::AbstractString)::Optional{Iteration}

Fetch an [`Iteration`](@ref) via `GET /iteration/{id}`. Returns `nothing` when the server
replies 404 and raises [`ClientError`](@ref) for other failures. Requires
[`ReadPermission`](@ref) on the iteration's project.
"""
function get_iteration(client::Client, id::AbstractString)::Optional{Iteration}
    try
        return Iteration(_json(_request(client, "GET", "/iteration/$id")))
    catch err
        err isa ClientError && err.status == 404 && return nothing
        rethrow(err)
    end
end

"""
    get_iterations(client::Client, experiment_id::AbstractString)::Array{Iteration,1}

Returns the first page (default limit) of [`Iteration`](@ref) records under `experiment_id`,
discarding the pagination envelope.
"""
function get_iterations(client::Client, experiment_id::AbstractString)::Array{Iteration,1}
    return get_iterations(client, experiment_id, Pagination(50, 0)).data
end

"""
    get_iterations(client::Client, experiment_id::AbstractString, page::Pagination)::PaginatedResponse{Iteration}

Fetch a page of [`Iteration`](@ref) records under `experiment_id` via
`GET /iteration/experiment/{experiment_id}?limit=…&offset=…`.
"""
function get_iterations(
    client::Client, experiment_id::AbstractString, page::Pagination
)::PaginatedResponse{Iteration}
    response = _request(
        client,
        "GET",
        "/iteration/experiment/$experiment_id";
        query=Dict("limit" => page.limit, "offset" => page.offset),
    )
    return _paginated(Iteration, _json(response))
end

"""
    get_child_iterations(client::Client, parent_id::AbstractString)::Array{Iteration,1}

Fetch the direct children of `parent_id` via `GET /iteration/{parent_id}/children`. Returns
an empty array when no children exist. Requires [`ReadPermission`](@ref) on the iteration's
project.
"""
function get_child_iterations(client::Client, parent_id::AbstractString)::Array{Iteration,1}
    response = _request(client, "GET", "/iteration/$parent_id/children")
    decoded = JSON.parse(String(response.body))
    return [Iteration(item) for item in decoded]
end

"""
    create_iteration(client::Client, experiment_id::AbstractString; parent_iteration_id=nothing)::Iteration

Open a fresh [`Iteration`](@ref) under `experiment_id` via
`POST /iteration/experiment/{experiment_id}` and fetch the freshly-created row so the
caller can immediately use its `id` and `created_date`. The parent experiment must be
[`IN_PROGRESS`](@ref). Requires [`CreatePermission`](@ref) on the owning project.

When `parent_iteration_id` is supplied, the new row is registered as a child of the given
iteration (HPO trial, distributed worker, nested CV fold). The parent must belong to the
same `experiment_id`.
"""
function create_iteration(
    client::Client,
    experiment_id::AbstractString;
    parent_iteration_id::Optional{<:AbstractString}=nothing,
)::Iteration
    query = if (isnothing(parent_iteration_id))
        nothing
    else
        Dict("parent_iteration_id" => parent_iteration_id)
    end
    response = _request(client, "POST", "/iteration/experiment/$experiment_id"; query=query)
    iteration_id = _json(response)["iteration_id"]
    return get_iteration(client, iteration_id)
end

"""
    update_iteration(client::Client, id::AbstractString; notes=nothing, end_date=nothing, status=nothing, error_message=nothing)::Nothing

Patch an [`Iteration`](@ref) via `PATCH /iteration/{id}`. Any keyword left as `nothing` is
left untouched server-side. Once an iteration has an `end_date` set, the server locks it:
further updates fail with [`ClientError`](@ref) `"INVALID_PAYLOAD"`. Requires
[`UpdatePermission`](@ref) on the owning project.

`status` accepts an [`IterationStatus`](@ref) enum value; the integer is sent on the wire.
"""
function update_iteration(
    client::Client,
    id::AbstractString;
    notes::Optional{AbstractString}=nothing,
    end_date::Optional{DateTime}=nothing,
    status::Optional{IterationStatus}=nothing,
    error_message::Optional{AbstractString}=nothing,
)::Nothing
    _request(
        client,
        "PATCH",
        "/iteration/$id";
        body=Dict(
            "notes" => notes,
            "end_date" => (isnothing(end_date)) ? nothing : (string(end_date)),
            "status_id" => (isnothing(status)) ? nothing : (Integer(status)),
            "error_message" => error_message,
        ),
    )
    return nothing
end

"""
    snapshot_environment!(client::Client, id::AbstractString; entrypoint=PROGRAM_FILE)::Nothing

Capture the calling process's reproducibility state via [`capture_environment`](@ref) and
POST it to `POST /iteration/{id}/snapshot`. Requires [`UpdatePermission`](@ref) on the
iteration's project.

Capture runs **locally**: `LibGit2` and `Pkg` operate on the client process's working
tree, not the server's. The resulting metadata is wired through to the iteration row.
"""
function snapshot_environment!(
    client::Client, id::AbstractString; entrypoint::AbstractString=PROGRAM_FILE
)::Nothing
    snapshot = capture_environment(; entrypoint=entrypoint)
    _request(
        client,
        "POST",
        "/iteration/$id/snapshot";
        body=Dict(
            "julia_version" => snapshot.julia_version,
            "git_sha" => snapshot.git_sha,
            "git_dirty" => snapshot.git_dirty,
            "entrypoint" => snapshot.entrypoint,
            "project_toml" => snapshot.project_toml,
            "manifest_toml" => snapshot.manifest_toml,
        ),
    )
    return nothing
end

"""
    delete_iteration(client::Client, id::AbstractString)::Nothing

Delete an [`Iteration`](@ref) (and its [`Parameter`](@ref)s + [`Metric`](@ref)s) via
`DELETE /iteration/{id}`. Child iterations survive with their parent reference cleared.
Requires [`DeletePermission`](@ref) on the owning project.

The server refuses with `409` and code `"CONFLICT"` while a [`ModelVersion`](@ref) is
registered from the iteration; delete those versions first.
"""
function delete_iteration(client::Client, id::AbstractString)::Nothing
    _request(client, "DELETE", "/iteration/$id")
    return nothing
end
