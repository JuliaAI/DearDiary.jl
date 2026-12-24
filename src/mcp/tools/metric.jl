# A metric's final value is the one at its highest step, the latest recorded on a tie.
function _mcp_final_metrics(metrics::AbstractVector{Metric})::Dict{String,Any}
    latest = Dict{String,Metric}()
    for metric in metrics
        current = get(latest, metric.key, nothing)
        if isnothing(current) ||
            (metric.step, metric.recorded_at) > (current.step, current.recorded_at)
            latest[metric.key] = metric
        end
    end
    return Dict{String,Any}(key => lower_float(metric.value) for (key, metric) in latest)
end

function _mcp_tool_list_metrics(target::Tuple, args::AbstractDict)
    iteration = _mcp_get_iteration(target, _mcp_required(args, "iteration_id"))
    key = _mcp_optional(args, "key")
    metrics = _mcp_all(get_metrics, target, iteration.id)
    isnothing(key) || filter!(metric -> metric.key == key, metrics)
    sort!(metrics; by=metric -> (metric.key, metric.step, metric.recorded_at))
    return Dict{String,Any}("metrics" => _mcp_record.(metrics))
end

function _mcp_tool_get_metric_history(target::Tuple, args::AbstractDict)
    iteration = _mcp_get_iteration(target, _mcp_required(args, "iteration_id"))
    key = _mcp_required(args, "key")
    metrics = filter(m -> m.key == key, _mcp_all(get_metrics, target, iteration.id))
    isempty(metrics) &&
        throw(MCPToolError("Iteration $(iteration.id) has no metric $(key)."))
    sort!(metrics; by=metric -> (metric.step, metric.recorded_at))
    return Dict{String,Any}(
        "iteration_id" => iteration.id,
        "key" => key,
        "points" => [
            Dict{String,Any}(
                "step" => metric.step,
                "value" => lower_float(metric.value),
                "recorded_at" => string(metric.recorded_at),
            ) for metric in metrics
        ],
    )
end

function _mcp_metric_value(value)::Float64
    value isa Real && !(value isa Bool) && return Float64(value)
    throw(MCPToolError("Metric values must be numbers."))
end

function _mcp_log_metrics(::Tuple{}, iteration_id, metrics, step)
    result = log_metrics(iteration_id, metrics; step=step)
    result.status === Created && return result.ids
    throw(MCPToolError(_mcp_upsert_message(result.status, "metric")))
end
function _mcp_log_metrics(target::Tuple{Client}, iteration_id, metrics, step)
    return log_metrics(target..., iteration_id, metrics; step=step)
end

function _mcp_tool_log_metrics(target::Tuple, args::AbstractDict)
    iteration = _mcp_get_iteration(target, _mcp_required(args, "iteration_id"))
    metrics = Dict{String,Float64}(
        String(key) => _mcp_metric_value(value) for
        (key, value) in _mcp_required(args, "metrics")
    )
    isempty(metrics) && throw(MCPToolError("Pass at least one metric."))
    step = _mcp_optional(args, "step")
    ids = _mcp_log_metrics(target, iteration.id, metrics, step)
    return Dict{String,Any}("metric_ids" => ids)
end

function _mcp_update_metric(::Tuple{}, id, key, value, step)
    return _mcp_updated(update_metric(id, key, value; step=step), "metric")
end
function _mcp_update_metric(target::Tuple{Client}, id, key, value, step)
    return update_metric(target..., id; key=key, value=value, step=step)
end

function _mcp_tool_update_metric(target::Tuple, args::AbstractDict)
    id = _mcp_required(args, "metric_id")
    _mcp_found(get_metric(target..., id), "metric", id)
    value = _mcp_optional(args, "value")
    value = isnothing(value) ? nothing : _mcp_metric_value(value)
    _mcp_update_metric(
        target, id, _mcp_optional(args, "key"), value, _mcp_optional(args, "step")
    )
    return Dict{String,Any}("metric" => _mcp_record(get_metric(target..., id)))
end

function _mcp_tool_delete_metric(target::Tuple, args::AbstractDict)
    id = _mcp_required(args, "metric_id")
    _mcp_deleted(delete_metric(target..., id), "metric", id)
    return Dict{String,Any}("deleted" => id)
end

function _mcp_metric_tools()::Vector{MCPToolSpec}
    return [
        _mcp_tool_spec(
            "list_metrics",
            "List the logged metric points of an iteration with their ids, optionally " *
            "for one metric name.",
            :read,
            _mcp_tool_list_metrics,
            _mcp_id_arg("iteration"),
            "key" => _mcp_property("string", "Only this metric name.");
            required=["iteration_id"],
        ),
        _mcp_tool_spec(
            "get_metric_history",
            "Get every logged value of one metric of an iteration, ordered by step.",
            :read,
            _mcp_tool_get_metric_history,
            _mcp_id_arg("iteration"),
            "key" => _mcp_property("string", "Metric name, e.g. \"loss\".");
            required=["iteration_id", "key"],
        ),
        _mcp_tool_spec(
            "log_metrics",
            "Record metric values on a running iteration, all at the same step.",
            :create,
            _mcp_tool_log_metrics,
            _mcp_id_arg("iteration"),
            "metrics" => _mcp_property(
                "object",
                "Metric names mapped to numeric values.",
                "additionalProperties" => Dict{String,Any}("type" => "number"),
            ),
            "step" => _mcp_property(
                "integer", "Training step. Defaults to the next step of each metric."
            );
            required=["iteration_id", "metrics"],
        ),
        _mcp_tool_spec(
            "update_metric",
            "Change a metric point's name, value, or step. Only on a running iteration.",
            :update,
            _mcp_tool_update_metric,
            "metric_id" => _mcp_id("metric point"),
            "key" => _mcp_property("string", "New metric name."),
            "value" => _mcp_property("number", "New value."),
            "step" => _mcp_property("integer", "New step.");
            required=["metric_id"],
        ),
        _mcp_tool_spec(
            "delete_metric",
            "Delete a metric point. Only on a running iteration.",
            :delete,
            _mcp_tool_delete_metric,
            "metric_id" => _mcp_id("metric point");
            required=["metric_id"],
        ),
    ]
end
