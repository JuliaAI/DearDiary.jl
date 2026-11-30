"""
    mcp_prompt_specs()::Vector{MCPPromptSpec}

The MCP prompts [`run_mcp`](@ref) serves: ready-made requests that walk the model through
common analyses with the tools.
"""
function mcp_prompt_specs()::Vector{MCPPromptSpec}
    return [
        MCPPromptSpec(
            "analyze_experiment",
            "Explain what drove the results of an experiment.",
            [("experiment_id", "Id of the experiment.", true)],
            "Analyze DearDiary experiment {experiment_id}. Use list_iterations to read " *
            "every run, then compare_iterations on the best and worst runs. Explain " *
            "which parameters most affected the final metrics, point out failed or " *
            "killed runs, and suggest what to try next. Use get_metric_history on the " *
            "best run to say whether training had converged.",
        ),
        MCPPromptSpec(
            "diagnose_iteration",
            "Find out why an iteration failed or underperformed.",
            [("iteration_id", "Id of the iteration.", true)],
            "Diagnose DearDiary iteration {iteration_id}. Read it with get_iteration, " *
            "including its error message and notes, and the metric histories that " *
            "matter. Find a successful iteration in the same experiment with " *
            "list_iterations and compare the two with compare_iterations. If both have " *
            "environment snapshots, check get_environment for package differences. " *
            "Explain the most likely cause and how to fix it.",
        ),
        MCPPromptSpec(
            "register_best_iteration",
            "Pick the best iteration of an experiment and register it as a model " *
            "version.",
            [
                ("experiment_id", "Id of the experiment.", true),
                ("metric", "Metric that decides the best run, e.g. accuracy.", true),
                ("goal", "maximize or minimize the metric. Defaults to maximize.", false),
                ("model_name", "Name of the model to register under.", false),
            ],
            "In DearDiary experiment {experiment_id}, find the iteration with the best " *
            "final {metric}{?goal? ({goal})} among the SUCCEEDED runs, using " *
            "list_iterations. Show the top three before changing anything. Then use " *
            "list_models on the experiment's project to find{?model_name? the model " *
            "named {model_name}} or create one with create_model, and register the best " *
            "iteration with register_model_version, attaching its model artifact if " *
            "list_artifacts shows one. Ask before moving any version to PRODUCTION.",
        ),
        MCPPromptSpec(
            "compare_iterations",
            "Compare two or more iterations.",
            [("iteration_ids", "Comma-separated iteration ids.", true)],
            "Compare DearDiary iterations {iteration_ids} with compare_iterations. " *
            "Summarize how their parameters differ, which one did best on each metric, " *
            "and how their training curves (get_metric_history) differ.",
        ),
    ]
end
