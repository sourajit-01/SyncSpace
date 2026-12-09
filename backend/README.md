# SyncSpace API

Java 21 / Maven / PostgreSQL 16+. Run with `mvn spring-boot:run` after setting these environment variables:

- `FIREBASE_PROJECT_ID`: required; must match the Firebase application issuing signed ID tokens.
- `DATABASE_URL`: JDBC URL, such as `jdbc:postgresql://127.0.0.1:5432/syncspace`; also configure `DATABASE_USER` and `DATABASE_PASSWORD`.
- `OPENAPI_ENABLED=true`: exposes `/swagger-ui/index.html` and `/v3/api-docs` for development; off by default.
- `CORS_ORIGINS`: optional comma-separated exact origins for Flutter Web. Native clients do not require CORS.
- `PORT`: optional; defaults to `8080`.

Flyway applies `src/main/resources/db/migration` at startup. For managed PostgreSQL, enforce TLS in the JDBC URL and deploy API HTTPS behind an ingress. The ingress should cap incoming bodies and apply per-client rate limits. Do not use public Swagger UI on a live production service without restricting access.

| Method | Path | Notes |
| --- | --- | --- |
| GET | /actuator/health | Public status without details |
| GET, POST | /api/v1/workspaces | List memberships or create with optional client UUID |
| GET, PATCH | /api/v1/workspaces/{workspace} | Owner/admin can edit; only owner can archive |
| GET | /api/v1/workspaces/{workspace}/members | Workspace members only; other members' emails are visible only to admins/owner |
| PATCH, DELETE | /api/v1/workspaces/{workspace}/members/{userId} | Owner/admin controls, with roles protected |
| POST | /api/v1/workspaces/{workspace}/invitations | Issue single-use token bound to a verified recipient email |
| POST | /api/v1/invitations/accept | Body: `{"token":"..."}`; no email is sent by the API |
| GET, POST | /api/v1/workspaces/{workspace}/sync | Pull cursor pages / push ordered, versioned operations |
| GET | /api/v1/workspaces/{workspace}/tasks or /documents | Current active records, paginated by ID |
| GET | /api/v1/workspaces/{workspace}/documents/{id}/versions | Version history including tombstones |
| GET, PUT, DELETE | /api/v1/workspaces/{workspace}/tasks/{id} and /documents/{id} | Direct read/mutation with the same versions as sync |
| GET | /api/v1/workspaces/{workspace}/events?cursor=0 | Optional authenticated SSE cursor hints; reconnect from the last persisted REST cursor |

All versioned endpoints require `Authorization: Bearer <Firebase ID token>`. Firebase owns password storage, token refresh and account management. This backend uses Google's rotating RS256 JWKs and validates issuer, audience, subject, issue time, authentication time and expiry. Instant Firebase session revocation checks are not implemented: tokens already issued can remain usable until expiry, while workspace membership revocations take effect immediately. PostgreSQL remains the source of record.

Start sync from cursor zero. `GET .../sync?cursor=0&limit=100` returns `{changes,nextCursor,hasMore}`. Persist the cursor **after** applying all returned changes locally. `POST .../sync` accepts `{operations:[{operationId,entityType,entityId,baseVersion,deleted,payload}]}`, returning `{results:[{operationId,status,change}]}`. Use client UUIDs and keep the original operation ID on a retry. A different payload under the same operation ID returns 409. Reconcile conflict responses explicitly with the latest entity and a new operation ID; do not treat them as success. `baseVersion=0` creates an entity; deleted entities have tombstones and are not resurrected under the old ID. Direct PUT/DELETE bodies use `{operationId,baseVersion,payload}` (payload optional for DELETE). The append-only changes table enables ordered incremental reads. Serialize writers per workspace with a row lock so committed version and cursor order remain consistent across instances.

Tasks and documents carry bounded JSON records with a required title; documents use whole-record optimistic concurrency, not CRDT or simultaneous text merging. SSE is capped per instance and delivers only hints after a fresh membership check, not WebSocket presence or typing. No Redis, Gemini, pgvector, direct messaging, push notifications, or attachment production flow is provisioned. Test these before extending the contract.

`mvn test` runs JWT claim tests. To enable PostgreSQL HTTP integration tests, also set `TEST_DATABASE_URL` to an empty disposable database plus optional `TEST_DATABASE_USER` and `TEST_DATABASE_PASSWORD`. Integration tests insert data and exercise access isolation, invitations, cursor paging, retries, concurrent conflicts, and tombstones. No production Firebase keys or signatures are used in tests.
