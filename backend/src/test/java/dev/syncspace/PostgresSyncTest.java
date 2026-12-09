package dev.syncspace;

import com.fasterxml.jackson.databind.ObjectMapper;
import java.util.UUID;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.request.RequestPostProcessor;
import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.jwt;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest(properties="syncspace.firebase-project-id=syncspace-test")
@AutoConfigureMockMvc
@EnabledIfEnvironmentVariable(named="TEST_DATABASE_URL",matches="jdbc:postgresql:.*")
class PostgresSyncTest {
    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @DynamicPropertySource static void postgres(DynamicPropertyRegistry environment) {
        environment.add("spring.datasource.url",()->System.getenv("TEST_DATABASE_URL"));
        environment.add("spring.datasource.username",()->System.getenv().getOrDefault("TEST_DATABASE_USER","postgres"));
        environment.add("spring.datasource.password",()->System.getenv().getOrDefault("TEST_DATABASE_PASSWORD",""));
    }
    private String root = "/api/v1/workspaces";
    private UUID workspace = UUID.randomUUID();
    private String scope = root + "/" + workspace;
    private static RequestPostProcessor user(String id, boolean verified) {
        return jwt().jwt(j->j.subject(id).expiresAt(java.time.Instant.now().plusSeconds(30)).claim("email",id+"@example.test").claim("email_verified",verified));
    }
    private void create() throws Exception {
        String body = """
                {"id":"%s","name":"Test workspace","description":"Integration credentials are not production credentials."}
                """.formatted(workspace);
        mvc.perform(post(root).with(user("owner",true)).contentType("application/json").content(body))
                .andExpect(status().isCreated()).andExpect(jsonPath("$.role").value("owner"));
        mvc.perform(post(root).with(user("owner",true)).contentType("application/json").content(body))
                .andExpect(status().isCreated()).andExpect(jsonPath("$.id").value(workspace.toString()));
        mvc.perform(post(root).with(user("stranger",true)).contentType("application/json").content(body))
                .andExpect(status().isNotFound());
    }
    private String operation(UUID op, UUID entity, long version, boolean deleted, String title) {
        return """
                {"operations":[{"operationId":"%s","entityType":"task","entityId":"%s","baseVersion":%s,"deleted":%s,"payload":{"title":"%s","status":"todo"}}]}
                """.formatted(op,entity,version,deleted,title);
    }
    private String push(String op, String id) throws Exception {
        return mvc.perform(post(scope+"/sync").with(user(id,true)).contentType("application/json").content(op))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
    }

    @Test void blocksUnauthenticatedAndEnforcesTenantAndInviteRoles() throws Exception {
        mvc.perform(get(root)).andExpect(status().isUnauthorized());
        create();
        mvc.perform(get(scope+"/sync").with(user("stranger",true))).andExpect(status().isNotFound());
        String details = mvc.perform(post(scope+"/invitations").with(user("owner",true)).contentType("application/json")
                .content("{\"email\":\"viewer@example.test\",\"role\":\"viewer\"}"))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        String body = "{\"token\":\"" + json.readTree(details).path("token").asText() + "\"}";
        mvc.perform(post("/api/v1/invitations/accept").with(user("viewer",false)).contentType("application/json").content(body)).andExpect(status().isForbidden());
        mvc.perform(post("/api/v1/invitations/accept").with(user("stranger",true)).contentType("application/json").content(body)).andExpect(status().isNotFound());
        mvc.perform(post("/api/v1/invitations/accept").with(user("viewer",true)).contentType("application/json").content(body))
                .andExpect(status().isOk()).andExpect(jsonPath("$.role").value("viewer"));
        mvc.perform(get(scope+"/sync").with(user("viewer",true))).andExpect(status().isOk());
        mvc.perform(post(scope+"/sync").with(user("viewer",true)).contentType("application/json").content(operation(UUID.randomUUID(),UUID.randomUUID(),0,false,"Unauthorized")))
                .andExpect(status().isForbidden());
        mvc.perform(delete(scope+"/members/viewer").with(user("owner",true))).andExpect(status().isNoContent());
        mvc.perform(get(scope+"/sync").with(user("viewer",true))).andExpect(status().isNotFound());
    }

    @Test void persistsIdempotencyConflictCursorOrderAndTombstones() throws Exception {
        create();
        UUID task = UUID.randomUUID(), op = UUID.randomUUID();
        String first = operation(op,task,0,false,"First");
        var a = json.readTree(push(first,"owner")).path("results").get(0);
        assertThat(a.path("change").path("version").asLong()).isEqualTo(1);
        assertThat(a).isEqualTo(json.readTree(push(first,"owner")).path("results").get(0));
        mvc.perform(post(scope+"/sync").with(user("owner",true)).contentType("application/json")
                .content(operation(op,task,0,false,"Different"))).andExpect(status().isConflict());
        var stale = json.readTree(push(operation(UUID.randomUUID(),task,0,false,"Stale edit"),"owner")).path("results").get(0);
        assertThat(stale.path("status").asText()).isEqualTo("conflict");
        assertThat(stale.path("change").path("payload").path("title").asText()).isEqualTo("First");
        try (var pool = Executors.newVirtualThreadPerTaskExecutor()) {
            var x = pool.submit(() -> json.readTree(push(operation(UUID.randomUUID(),task,1,false,"Writer A"),"owner")).path("results").get(0).path("status").asText());
            var y = pool.submit(() -> json.readTree(push(operation(UUID.randomUUID(),task,1,false,"Writer B"),"owner")).path("results").get(0).path("status").asText());
            assertThat(java.util.List.of(x.get(5,TimeUnit.SECONDS),y.get(5,TimeUnit.SECONDS))).containsExactlyInAnyOrder("applied","conflict");
        }
        assertThat(json.readTree(push(operation(UUID.randomUUID(),task,2,true,"Deleted"),"owner")).path("results").get(0).path("change").path("deleted").asBoolean()).isTrue();
        mvc.perform(get(scope+"/sync?cursor=0&limit=2").with(user("owner",true))).andExpect(status().isOk())
                .andExpect(jsonPath("$.nextCursor").value(2)).andExpect(jsonPath("$.hasMore").value(true));
        mvc.perform(get(scope+"/sync?cursor=2&limit=2").with(user("owner",true))).andExpect(status().isOk())
                .andExpect(jsonPath("$.changes[0].deleted").value(true)).andExpect(jsonPath("$.nextCursor").value(3));
        mvc.perform(get(scope+"/tasks/"+task).with(user("owner",true))).andExpect(status().isNotFound());
    }
    @Test void documentsKeepVersionsAndSseSharesOnlyCursorHints() throws Exception {
        create();
        UUID doc = UUID.randomUUID();
        String path = scope + "/documents/" + doc;
        String first = """
                {"operationId":"%s","baseVersion":0,"payload":{"title":"Draft","content":"First"}}
                """.formatted(UUID.randomUUID());
        String second = """
                {"operationId":"%s","baseVersion":1,"payload":{"title":"Draft","content":"Revised"}}
                """.formatted(UUID.randomUUID());
        mvc.perform(put(path).with(user("owner",true)).contentType("application/json").content(first))
                .andExpect(status().isOk()).andExpect(jsonPath("$.status").value("applied"));
        mvc.perform(put(path).with(user("owner",true)).contentType("application/json").content(second))
                .andExpect(status().isOk()).andExpect(jsonPath("$.change.version").value(2));
        mvc.perform(get(scope+"/documents").with(user("owner",true))).andExpect(status().isOk())
                .andExpect(jsonPath("$.items[0].payload.content").value("Revised"));
        mvc.perform(get(path+"/versions?limit=1").with(user("owner",true))).andExpect(status().isOk())
                .andExpect(jsonPath("$.beforeVersion").value(2)).andExpect(jsonPath("$.hasMore").value(true));
        mvc.perform(get(path+"/versions?beforeVersion=2").with(user("owner",true))).andExpect(status().isOk())
                .andExpect(jsonPath("$.items[0].payload.content").value("First"));
        mvc.perform(get(scope+"/events").accept("text/event-stream").with(user("stranger",true))).andExpect(status().isNotFound());
        var streaming = mvc.perform(get(scope+"/events").accept("text/event-stream").with(user("owner",true)))
                .andExpect(status().isOk()).andExpect(request().asyncStarted()).andReturn();
        String output = "";
        for (int i=0;i<100 && !output.contains("data:2");i++) {
            Thread.sleep(20);
            output = streaming.getResponse().getContentAsString();
        }
        assertThat(output).contains("event:sync","data:2").doesNotContain("Draft","Revised");
        ((org.springframework.mock.web.MockAsyncContext) streaming.getRequest().getAsyncContext()).complete();
    }
}
