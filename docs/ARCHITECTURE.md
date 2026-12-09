# SyncSpace architecture

## Data flow

1. Screens call the mobile local repository. Drift/SQLite stores workspace, task and Markdown note records. UI streams read from local storage, not from the network.
2. A local write atomically creates or updates the record and stores a pending operation with a UUID and base version.
3. When signed in and configured, the foreground coordinator attaches a Firebase ID token to Spring requests. An operation is retried when reachable.
4. Spring validates Firebase signature, issuer and audience, derives the actor from the token and checks workspace membership. Database transactions apply idempotent operations and advance change cursors.
5. Mobile pulls subsequent revisions using its cursor. Diverged versions surface a conflict instead of using last-write-wins. Notes use whole-record version checks, not concurrent CRDT merging.

## Identity and privacy

Device mode and signed-in accounts use separate local SQLite files. The Firebase provider handles credentials and token refresh; the backend never accepts a user ID supplied by a client in place of the verified identity. The repo contains no Firebase service account, billing keys or API secrets. A production release still needs environment-specific deployment, signing, security review, backup and live multi-device checks.
