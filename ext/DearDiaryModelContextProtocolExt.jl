module DearDiaryModelContextProtocolExt

using DearDiary
using DearDiary:
    HTTP,
    JSON,
    MCPBackend,
    MCPPromptSpec,
    MCPResourceSpec,
    MCPToolSpec,
    Optional,
    mcp_call,
    mcp_prompt_specs,
    mcp_read,
    mcp_resource_specs,
    mcp_tool_specs
using ModelContextProtocol

const INSTRUCTIONS = """
DearDiary is an experiment tracker for machine learning runs. Projects hold experiments
and a model registry, experiments hold iterations (training runs) and artifacts (files),
and iterations hold parameters, metrics, tags, and an environment snapshot. Every tool
takes ids, so start with list_projects, then list_experiments and list_iterations. Use
compare_iterations to explain why runs differ and get_metric_history to read a training
curve. An iteration is locked once it ends, so its parameters, metrics, and tags can no
longer change. Deletes cannot be undone; confirm them with the user first."""

const ANNOTATIONS = Dict(
    :read => Dict{String,Any}(
        "readOnlyHint" => true, "idempotentHint" => true, "openWorldHint" => false
    ),
    :create => Dict{String,Any}(
        "readOnlyHint" => false,
        "destructiveHint" => false,
        "idempotentHint" => false,
        "openWorldHint" => false,
    ),
    :update => Dict{String,Any}(
        "readOnlyHint" => false,
        "destructiveHint" => true,
        "idempotentHint" => true,
        "openWorldHint" => false,
    ),
    :delete => Dict{String,Any}(
        "readOnlyHint" => false,
        "destructiveHint" => true,
        "idempotentHint" => true,
        "openWorldHint" => false,
    ),
)

function _tool(spec::MCPToolSpec, backend::MCPBackend)::MCPTool
    handler = function (args)
        outcome = mcp_call(spec, backend, args)
        content = [Dict{String,Any}("type" => "text", "text" => JSON.json(outcome.result))]
        return CallToolResult(;
            content=content,
            structured_content=outcome.is_error ? nothing : outcome.result,
            is_error=outcome.is_error,
        )
    end
    return MCPTool(;
        name=spec.name,
        description=spec.description,
        input_schema=spec.input_schema,
        handler=handler,
        annotations=ANNOTATIONS[spec.effect],
    )
end

function _contents(uri, value, mime_type::String)
    if value isa Tuple
        data, content_type = value
        if startswith(content_type, "text/") || content_type in
           ("application/json", "application/toml", "application/yaml", "image/svg+xml")
            return TextResourceContents(;
                uri=HTTP.URI(string(uri)), mime_type=content_type, text=String(copy(data))
            )
        end
        return BlobResourceContents(;
            uri=HTTP.URI(string(uri)), mime_type=content_type, blob=data
        )
    end
    return TextResourceContents(;
        uri=HTTP.URI(string(uri)), mime_type=mime_type, text=JSON.json(value)
    )
end

function _resource(spec::MCPResourceSpec, backend::MCPBackend)
    if !(occursin('{', spec.uri_template))
        return MCPResource(;
            uri=spec.uri_template,
            name=spec.name,
            description=spec.description,
            mime_type=spec.mime_type,
            data_provider=() -> _contents(
                spec.uri_template,
                mcp_read(spec, backend, Dict{String,Any}()),
                spec.mime_type,
            ),
        )
    end
    return ResourceTemplate(;
        name=spec.name,
        uri_template=spec.uri_template,
        description=spec.description,
        mime_type=spec.mime_type,
        data_provider=(uri, vars) ->
            _contents(uri, mcp_read(spec, backend, Dict{String,Any}(vars)), spec.mime_type),
    )
end

function _prompt(spec::MCPPromptSpec)::MCPPrompt
    return MCPPrompt(;
        name=spec.name,
        description=spec.description,
        arguments=[
            PromptArgument(; name=name, description=description, required=required) for
            (name, description, required) in spec.arguments
        ],
        messages=[PromptMessage(; content=TextContent(; text=spec.template))],
    )
end

function DearDiary._mcp_server(backend::MCPBackend)
    resources = [_resource(spec, backend) for spec in mcp_resource_specs()]
    return mcp_server(;
        name="deardiary",
        version=string(pkgversion(DearDiary)),
        title="DearDiary",
        description="Track, read, and manage machine learning experiments in DearDiary.",
        instructions=INSTRUCTIONS,
        tools=[_tool(spec, backend) for spec in mcp_tool_specs()],
        resources=MCPResource[r for r in resources if r isa MCPResource],
        resource_templates=ResourceTemplate[r for r in resources if r isa ResourceTemplate],
        prompts=[_prompt(spec) for spec in mcp_prompt_specs()],
    )
end

function DearDiary._serve_mcp(backend::MCPBackend; port::Optional{Integer}=nothing)
    server = DearDiary._mcp_server(backend)
    if !(isnothing(port))
        transport = HttpTransport(; host="127.0.0.1", port=Int(port))
        server.transport = transport
        ModelContextProtocol.connect(transport)
    end
    start!(server)
    return nothing
end

end
