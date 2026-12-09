package dev.syncspace.sync;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import dev.syncspace.auth.Identity;
import dev.syncspace.web.ApiErrors.ApiException;
import dev.syncspace.workspace.WorkspaceService;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.nio.charset.StandardCharsets;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class SyncService {
    private static final int MAX_OPERATION_BYTES = 384 * 1024;
    private static final int MAX_PAYLOAD_BYTES = 96 * 1024;
    public enum Type { task, document }
    public record Operation(@NotNull UUID operationId, @NotNull Type entityType, @NotNull UUID entityId,
                            @NotNull @PositiveOrZero Long baseVersion, boolean deleted, JsonNode payload) {}
    public record Batch(@NotEmpty @Size(max=100) List<@NotNull @Valid Operation> operations) {}
    public record Change(long cursor, Type entityType, UUID entityId, long version, boolean deleted, JsonNode payload) {}
    public record Result(UUID operationId, String status, Change change) {}
    public record Push(List<Result> results) {}
    public record Pull(List<Change> changes, long nextCursor, boolean hasMore) {}
    public record EntityPage(List<Change> items, UUID nextCursor, boolean hasMore) {}
    public record Versions(List<Change> items, Long beforeVersion, boolean hasMore) {}
    private record Duplicate(JsonNode response) {}

    private final JdbcTemplate db;
    private final WorkspaceService access;
    private final ObjectMapper json;

    public SyncService(JdbcTemplate db, WorkspaceService access, ObjectMapper json) {
        this.db = db; this.access = access; this.json = json;
    }

    @Transactional
    public long latestCursor(Identity actor, UUID workspace) {
        access.access(actor,workspace,false);
        return db.queryForObject("SELECT cursor FROM workspaces WHERE id=?",Long.class,workspace);
    }

    @Transactional
    public Pull pull(Identity actor, UUID workspace, long cursor, int limit) {
        access.access(actor,workspace,false);
        if (cursor < 0 || limit < 1 || limit > 200) throw bad("Cursor or page size is outside the supported range.");
        if (cursor > db.queryForObject("SELECT cursor FROM workspaces WHERE id=?",Long.class,workspace))
            throw bad("Cursor is ahead of this workspace.");
        List<Change> rows = db.query("""
                SELECT cursor,entity_type,entity_id,version,deleted,payload
                FROM workspace_changes WHERE workspace_id=? AND cursor>? ORDER BY cursor LIMIT ?
                """,this::changeRow,workspace,cursor,limit+1);
        boolean more = rows.size() > limit;
        List<Change> changes = List.copyOf(rows.subList(0,Math.min(limit,rows.size())));
        return new Pull(changes,changes.isEmpty() ? cursor : changes.getLast().cursor,more);
    }

    @Transactional
    public Push push(Identity actor, UUID workspace, Batch batch) {
        if (bytes(encode(batch)) > MAX_OPERATION_BYTES) throw new ApiException(HttpStatus.PAYLOAD_TOO_LARGE,"Split this synchronization batch into smaller requests.");
        WorkspaceService.requireWriter(access.access(actor,workspace,true));
        List<Result> results = new ArrayList<>(batch.operations.size());
        for (Operation op : batch.operations) results.add(apply(actor,workspace,op));
        return new Push(List.copyOf(results));
    }

    @Transactional
    public EntityPage list(Identity actor, UUID workspace, Type type, UUID cursor, int limit) {
        access.access(actor,workspace,false);
        if (limit < 1 || limit > 100) throw bad("Page size is outside the supported range.");
        List<Change> rows = db.query("""
                SELECT c.cursor,c.entity_type,c.entity_id,c.version,c.deleted,c.payload FROM entities e
                JOIN workspace_changes c ON c.workspace_id=e.workspace_id AND c.entity_type=e.entity_type
                  AND c.entity_id=e.entity_id AND c.version=e.version
                WHERE e.workspace_id=? AND e.entity_type=? AND NOT e.deleted
                  AND (CAST(? AS uuid) IS NULL OR e.entity_id > CAST(? AS uuid))
                ORDER BY e.entity_id LIMIT ?
                """,this::changeRow,workspace,type.name(),cursor,cursor,limit+1);
        boolean more = rows.size() > limit;
        var page = List.copyOf(rows.subList(0,Math.min(rows.size(),limit)));
        return new EntityPage(page,more ? page.getLast().entityId : null,more);
    }

    @Transactional
    public Versions history(Identity actor, UUID workspace, Type type, UUID entity, Long beforeVersion, int limit) {
        access.access(actor,workspace,false);
        if (limit < 1 || limit > 100 || (beforeVersion != null && beforeVersion < 1)) throw bad("Version or page size is outside the supported range.");
        if (current(workspace,type,entity) == null) throw new ApiException(HttpStatus.NOT_FOUND,"Resource not found.");
        List<Change> rows = db.query("""
                SELECT cursor,entity_type,entity_id,version,deleted,payload FROM workspace_changes
                WHERE workspace_id=? AND entity_type=? AND entity_id=? AND version < ?
                ORDER BY version DESC LIMIT ?
                """,this::changeRow,workspace,type.name(),entity,beforeVersion == null ? Long.MAX_VALUE : beforeVersion,limit+1);
        boolean more = rows.size() > limit;
        var page = List.copyOf(rows.subList(0,Math.min(rows.size(),limit)));
        return new Versions(page,more ? page.getLast().version : null,more);
    }

    @Transactional
    public Change read(Identity actor, UUID workspace, Type type, UUID id) {
        access.access(actor,workspace,false);
        var found = current(workspace,type,id);
        if (found == null || found.deleted) throw new ApiException(HttpStatus.NOT_FOUND,"Resource not found.");
        return found;
    }

    @Transactional
    public Result edit(Identity actor, UUID workspace, Operation op) {
        if (bytes(encode(op)) > MAX_OPERATION_BYTES) throw new ApiException(HttpStatus.PAYLOAD_TOO_LARGE,"This operation exceeds the size limit.");
        WorkspaceService.requireWriter(access.access(actor,workspace,true));
        return apply(actor,workspace,op);
    }

    private Result apply(Identity actor, UUID workspace, Operation op) {
        var request = json.valueToTree(op);
        var existing = db.query("""
                SELECT response FROM sync_operations WHERE workspace_id=? AND actor=? AND operation_id=?
                """,(r,i) -> new Duplicate(decode(r.getString(1))),workspace,actor.id(),op.operationId)
                .stream().findFirst().orElse(null);
        if (existing != null) {
            // PostgreSQL jsonb normalizes numbers; compare its canonical form on replay.
            boolean same = Boolean.TRUE.equals(db.queryForObject("""
                    SELECT request=CAST(? AS jsonb) FROM sync_operations WHERE workspace_id=? AND actor=? AND operation_id=?
                    """, Boolean.class,encode(request),workspace,actor.id(),op.operationId));
            if (!same) throw new ApiException(HttpStatus.CONFLICT,"An operation ID cannot be reused for a different request.");
            try { return json.treeToValue(existing.response,Result.class); }
            catch (JsonProcessingException e) { throw new IllegalStateException("Stored sync result is invalid.",e); }
        }
        var payload = op.deleted ? json.createObjectNode() : op.payload;
        if (!op.deleted && (payload == null || !payload.isObject() || !payload.path("title").isTextual()
                || payload.path("title").asText().isBlank() || payload.path("title").asText().length() > 200))
            throw bad("Each live task or document needs a nonblank title of up to 200 characters.");
        String serialized = encode(payload);
        if (bytes(serialized) > MAX_PAYLOAD_BYTES) throw new ApiException(HttpStatus.PAYLOAD_TOO_LARGE,"This task or document exceeds the size limit.");
        var current = current(workspace,op.entityType,op.entityId);
        Result result;
        if (op.baseVersion != (current == null ? 0L : current.version) || (current == null && op.deleted)
                || (current != null && current.deleted)) {
            result = new Result(op.operationId,"conflict",current);
        } else {
            long version = op.baseVersion + 1;
            long cursor = db.queryForObject("UPDATE workspaces SET cursor=cursor+1 WHERE id=? RETURNING cursor",Long.class,workspace);
            db.update("""
                    INSERT INTO entities(workspace_id,entity_type,entity_id,version,deleted,payload)
                    VALUES (?,?,?,?,?,CAST(? AS jsonb))
                    ON CONFLICT (workspace_id,entity_type,entity_id) DO UPDATE
                       SET version=excluded.version, deleted=excluded.deleted, payload=excluded.payload, updated_at=now()
                    """,workspace,op.entityType.name(),op.entityId,version,op.deleted,serialized);
            db.update("""
                    INSERT INTO workspace_changes(workspace_id,cursor,entity_type,entity_id,version,deleted,payload,actor)
                    VALUES (?,?,?,?,?,?,CAST(? AS jsonb),?)
                    """,workspace,cursor,op.entityType.name(),op.entityId,version,op.deleted,serialized,actor.id());
            result = new Result(op.operationId,"applied",new Change(cursor,op.entityType,op.entityId,version,op.deleted,payload));
        }
        db.update("""
                INSERT INTO sync_operations(workspace_id,actor,operation_id,request,response)
                VALUES (?,?,?,CAST(? AS jsonb),CAST(? AS jsonb))
                """,workspace,actor.id(),op.operationId,encode(request),encode(result));
        return result;
    }

    private Change current(UUID workspace, Type type, UUID id) {
        return db.query("""
                SELECT cursor,entity_type,entity_id,version,deleted,payload
                FROM workspace_changes WHERE workspace_id=? AND entity_type=? AND entity_id=? ORDER BY version DESC LIMIT 1
                """,this::changeRow,workspace,type.name(),id).stream().findFirst().orElse(null);
    }

    private Change changeRow(ResultSet r,int row) throws SQLException {
        return new Change(r.getLong(1), Type.valueOf(r.getString(2)), r.getObject(3,UUID.class), r.getLong(4), r.getBoolean(5),decode(r.getString(6)));
    }

    private JsonNode decode(String value) {
        try { return json.readTree(value); } catch (JsonProcessingException e) { throw new IllegalStateException("Invalid stored JSON.",e); }
    }

    private String encode(Object value) {
        try { return json.writeValueAsString(value); } catch (JsonProcessingException e) { throw new IllegalStateException("Could not serialize value.",e); }
    }

    private static int bytes(String value) { return value.getBytes(StandardCharsets.UTF_8).length; }
    private static ApiException bad(String message) { return new ApiException(HttpStatus.BAD_REQUEST,message); }
}
