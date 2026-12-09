package dev.syncspace.workspace;

import dev.syncspace.auth.Identity;
import dev.syncspace.web.ApiErrors.ApiException;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.sql.Timestamp;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.Base64;
import java.util.HexFormat;
import java.util.List;
import java.util.Locale;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class WorkspaceService {
    public record Workspace(UUID id, String name, String description, String role, boolean archived) {}
    public record Member(String id, String name, String email, String role) {}
    public record Invite(String token, Instant expiresAt) {}
    public record Access(String role, boolean archived) {}
    private record StoredInvite(UUID workspaceId, String email, String role, Instant expires, String acceptedBy) {}
    private final JdbcTemplate jdbc;
    private final SecureRandom random = new SecureRandom();

    public WorkspaceService(JdbcTemplate jdbc) { this.jdbc = jdbc; }

    @Transactional
    public Workspace create(Identity actor, UUID requestedId, String name, String description) {
        ensureUser(actor);
        UUID id = requestedId == null ? UUID.randomUUID() : requestedId;
        int created = jdbc.update("INSERT INTO workspaces(id,name,description) VALUES (?,?,?) ON CONFLICT DO NOTHING",
                id, name.trim(), description == null ? "" : description.trim());
        if (created == 1) jdbc.update("INSERT INTO workspace_members(workspace_id,user_id,role) VALUES (?,?,'owner')",id,actor.id());
        return get(actor,id);
    }

    public List<Workspace> list(Identity actor) {
        return jdbc.query("""
                SELECT w.id,w.name,w.description,m.role,w.archived
                  FROM workspaces w JOIN workspace_members m ON w.id=m.workspace_id
                 WHERE m.user_id=? ORDER BY w.created_at DESC,w.id
                """, (r,i) -> new Workspace(r.getObject(1,UUID.class),r.getString(2),r.getString(3),r.getString(4),r.getBoolean(5)),actor.id());
    }

    public Workspace get(Identity actor, UUID workspace) {
        return jdbc.query("""
                SELECT w.id,w.name,w.description,m.role,w.archived
                  FROM workspaces w JOIN workspace_members m ON w.id=m.workspace_id
                 WHERE w.id=? AND m.user_id=?
                """,(r,i) -> new Workspace(r.getObject(1,UUID.class),r.getString(2),r.getString(3),r.getString(4),r.getBoolean(5)),workspace,actor.id())
                .stream().findFirst().orElseThrow(WorkspaceService::notFound);
    }

    @Transactional
    public Workspace update(Identity actor, UUID workspace, String name, String description, Boolean archived) {
        Access access = access(actor,workspace,true);
        requireManager(access);
        if (archived != null && !access.role.equals("owner")) throw forbidden();
        jdbc.update("""
                UPDATE workspaces SET name=COALESCE(?,name),description=COALESCE(?,description),archived=COALESCE(?,archived)
                WHERE id=?
                """, name == null ? null : name.trim(), description == null ? null : description.trim(), archived, workspace);
        return get(actor,workspace);
    }

    @Transactional
    public List<Member> members(Identity actor, UUID workspace) {
        Access access = access(actor,workspace,false);
        boolean manager = access.role.equals("owner") || access.role.equals("admin");
        return jdbc.query("""
                SELECT u.uid,u.display_name,CASE WHEN ? OR u.uid=? THEN u.email END,m.role
                  FROM workspace_members m JOIN users u ON u.uid=m.user_id
                 WHERE m.workspace_id=? ORDER BY m.joined_at,u.uid
                """,(r,i) -> new Member(r.getString(1),r.getString(2),r.getString(3),r.getString(4)),manager,actor.id(),workspace);
    }

    @Transactional
    public void changeRole(Identity actor, UUID workspace, String member, String role) {
        requireMembershipAdmin(actor,workspace,member,role);
        jdbc.update("UPDATE workspace_members SET role=? WHERE workspace_id=? AND user_id=?",role,workspace,member);
    }

    @Transactional
    public void removeMember(Identity actor, UUID workspace, String member) {
        requireMembershipAdmin(actor,workspace,member,"viewer");
        jdbc.update("DELETE FROM workspace_members WHERE workspace_id=? AND user_id=?",workspace,member);
    }

    private void requireMembershipAdmin(Identity actor, UUID workspace, String member, String role) {
        Access access = access(actor,workspace,true);
        requireManager(access);
        if (access.archived) throw new ApiException(HttpStatus.CONFLICT,"Workspace is archived.");
        String old = jdbc.queryForList("SELECT role FROM workspace_members WHERE workspace_id=? AND user_id=?",String.class,workspace,member)
                .stream().findFirst().orElseThrow(WorkspaceService::notFound);
        if (old.equals("owner") || (!access.role.equals("owner") && (old.equals("admin") || role.equals("admin")))) throw forbidden();
    }

    @Transactional
    public Invite invite(Identity actor, UUID workspace, String email, String role) {
        Access access = access(actor,workspace,true);
        requireManager(access);
        if (access.archived) throw new ApiException(HttpStatus.CONFLICT,"Workspace is archived.");
        if ("admin".equals(role) && !"owner".equals(access.role)) throw forbidden();
        byte[] bytes = new byte[32];
        random.nextBytes(bytes);
        String token = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
        Instant expires = Instant.now().plus(7, ChronoUnit.DAYS);
        jdbc.update("""
                INSERT INTO workspace_invitations(token_hash,workspace_id,issuer,recipient_email,role,expires_at)
                VALUES (?,?,?,?,?,?)
                """,digest(token),workspace,actor.id(),email.toLowerCase(Locale.ROOT).trim(),role,Timestamp.from(expires));
        return new Invite(token,expires);
    }

    @Transactional
    public Workspace accept(Identity actor, String token) {
        if (actor.email() == null) throw new ApiException(HttpStatus.FORBIDDEN,"Verify your email to use an invitation.");
        String hash = digest(token);
        UUID workspace = jdbc.queryForList("SELECT workspace_id FROM workspace_invitations WHERE token_hash=?",UUID.class,hash)
                .stream().findFirst().orElseThrow(WorkspaceService::notFound);
        boolean archived = jdbc.queryForObject("SELECT archived FROM workspaces WHERE id=? FOR UPDATE",Boolean.class,workspace);
        StoredInvite invite = jdbc.query("""
                SELECT workspace_id,recipient_email,role,expires_at,accepted_by
                FROM workspace_invitations WHERE token_hash=? FOR UPDATE
                """,(r,i) -> new StoredInvite(r.getObject(1,UUID.class),r.getString(2),r.getString(3),r.getTimestamp(4).toInstant(),r.getString(5)),hash)
                .stream().findFirst().orElseThrow(WorkspaceService::notFound);
        if (!actor.email().equalsIgnoreCase(invite.email)) throw notFound();
        if (actor.id().equals(invite.acceptedBy)) return get(actor,workspace);
        if (invite.acceptedBy != null || !Instant.now().isBefore(invite.expires) || archived) throw notFound();
        ensureUser(actor);
        jdbc.update("INSERT INTO workspace_members(workspace_id,user_id,role) VALUES (?,?,?) ON CONFLICT DO NOTHING",workspace,actor.id(),invite.role);
        jdbc.update("UPDATE workspace_invitations SET accepted_at=NOW(),accepted_by=? WHERE token_hash=?",actor.id(),hash);
        return get(actor,workspace);
    }

    public Access access(Identity actor, UUID workspace, boolean write) {
        jdbc.queryForList("SELECT id FROM workspaces WHERE id=? " + (write ? "FOR UPDATE" : "FOR SHARE"),UUID.class,workspace)
                .stream().findFirst().orElseThrow(WorkspaceService::notFound);
        return jdbc.query("""
                SELECT m.role,w.archived FROM workspaces w JOIN workspace_members m ON w.id=m.workspace_id
                WHERE w.id=? AND m.user_id=?
                """,(r,i) -> new Access(r.getString(1),r.getBoolean(2)),workspace,actor.id()).stream().findFirst().orElseThrow(WorkspaceService::notFound);
    }

    public static void requireWriter(Access access) {
        if (access.role.equals("viewer")) throw forbidden();
        if (access.archived) throw new ApiException(HttpStatus.CONFLICT,"Workspace is archived.");
    }

    private static void requireManager(Access access) {
        if (!access.role.equals("owner") && !access.role.equals("admin")) throw forbidden();
    }

    private void ensureUser(Identity actor) {
        jdbc.update("""
                INSERT INTO users(uid,email,display_name) VALUES (?,?,?) ON CONFLICT (uid) DO UPDATE
                SET email=excluded.email,display_name=excluded.display_name,updated_at=NOW()
                """,actor.id(),actor.email(),actor.name());
    }

    private static ApiException forbidden() { return new ApiException(HttpStatus.FORBIDDEN,"Your workspace role does not allow that action."); }
    private static ApiException notFound() { return new ApiException(HttpStatus.NOT_FOUND,"Resource not found."); }
    private static String digest(String text) {
        try { return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(text.getBytes(StandardCharsets.UTF_8))); }
        catch (NoSuchAlgorithmException e) { throw new IllegalStateException(e); }
    }
}
