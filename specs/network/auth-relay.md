# Auth Relay Network
WHAT: FastAPI server + Godot network manager for register/login, session listing, WebSocket relay. Code present for endpoints/hashing/JWT issuance/relay forwarding; end-to-end flows broken/unverified, no runtime claim.
HOW: `relay_server.py` routes + WS relay over SQLite users; `network_manager.gd` HTTP login/register + WS relay client. Typed shared protocol/config unused.

## Scope

Responsibility: server endpoints coded, DB field, JWT issuance, WS relay forwarding, client network boundary, security facts. Exclusions: login/register UI presentation (ui spec), multiplayer gameplay/session match logic (absent, see planned requirements), deployment hardening decisions.

## Requirements

### [X] Server endpoints coded (standalone code fact, runtime unverified)

Coded routes only: `POST /register` (`register`), `POST /login` (`login`), `GET /sessions` (`list_sessions`), WS `/ws/relay/{username}` (`relay_endpoint`). No session create/join/leave, no `/me`, no auth dependency/protected route. Server binds `0.0.0.0:8000` in `__main__`; `init_db()` at import.
Sources: `server/relay_server.py` (`register`, `login`, `list_sessions`, `relay_endpoint`)

### [X] Password hashing and JWT issuance coded (standalone code fact)

Bcrypt `CryptContext(schemes=["bcrypt"])`: `verify_password`/`get_password_hash` in `auth.py`. `create_access_token`: HS256, subject + expiry 7 days (`ACCESS_TOKEN_EXPIRE_MINUTES=60*24*7`), returned as `access_token` on login. Issuance only; verification/transport covered in partial requirement.
Sources: `server/auth.py` (`verify_password`, `get_password_hash`, `create_access_token`, `SECRET_KEY`), `server/database.py` (`User`)

### [X] WS relay forwarding logic coded (standalone code fact)

Server: `connected_users[username]=websocket` (overwrite, no auth); inbound JSON `{target,payload}` forwarded to online target as `{"from":username,"payload":payload}`; `target=="all_in_session"` is `pass` no-op; unknown/missing target silently dropped; cleanup only on disconnect. Client `send_relay_packet` wraps matching `{target,payload}` envelope (no callers, see partial requirement).
Sources: `server/relay_server.py` (`relay_endpoint`, `connected_users`), `scripts/autoload/network_manager.gd` (`send_relay_packet`)

### [~] Register/login end-to-end flow

Delivered: client `login_user`/`register_user` POST JSON `{username,password}`; server `register`/`login` read same keys via `user_data.get(...)`; login returns access token + username keys client expects. Remaining planned: define 5 undefined client constants (`MASTER_SERVER_URL`, `MASTER_WS_URL`, `ENDPOINT_REGISTER`, `ENDPOINT_LOGIN`, `ENDPOINT_LOBBY` — none defined in `constants.gd`, URL construction fails before HTTP/WS); fix DB field mismatch (model column `hashed_password` in `database.py:User.hashed_password` vs `password_hash=` write/read in relay register/login); add presence/type validation so missing password cannot reach hash/verify with None. Runtime end-to-end unverified and currently blocked by above.

### [~] JWT lifecycle: issued, never verified or presented

Delivered: token issued on login (see hashing/issuance requirement). Remaining planned: server verification — no `jwt.decode` anywhere in `server/`, `JWTError` imported unused, no Authorization/Bearer check on any route; client presentation — login UI discards token, relay connect takes username only, no Authorization header/token sent. WS accepts any `{username}` path without token (impersonation by username, duplicate login overwrites mapping).

### [~] WS relay end-to-end and client inbound routing

Delivered: server 1:1 forwarding logic + client envelope/send function + `connect_to_relay(username)` construction (blocked by undefined WS constants). Remaining planned: client inbound handling — `_handle_message` parses JSON then discards payload (placeholder comment, data unused), so server-forwarded payloads never reach game; callers — `send_relay_packet` has no callers in game/UI scripts; lifecycle — no relay message/open/close/error signals, no reconnect/heartbeat/disconnect handling, single reused HTTPRequest with post-request meta race, result/parse errors ignored, no timeout/TLS config.

### [ ] Session management and listing populated

Description: `active_sessions` initialised `{}` and read by `list_sessions`, never populated anywhere (no writes) -> `GET /sessions` always `[]` by code path. No session create/join/leave endpoints, no lobby/session browser UI, no client callers of `/sessions`. Shape conflict if populated per comment: reader expects saved `{id,name,host}` from `v["host_name"]` vs comment structure `{host:websocket,clients,name}`.
Acceptance: Session create/join/leave coded server-side with authenticated host identity; populated sessions appear in `GET /sessions` response shape; client can list/join via coded UI flow; empty/offline cases defined. Runtime verification required before marking delivered.

### [ ] Typed protocol adoption

Description: `server/shared/protocol.py` (18 `MSG_*` constants, `encode_message`/`decode_message`), `server/shared/constants.py`, `server/game_config.py` (`GAME_CONFIG`) have zero imports from relay/auth/database (only intra-file references). Relay uses ad-hoc `{target,payload}` envelope instead. `Match` model + user stats fields have zero writers/readers.
Acceptance: Decision recorded — adopt typed protocol/constants as single source wired into relay+client, or remove dead shared config/protocol; no unused drifted copy remains authoritative. Drift examples to resolve: port 8889 vs actual 8000, grid 264x256 vs client 320x180, Python session stages 6/29 waves vs Godot 4/18.

### [P] Production security hardening and dependency manifest

Postponed: pending endpoint-constant, password-field, WS-auth and shared-config decisions above; current coded facts retained under Constraints until hardening implemented.

## Constraints

- Security facts (code): default JWT secret fallback `os.environ.get("TD_SECRET_KEY","your-secret-key-change-this-in-production")` (`auth.py:SECRET_KEY`); CORS `allow_origins=["*"], allow_methods=["*"], allow_headers=["*"]`; no input schema/length/presence validation (`register/login(user_data: dict)` raw `.get`), no password policy, no rate limiting; unauthenticated WS impersonation by path username; no logout/refresh/reset/`/me`; offline-target packets silently dropped, no error reply.
- Dependencies undeclared: no requirements/pyproject/Pipfile/lockfile in repo; inferred imports only — fastapi, uvicorn, sqlalchemy, passlib, python-jose (`jose`).
- Password field mismatch is fatal server-side: model `hashed_password` vs endpoint `password_hash` (register raises, login verify broken) even if client constants fixed.
- Relay docstring lobby/host routing claim vs reality: lobby/hosting/session management absent (see planned session requirement).
