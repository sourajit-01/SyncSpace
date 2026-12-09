package dev.syncspace.workspace;

import dev.syncspace.auth.Identity;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.util.List;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1")
public class WorkspaceController {
    public record Create(UUID id, @NotBlank @Size(max=100) String name, @Size(max=2000) String description) {}
    public record Update(@Size(max=100) @Pattern(regexp="(?s).*\\S.*") String name, @Size(max=2000) String description, Boolean archived) {}
    public record Invitation(@NotBlank @Email @Size(max=254) String email, @NotNull @Pattern(regexp="admin|member|viewer") String role) {}
    public record Accept(@NotNull @Pattern(regexp="[A-Za-z0-9_-]{43}") String token) {}
    public record ChangeRole(@NotNull @Pattern(regexp="admin|member|viewer") String role) {}
    private final WorkspaceService service;
    public WorkspaceController(WorkspaceService service) { this.service = service; }

    @GetMapping("/workspaces")
    List<WorkspaceService.Workspace> list(@AuthenticationPrincipal Jwt principal) { return service.list(Identity.from(principal)); }
    @PostMapping("/workspaces") @ResponseStatus(HttpStatus.CREATED)
    WorkspaceService.Workspace create(@AuthenticationPrincipal Jwt principal, @Valid @RequestBody Create body) {
        return service.create(Identity.from(principal),body.id,body.name,body.description);
    }
    @GetMapping("/workspaces/{workspace}")
    WorkspaceService.Workspace get(@AuthenticationPrincipal Jwt principal,@PathVariable UUID workspace) {
        return service.get(Identity.from(principal),workspace);
    }
    @PatchMapping("/workspaces/{workspace}")
    WorkspaceService.Workspace patch(@AuthenticationPrincipal Jwt principal,@PathVariable UUID workspace,@Valid @RequestBody Update body) {
        return service.update(Identity.from(principal),workspace,body.name,body.description,body.archived);
    }
    @GetMapping("/workspaces/{workspace}/members")
    List<WorkspaceService.Member> members(@AuthenticationPrincipal Jwt principal,@PathVariable UUID workspace) {
        return service.members(Identity.from(principal),workspace);
    }
    @PatchMapping("/workspaces/{workspace}/members/{member}") @ResponseStatus(HttpStatus.NO_CONTENT)
    void role(@AuthenticationPrincipal Jwt principal,@PathVariable UUID workspace,@PathVariable String member,@Valid @RequestBody ChangeRole body) {
        service.changeRole(Identity.from(principal),workspace,member,body.role);
    }
    @DeleteMapping("/workspaces/{workspace}/members/{member}") @ResponseStatus(HttpStatus.NO_CONTENT)
    void remove(@AuthenticationPrincipal Jwt principal,@PathVariable UUID workspace,@PathVariable String member) {
        service.removeMember(Identity.from(principal),workspace,member);
    }
    @PostMapping("/workspaces/{workspace}/invitations") @ResponseStatus(HttpStatus.CREATED)
    WorkspaceService.Invite invite(@AuthenticationPrincipal Jwt principal,@PathVariable UUID workspace,@Valid @RequestBody Invitation body) {
        return service.invite(Identity.from(principal),workspace,body.email,body.role);
    }
    @PostMapping("/invitations/accept")
    WorkspaceService.Workspace accept(@AuthenticationPrincipal Jwt principal,@Valid @RequestBody Accept body) {
        return service.accept(Identity.from(principal),body.token);
    }
}
