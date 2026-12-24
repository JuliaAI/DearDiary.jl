function _mcp_required(args::AbstractDict, key::String)
    value = get(args, key, nothing)
    if isnothing(value) || (value isa AbstractString && isempty(value))
        throw(MCPToolError("Missing required argument `$(key)`."))
    end
    return value
end

_mcp_optional(args::AbstractDict, key::String) = get(args, key, nothing)

function _mcp_found(record, kind::String, id::AbstractString)
    isnothing(record) && throw(MCPToolError("No $(kind) with id $(id)."))
    return record
end

function _mcp_enum(::Type{E}, value::AbstractString)::E where {E<:Enum}
    for instance in instances(E)
        uppercase(value) == string(instance) && return instance
    end
    names = join(string.(instances(E)), ", ")
    throw(MCPToolError("Unknown $(nameof(E)) $(repr(value)). Expected one of $(names)."))
end
_mcp_enum(::Type{E}, ::Nothing) where {E<:Enum} = nothing

# Local services report failures through their return value, the client throws. These
# turn both into a value or an `MCPToolError`.
function _mcp_upsert_message(status::Type{<:UpsertResult}, kind::String)::String
    status === Duplicate && return "A $(kind) with those values already exists."
    status === Unprocessable && return (
        "The $(kind) was refused: a referenced id does not exist, a value is invalid, " *
        "or the iteration has already ended."
    )
    return "The database refused the $(kind) change."
end

function _mcp_created(result::NamedTuple, kind::String)::String
    result.status === Created && return result.id
    throw(MCPToolError(_mcp_upsert_message(result.status, kind)))
end
_mcp_created(id::AbstractString, ::String)::String = String(id)
_mcp_created(iteration::Iteration, ::String)::String = iteration.id

function _mcp_updated(status::Type{<:UpsertResult}, kind::String)
    status === Updated && return nothing
    throw(MCPToolError(_mcp_upsert_message(status, kind)))
end
_mcp_updated(::Nothing, ::String) = nothing

function _mcp_deleted(deleted::Bool, kind::String, id::AbstractString)
    deleted && return nothing
    throw(
        MCPToolError(
            "Could not delete $(kind) $(id). It may not exist, or something still " *
            "references it, such as a model version or an attached tag.",
        ),
    )
end
_mcp_deleted(::Nothing, ::String, ::AbstractString) = nothing

# The fields of a record as JSON. Enum ids become their names (`status_id` becomes
# `status`), dates become ISO strings, and bulky or secret fields stay out.
_mcp_omitted(::Type{<:ResultType}) = ()
_mcp_omitted(::Type{Iteration}) = (:project_toml, :manifest_toml)
_mcp_omitted(::Type{Resource}) = (:data,)

function _mcp_record(x::T)::Dict{String,Any} where {T<:ResultType}
    record = Dict{String,Any}()
    enums = _enum_fields(T)
    for name in fieldnames(T)
        (name in _hidden_fields(T) || name in _mcp_omitted(T)) && continue
        value = getfield(x, name)
        if haskey(enums, name)
            record[replace(string(name), "_id" => "")] = _enum_label(enums[name], value)
        elseif value isa DateTime
            record[string(name)] = string(value)
        elseif value isa Float64
            record[string(name)] = lower_float(value)
        else
            record[string(name)] = value
        end
    end
    return record
end

function _mcp_schema(properties::Pair...; required::Vector{String}=String[])
    return Dict{String,Any}(
        "type" => "object",
        "properties" => Dict{String,Any}(properties...),
        "required" => required,
    )
end

function _mcp_property(type::String, description::String, extra::Pair...)
    return Dict{String,Any}("type" => type, "description" => description, extra...)
end

_mcp_id(kind::String) = _mcp_property("string", "Id of the $(kind).")
function _mcp_enum_property(::Type{E}, description::String) where {E<:Enum}
    return _mcp_property("string", description, "enum" => string.(collect(instances(E))))
end

_mcp_id_arg(kind::String) = "$(kind)_id" => _mcp_id(kind)
_mcp_name_arg() = "name" => _mcp_property("string", "Name.")
_mcp_description_arg() = "description" => _mcp_property("string", "Free-text description.")

function _mcp_tool_spec(
    name::String,
    description::String,
    effect::Symbol,
    run::Function,
    properties::Pair...;
    required::Vector{String}=String[],
)::MCPToolSpec
    return MCPToolSpec(
        name, description, _mcp_schema(properties...; required=required), effect, run
    )
end
