# yaaa API — Bruno collection

Open this folder in Bruno (`docs/bruno/API yaaa`). Select the **local** environment.

The default variables assume the backend runs at `http://127.0.0.1:3000/api` and that you ran:

```sh
cd apps/backend
bundle exec rake db:migrate
bundle exec rake db:seed
```

Seeded accounts:

| Email | Password | Role |
| --- | --- | --- |
| `admin@example.com` | `password123` | `admin` |
| `user@example.com` | `password123` | none |

## Order to run the requests

1. **Life Check / Health**
2. **Auth / Login** — captures `enrollment_token` (first login) or `nonce` (bound device).
3. First login only: **Auth / Enroll Device** — needs `device_id` + `device_public_key`.
4. Bound device login: **Auth / Verify Device** — needs a fresh signature.
5. **Auth / Get Device**, then any **Users** / **Roles** request with the captured `token`.
6. **Users / Get Me**, **Update Me**, **Create User**, **Update User**, **Change Password**.
7. **Auth / Admin Reset Device** — admin-only recovery for a lost device. Set `user_id` to the target user.
8. **Users / Deactivate User** — run last for the target user; it revokes their device.
9. **Auth / Revoke Device** at the end — invalidates your own JWT.

## Device keys and signatures

The backend uses Ed25519. Generate a throwaway device key once:

```sh
cd "docs/bruno/API yaaa"
node scripts/device-flow.mjs init manual-device-001
```

Copy `device_id` and `device_public_key` into the **local** environment, then run
**Auth / Enroll Device**.

After **Auth / Login** captures a `nonce`, sign it:

```sh
node scripts/device-flow.mjs sign "<nonce>"
```

Copy `verify_timestamp` and `verify_signature` into the environment, then run
**Auth / Verify Device**.

The signed payload is exactly:

```text
<nonce>:<device_id>:<unix-timestamp>
```

The timestamp must be within 30 seconds of the server clock. The nonce is
single-use and expires after 60 seconds. The enrollment token expires after 300
seconds and is also single-use.

The helper writes `.device-key.json` (git-ignored). It contains the demo private
key, so do not commit or share it.

## User endpoints

All user endpoints need a valid JWT. Reads are open to any logged-in account;
writes are restricted as follows.

| Request | Permission |
| --- | --- |
| `GET /users`, `GET /users/:id`, `GET /users/me` | Any logged-in user |
| `POST /users` | `admin` |
| `PATCH /users/:id` | `admin`, or the user themself for `name` only |
| `PATCH /users/me` | The current user, `name` only |
| `PATCH /users/:id/password` | `admin`, or the user themself with `current_password` |
| `DELETE /users/:id` | `admin`; cannot deactivate yourself or the last admin |

`POST /users` and `PATCH /users/:id` accept an optional `roles` array of role
names. `PATCH` replaces the user's roles, so send the full desired set.
Passwords must be at least 8 characters. When an admin resets another user's
password, that user's device is revoked and they must enroll again.

`DELETE /users/:id` is a soft delete: it sets `is_active=false` and
`deleted_at`, revokes the user's device, and keeps attendance history. The
deactivated user's JWT stops working immediately. Admins can reactivate a user
with `PATCH /users/:id {"is_active":true}`, but the user must enroll a device
again.

Responses use envelopes:

```json
{"users": [{"id": 1, "name": "...", "roles": ["admin"]}]}
{"user": {"id": 1, "name": "...", "roles": ["admin"]}}
```

Validation failures return `{"errors":["code"]}`; lookup failures return
`{"error":"user_not_found"}`. Error codes are snake_case, for example
`email_already_exists`, `password_too_short`, `unknown_roles`,
`field_requires_admin`, `last_admin_required`, and
`invalid_current_password`.

## Admin-only requests

`POST /users`, `DELETE /users/:id`, `POST /roles`, `DELETE /roles/:id`,
`POST /roles/assign`, `DELETE /roles/revoke`, and
`DELETE /auth/devices/:user_id` call `authorize!('admin')`. Log in as
`admin@example.com` and use that JWT in `token`. A non-admin token returns
`403 {"error":"forbidden"}`.

`DELETE /auth/devices/:user_id` is the recovery path when a user loses their
device: it revokes the active device for that user, so the next login returns
`enroll_required` again. It returns `404` if the user or active device does not
exist.

## Request bodies

| Request | Body |
| --- | --- |
| Login | `{"email":"...","password":"...","uid":"<device_id or empty>"}` |
| Enroll Device | `{"device_id":"...","public_key":"<base64>","device_name":"..."}` |
| Verify Device | `{"device_id":"...","timestamp":<unix>,"signature":"<base64>"}` |
| Create User | `{"name":"...","email":"...","password":"...","roles":["student"]}` |
| Update User | `{"name":"...","email":"...","roles":["teacher"]}` |
| Update Me | `{"name":"..."}` |
| Change Password | `{"current_password":"...","new_password":"..."}` |
| Create Role | `{"name":"...","description":"..."}` |
| Assign / Revoke Role | `{"user_id":<id>,"role":"..."}` |

`Assign Role` and `Revoke Role` are `DELETE` requests with a JSON body.
`DELETE /users/:id` takes no body.
