# Authentication

## Auth disabled (default)

`DEARDIARY_ENABLE_AUTH` defaults to `false`. In this mode the server's
`AuthMiddleware` does not inspect any token. Every request is processed as the
seeded `default` admin user. No credentials are needed. Web pages on other origins are
refused until you list them; see [Web apps on other origins](@ref).

Connect without a username or password:

```julia
client = connect("http://127.0.0.1:9000")
```

## Enabling auth

Set `DEARDIARY_ENABLE_AUTH=true` in the env file and restart the server. All routes
except `POST /auth` and `GET /health` require a valid `Authorization: Bearer <token>`
header. Starting the server with auth enabled and the default `DEARDIARY_JWT_SECRET`
raises an error: set a strong, unique secret first.

## The built-in administrator

Every database starts with an administrator whose username and password are both `default`.
The account cannot be deleted or demoted, so change its password before other people can
reach the server. Do it on the dashboard's `/settings` page, or with the client:

```julia
client = connect("http://127.0.0.1:9000"; username="default", password="default")
update_user(client, client.user.id; password="a-strong-password")
```

[`run`](@ref DearDiary.run) logs a warning at startup for as long as the password is still
`default`.

## Token flow

**Sign in:** `POST /auth` with a JSON body:

```json
{ "username": "alice", "password": "secret" }
```

The response envelope:

```json
{
  "access_token": "<jwt>",
  "token_type": "Bearer",
  "expires_at": 1234567890,
  "user": { "id": "8f14e45f-ceea-467a-9c1e-1b1f9c0d3a52", "username": "alice", "is_admin": false, ... }
}
```

Tokens expire after 24 hours.

**Authorize requests:** attach the token to every request:

```
Authorization: Bearer <token>
```

**Refresh:** `POST /auth/refresh` with a valid (non-expired) token. Returns the
same envelope shape with a fresh token and a new `expires_at`.

## Dashboard sessions

The embedded dashboard signs in with the same credentials at `/login` on the UI port. It
stores the token from `POST /auth` in an `HttpOnly`, `SameSite=Strict` cookie that expires
with the token, and **Sign out** clears it. See [Embedded web UI](@ref) for the pages that
manage users and permissions.

Administrators grant access per project from the dashboard, using the same permission
flags as the REST API:

![The project access grid for one member, with read, create, update, and delete checkboxes per project](../assets/screenshots/user-access.png)

## Client helpers

[`connect`](@ref) handles the sign-in call and stores the returned token:

```julia
client = connect("http://127.0.0.1:9000"; username="alice", password="secret")
```

Pass an already-issued token instead:

```julia
client = connect("http://127.0.0.1:9000"; token="<jwt>")
```

[`whoami`](@ref) returns the user behind the current token and refreshes the
cached `client.user`:

```julia
user = whoami(client)
```

[`refresh_token!`](@ref) calls `POST /auth/refresh` and updates `client.token` in
place:

```julia
refresh_token!(client)
```

## Privilege rules

The `is_admin` field on a user record is a privilege boundary. A non-admin user
can update their own account (name, password) but cannot set the `is_admin` flag on
any account. Only a user with `is_admin = true` may promote or demote a user.
Attempting to set `is_admin` without admin privileges returns `403 Forbidden`. The seeded
`default` account cannot be demoted or deleted.
