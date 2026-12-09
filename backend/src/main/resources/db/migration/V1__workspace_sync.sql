CREATE TABLE users (
  uid text PRIMARY KEY,
  email text,
  display_name text,
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE workspaces (
  id uuid PRIMARY KEY,
  name text NOT NULL CHECK (length(name) BETWEEN 1 AND 100),
  description text NOT NULL DEFAULT '',
  archived boolean NOT NULL DEFAULT false,
  cursor bigint NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE workspace_members (
  workspace_id uuid NOT NULL REFERENCES workspaces(id),
  user_id text NOT NULL REFERENCES users(uid),
  role text NOT NULL CHECK (role IN ('owner','admin','member','viewer')),
  joined_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (workspace_id,user_id)
);
CREATE INDEX workspace_members_user_idx ON workspace_members(user_id);
CREATE UNIQUE INDEX workspace_members_owner_unique ON workspace_members(workspace_id) WHERE role = 'owner';
CREATE TABLE workspace_invitations (
  token_hash text PRIMARY KEY,
  workspace_id uuid NOT NULL REFERENCES workspaces(id),
  issuer text NOT NULL REFERENCES users(uid),
  recipient_email text NOT NULL,
  role text NOT NULL CHECK (role IN ('admin','member','viewer')),
  expires_at timestamptz NOT NULL,
  accepted_at timestamptz,
  accepted_by text REFERENCES users(uid)
);
CREATE INDEX invitations_workspace_idx ON workspace_invitations(workspace_id);
CREATE TABLE entities (
  workspace_id uuid NOT NULL REFERENCES workspaces(id),
  entity_type text NOT NULL CHECK (entity_type IN ('task','document')),
  entity_id uuid NOT NULL,
  version bigint NOT NULL CHECK (version > 0),
  deleted boolean NOT NULL,
  payload jsonb NOT NULL CHECK (jsonb_typeof(payload) = 'object'),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (workspace_id,entity_type,entity_id)
);
CREATE TABLE workspace_changes (
  workspace_id uuid NOT NULL REFERENCES workspaces(id),
  cursor bigint NOT NULL CHECK (cursor > 0),
  entity_type text NOT NULL,
  entity_id uuid NOT NULL,
  version bigint NOT NULL,
  deleted boolean NOT NULL,
  payload jsonb NOT NULL,
  actor text NOT NULL REFERENCES users(uid),
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (workspace_id,cursor),
  FOREIGN KEY (workspace_id,entity_type,entity_id) REFERENCES entities(workspace_id,entity_type,entity_id),
  UNIQUE (workspace_id,entity_type,entity_id,version)
);
CREATE TABLE sync_operations (
  workspace_id uuid NOT NULL REFERENCES workspaces(id),
  actor text NOT NULL REFERENCES users(uid),
  operation_id uuid NOT NULL,
  request jsonb NOT NULL,
  response jsonb NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (workspace_id,actor,operation_id)
);
