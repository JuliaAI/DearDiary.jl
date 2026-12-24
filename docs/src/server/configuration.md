# Run the server

## Starting and stopping

Call [`DearDiary.run`](@ref) from a Julia session. It reads an `.env` file in the
current directory by default:

```julia
using DearDiary

DearDiary.run()                         # reads .env
DearDiary.run(; env_file="/path/.env")  # explicit path
```

`run` starts the REST API server (and the embedded dashboard when
`DEARDIARY_ENABLE_UI=true`) as non-blocking background tasks.

Requests are handled on every thread Julia was started with, so `julia -t auto` lets the
server parse, authenticate, and answer requests in parallel. Statements to the database
file run one at a time behind a lock, since DuckDB does not allow concurrent use of a
single connection.

To shut down both servers and release the database connection:

```julia
DearDiary.stop()
```

## Env file format

The parser skips empty lines and lines that start with `#`. It splits every other line on
its first `=` and uses the value as written: nothing is trimmed and quotes are kept. An
empty value is not the default. `DEARDIARY_HOST=` sets the host to an empty string, and
`DEARDIARY_PORT=` fails to parse. To keep a default, omit the line or comment it out.

`.env.sample` in the repository lists every variable with its default filled in and the
filesystem and S3 lines commented out. Copy it to `.env` and change what you need. When
the file does not exist, `run` uses the defaults.

## Configuration reference

All settings are read from the env file at startup. The table below lists every
`DEARDIARY_*` variable, its default, and what it controls.

| Variable | Default | Meaning |
|---|---|---|
| `DEARDIARY_HOST` | `127.0.0.1` | Address the REST API server binds to. |
| `DEARDIARY_PORT` | `9000` | Port the REST API server listens on. |
| `DEARDIARY_DB_FILE` | `deardiary.db` | Path to the DuckDB database file. Created on first run if absent. |
| `DEARDIARY_JWT_SECRET` | `deardiary_secret` | Secret used to sign and verify JWTs. Replace with a strong random value before enabling auth. |
| `DEARDIARY_ENABLE_AUTH` | `false` | Set `true` to require bearer tokens on every request except `POST /auth` and `GET /health`, and a sign-in on the dashboard. |
| `DEARDIARY_CORS_ORIGINS` | _(empty)_ | Comma-separated origins of the web apps that may call the REST API from a browser. `*` allows any. See [Web apps on other origins](@ref). |
| `DEARDIARY_ARTIFACT_BACKEND` | `inline` | Storage backend for artifact bytes: `inline` (stored in the database), `filesystem`, or `s3`. |
| `DEARDIARY_ARTIFACT_FS_ROOT` | `<cwd>/deardiary_artifacts` | Root directory for the `filesystem` backend. Created on first write. Ignored for other backends. |
| `DEARDIARY_ARTIFACT_S3_BUCKET` | _(empty)_ | S3 bucket name. Required for the `s3` backend. |
| `DEARDIARY_ARTIFACT_S3_ENDPOINT` | _(empty)_ | Scheme and host for S3 requests, e.g. `https://s3.us-east-1.amazonaws.com` or `http://localhost:9000` for MinIO. |
| `DEARDIARY_ARTIFACT_S3_REGION` | `us-east-1` | Region used in the SigV4 credential scope. |
| `DEARDIARY_ARTIFACT_S3_ACCESS_KEY` | _(empty)_ | SigV4 access key for the `s3` backend. |
| `DEARDIARY_ARTIFACT_S3_SECRET_KEY` | _(empty)_ | SigV4 secret key for the `s3` backend. |
| `DEARDIARY_ENABLE_UI` | `true` | Set `false` to skip booting the embedded dashboard. The REST API continues to run. |
| `DEARDIARY_UI_HOST` | `127.0.0.1` | Address the dashboard binds to. |
| `DEARDIARY_UI_PORT` | `9001` | Port the dashboard listens on. |

## Web apps on other origins

When a page calls a server other than its own, the browser sends the page's origin along.
The REST API answers `403 ORIGIN_NOT_ALLOWED` and does nothing else if that origin is not in
`DEARDIARY_CORS_ORIGINS`. List the origin of each web app that calls the API, with its
scheme and port and no trailing slash:

```text
DEARDIARY_CORS_ORIGINS=https://app.example.com,http://localhost:5173
```

The dashboard, the Julia client, the MCP server, and tools such as `curl` need no entry.

!!! warning
    `DEARDIARY_CORS_ORIGINS=*` allows every web page. With authentication off, any page that
    reaches the server can then read, change, and delete your projects. `run` logs a warning
    when it starts with both.

## Example `.env` file

```text
DEARDIARY_HOST=0.0.0.0
DEARDIARY_PORT=9000
DEARDIARY_DB_FILE=/data/deardiary.db
DEARDIARY_ENABLE_AUTH=true
DEARDIARY_JWT_SECRET=replace-with-a-strong-random-secret
DEARDIARY_CORS_ORIGINS=https://app.example.com,https://admin.example.com
DEARDIARY_ARTIFACT_BACKEND=filesystem
DEARDIARY_ARTIFACT_FS_ROOT=/data/artifacts
DEARDIARY_ENABLE_UI=false
```

!!! warning
    When `DEARDIARY_ENABLE_AUTH=true`, `run` will throw an error if
    `DEARDIARY_JWT_SECRET` is still set to the built-in default
    `"deardiary_secret"`. Set a strong, unique secret before enabling auth.
