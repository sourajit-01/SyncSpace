package dev.syncspace.sync;

import dev.syncspace.auth.Identity;
import dev.syncspace.web.ApiErrors.ApiException;
import jakarta.annotation.PreDestroy;
import java.io.IOException;
import java.time.Instant;
import java.util.UUID;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Semaphore;
import java.util.concurrent.atomic.AtomicBoolean;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.method.annotation.SseEmitter;

@RestController
@RequestMapping("/api/v1/workspaces/{workspace}")
public class WorkspaceEventsController {
    private final ExecutorService executor = Executors.newVirtualThreadPerTaskExecutor();
    private final Semaphore slots = new Semaphore(48);
    private final SyncService sync;

    public WorkspaceEventsController(SyncService sync) { this.sync = sync; }

    @GetMapping(path="/events", produces=MediaType.TEXT_EVENT_STREAM_VALUE)
    public ResponseEntity<SseEmitter> events(@AuthenticationPrincipal Jwt token, @PathVariable UUID workspace,
                                            @RequestParam(defaultValue="0") long cursor) {
        Identity actor = Identity.from(token);
        long latest = sync.latestCursor(actor,workspace); // Authorize before opening a stream.
        if (cursor < 0 || cursor > latest) throw new ApiException(HttpStatus.BAD_REQUEST,"Invalid workspace cursor.");
        if (!slots.tryAcquire()) throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE,"Too many event streams. Use incremental sync and retry.");
        SseEmitter emitter = new SseEmitter(45_000L);
        var cancelled = new AtomicBoolean();
        emitter.onCompletion(() -> cancelled.set(true));
        emitter.onTimeout(() -> { cancelled.set(true); emitter.complete(); });
        emitter.onError(error -> cancelled.set(true));
        executor.execute(() -> {
            long delivered = cursor;
            int idle = 0;
            try {
                while (!cancelled.get() && !Thread.currentThread().isInterrupted() && Instant.now().isBefore(token.getExpiresAt())) {
                    long maximum = sync.latestCursor(actor,workspace);
                    if (maximum > delivered) {
                        delivered = maximum;
                        // A hint only: REST pulls carry authoritative data.
                        emitter.send(SseEmitter.event().name("sync").id(Long.toString(delivered)).data(Long.toString(delivered)));
                        idle = 0;
                    }
                    if (++idle % 10 == 0) emitter.send(SseEmitter.event().comment("heartbeat"));
                    Thread.sleep(1200L);
                }
                emitter.complete();
            } catch (ApiException | IOException ignored) {
                emitter.complete();
            } catch (InterruptedException ignored) {
                Thread.currentThread().interrupt();
                emitter.complete();
            } catch (RuntimeException e) {
                emitter.completeWithError(e);
            } finally { slots.release(); }
        });
        return ResponseEntity.ok().header("Cache-Control","no-store").header("X-Accel-Buffering","no").body(emitter);
    }

    @PreDestroy
    void shutdown() { executor.shutdownNow(); }
}
