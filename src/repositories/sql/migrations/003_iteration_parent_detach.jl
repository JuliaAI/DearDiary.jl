# `SQL_CREATE_ITERATION` without the foreign key on `parent_iteration_id`. The baseline keeps
# the constrained version so a fresh database replays the same history as an upgraded one.
const SQL_CREATE_ITERATION_WITHOUT_PARENT_KEY = """
    CREATE TABLE iteration (
        id VARCHAR PRIMARY KEY DEFAULT uuid(),
        experiment_id VARCHAR NOT NULL,
        notes TEXT DEFAULT '',
        created_date TEXT NOT NULL CHECK (created_date <> ''),
        end_date TEXT DEFAULT '',
        parent_iteration_id VARCHAR,
        status_id BIGINT NOT NULL DEFAULT 1 CHECK (status_id IN (1, 2, 3, 4)),
        error_message TEXT DEFAULT '',
        julia_version TEXT DEFAULT '',
        git_sha TEXT DEFAULT '',
        git_dirty BIGINT NOT NULL DEFAULT 0,
        entrypoint TEXT DEFAULT '',
        project_toml TEXT DEFAULT '',
        manifest_toml TEXT DEFAULT '',
        FOREIGN KEY(experiment_id) REFERENCES experiment(id)
    )
    """

# `iteration` first, then every table with a foreign key to it: DuckDB refuses to drop a
# table while another one references it.
const _ITERATION_TABLES = (
    "iteration", "parameter", "metric", "iteration_tag", "model_version"
)

"""
    MIGRATION_003_ITERATION_PARENT_DETACH

Recreates `iteration` without the foreign key on `parent_iteration_id` so a parent can be
deleted after its children have logged data. DuckDB runs an update of a column with a
foreign key as a delete followed by an insert, and the keys from `parameter`, `metric`,
`iteration_tag`, and `model_version` reject the delete, so the children could not be
detached. [`create_iteration`](@ref) and [`delete_iteration`](@ref) keep the lineage
consistent instead.

The tables that reference `iteration` are rebuilt with it, the same way
[`MIGRATION_002_MODEL_NAME_RENAME`](@ref) rebuilds the registry.
"""
const MIGRATION_003_ITERATION_PARENT_DETACH = Migration(
    3,
    "iteration_parent_detach",
    [
        "BEGIN TRANSACTION",
        ["CREATE TABLE $(t)_backup AS SELECT * FROM $(t)" for t in _ITERATION_TABLES]...,
        ["DROP TABLE $(t)" for t in reverse(_ITERATION_TABLES)]...,
        SQL_CREATE_ITERATION_WITHOUT_PARENT_KEY,
        SQL_CREATE_PARAMETER,
        SQL_CREATE_METRIC,
        SQL_CREATE_ITERATIONTAG,
        SQL_CREATE_MODELVERSION,
        [
            "INSERT INTO $(t) BY NAME SELECT * FROM $(t)_backup" for t in _ITERATION_TABLES
        ]...,
        ["DROP TABLE $(t)_backup" for t in _ITERATION_TABLES]...,
        "COMMIT",
        "CHECKPOINT",
    ],
)
