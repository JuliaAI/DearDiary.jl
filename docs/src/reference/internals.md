# Implementation

Documented internals, for contributors. None of these are part of the public API and
they can change in any release.

## Types
The marker types and the payloads the REST API parses, and how records print.

```@docs
Base.show(::IO, ::DearDiary.ResultType)
Base.show(::IO, ::MIME"text/plain", ::T) where {T<:DearDiary.ResultType}
DearDiary.IterationSnapshotPayload
DearDiary.MetricBatchItem
DearDiary.MetricBatchPayload
DearDiary.ResultType
DearDiary.type_from_dict
DearDiary.UpsertType
```

## Database and repositories
Backend-agnostic data access over DuckDB. Every statement goes through `execute_query` or `execute_statement`.

```@docs
DearDiary.archive_production_siblings
DearDiary.delete
DearDiary.delete_all
DearDiary.duckdbify
DearDiary.execute_query
DearDiary.execute_statement
DearDiary.fetch
DearDiary.fetch_all
DearDiary.fetch_children
DearDiary.fetch_count
DearDiary.fetch_page
DearDiary.insert
DearDiary.next_metric_step
DearDiary.row_to_dict
DearDiary.seed_default_user
DearDiary.SQL_CREATE_SCHEMA_MIGRATIONS
DearDiary.update
DearDiary.with_database_lock
```

## Services
Business rules shared by the routes and the local API.

```@docs
Base.Dict(::Union{DearDiary.ResultType,DearDiary.UpsertType})
DearDiary.compare_object_fields
DearDiary.delete_metrics
DearDiary.delete_parameters
DearDiary.get_project_id
DearDiary.has_default_password
```

## REST routes
Route registration, middlewares, and helpers that turn service results into HTTP responses.

```@docs
Base.String(::Type{T}) where {T<:DearDiary.UpsertResult}
DearDiary.AdminRequiredMiddleware
DearDiary.CorsMiddleware
DearDiary.error_response
DearDiary.find
DearDiary.get_status_by_upsert_result
DearDiary.issue_token
DearDiary.parse_pagination
DearDiary.path_segments
DearDiary.ProjectPermissionRequiredMiddleware
DearDiary.SameUserOrAdminRequiredMiddleware
DearDiary.setup_auth_routes
DearDiary.setup_experiment_routes
DearDiary.setup_iteration_routes
DearDiary.setup_metric_routes
DearDiary.setup_model_routes
DearDiary.setup_modelversion_routes
DearDiary.setup_parameter_routes
DearDiary.setup_project_routes
DearDiary.setup_resource_routes
DearDiary.setup_tag_routes
DearDiary.setup_user_routes
DearDiary.setup_userpermission_routes
DearDiary.upsert_to_error_code
```

## Configuration
```@docs
DearDiary.load_config
```

## HTTP client
The HTTP layer behind the `Client` methods.

```@docs
DearDiary._json
DearDiary._paginated
DearDiary._request
```

## Artifact storage
```@docs
DearDiary._default_s3_transport
DearDiary.sigv4_sign!
```

## Reproducibility
```@docs
DearDiary._git_state
DearDiary._pkg_state
```

## MCP server
The specs behind `run_mcp`. The ModelContextProtocol extension turns them into tools, resources, and prompts.

```@docs
DearDiary.mcp_call
DearDiary.mcp_prompt_specs
DearDiary.mcp_read
DearDiary.mcp_resource_specs
DearDiary.mcp_tool_specs
DearDiary.MCPPromptSpec
DearDiary.MCPResourceSpec
DearDiary.MCPToolError
DearDiary.MCPToolSpec
```

The dashboard's internals are on [Dashboard implementation](@ref).
