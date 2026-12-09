package dev.syncspace.sync;

import com.fasterxml.jackson.databind.JsonNode;
import dev.syncspace.auth.Identity;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.PositiveOrZero;
import java.util.UUID;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1/workspaces/{workspace}")
public class SyncController {
    public record Edit(@NotNull UUID operationId, @NotNull @PositiveOrZero Long baseVersion, JsonNode payload) {}
    private final SyncService sync;
    public SyncController(SyncService sync) { this.sync = sync; }

    @GetMapping("/sync")
    SyncService.Pull pull(@AuthenticationPrincipal Jwt jwt,@PathVariable UUID workspace,
                          @RequestParam(defaultValue="0") long cursor,@RequestParam(defaultValue="100") int limit) {
        return sync.pull(Identity.from(jwt),workspace,cursor,limit);
    }
    @PostMapping("/sync")
    SyncService.Push push(@AuthenticationPrincipal Jwt jwt,@PathVariable UUID workspace,@Valid @RequestBody SyncService.Batch batch) {
        return sync.push(Identity.from(jwt),workspace,batch);
    }
    @GetMapping("/{kind:tasks|documents}")
    SyncService.EntityPage list(@AuthenticationPrincipal Jwt jwt,@PathVariable UUID workspace,@PathVariable String kind,
                                @RequestParam(required=false) UUID cursor,@RequestParam(defaultValue="50") int limit) {
        return sync.list(Identity.from(jwt),workspace,type(kind),cursor,limit);
    }

    @GetMapping("/documents/{id}/versions")
    SyncService.Versions history(@AuthenticationPrincipal Jwt jwt,@PathVariable UUID workspace,@PathVariable UUID id,
                                 @RequestParam(required=false) Long beforeVersion,@RequestParam(defaultValue="30") int limit) {
        return sync.history(Identity.from(jwt),workspace,SyncService.Type.document,id,beforeVersion,limit);
    }

    @GetMapping("/{kind:tasks|documents}/{id}")
    SyncService.Change read(@AuthenticationPrincipal Jwt jwt,@PathVariable UUID workspace,@PathVariable String kind,@PathVariable UUID id) {
        return sync.read(Identity.from(jwt),workspace,type(kind),id);
    }
    @PutMapping("/{kind:tasks|documents}/{id}")
    SyncService.Result put(@AuthenticationPrincipal Jwt jwt,@PathVariable UUID workspace,@PathVariable String kind,@PathVariable UUID id,
                           @Valid @RequestBody Edit edit) {
        return sync.edit(Identity.from(jwt),workspace,new SyncService.Operation(edit.operationId,type(kind),id,edit.baseVersion,false,edit.payload));
    }
    @DeleteMapping("/{kind:tasks|documents}/{id}")
    SyncService.Result delete(@AuthenticationPrincipal Jwt jwt,@PathVariable UUID workspace,@PathVariable String kind,@PathVariable UUID id,
                              @Valid @RequestBody Edit edit) {
        return sync.edit(Identity.from(jwt),workspace,new SyncService.Operation(edit.operationId,type(kind),id,edit.baseVersion,true,null));
    }
    private static SyncService.Type type(String kind) { return kind.equals("tasks") ? SyncService.Type.task : SyncService.Type.document; }
}
