package dev.syncspace;

import java.time.Instant;
import java.util.List;
import dev.syncspace.auth.Identity;
import dev.syncspace.auth.SecurityConfiguration;
import org.junit.jupiter.api.Test;
import org.springframework.security.oauth2.jwt.Jwt;
import static org.assertj.core.api.Assertions.assertThat;

class SecurityClaimsTest {
    static final String PROJECT = "syncspace-test";
    static final String ISSUER = "https://securetoken.google.com/" + PROJECT;
    private Jwt token(String issuer, List<String> audience, String uid, Instant expires, Instant authenticatedAt) {
        var now = Instant.now();
        return Jwt.withTokenValue("test-value").header("alg","RS256").issuer(issuer).audience(audience)
                .subject(uid).issuedAt(now.minusSeconds(900)).expiresAt(expires)
                .claim("auth_time",authenticatedAt.getEpochSecond()).claim("email","USER@example.test")
                .claim("email_verified",true).build();
    }

    @Test void validatesIssuerAudienceSubjectExpirationAndAuthTime() {
        var validate = SecurityConfiguration.firebaseValidator(PROJECT);
        var now = Instant.now();
        assertThat(validate.validate(token(ISSUER,List.of(PROJECT),"uid",now.plusSeconds(900),now)).hasErrors()).isFalse();
        assertThat(validate.validate(token("https://different.example.test",List.of(PROJECT),"uid",now.plusSeconds(900),now)).hasErrors()).isTrue();
        assertThat(validate.validate(token(ISSUER,List.of("other-project"),"uid",now.plusSeconds(900),now)).hasErrors()).isTrue();
        assertThat(validate.validate(token(ISSUER,List.of(PROJECT,"other"),"uid",now.plusSeconds(900),now)).hasErrors()).isTrue();
        assertThat(validate.validate(token(ISSUER,List.of(PROJECT)," ",now.plusSeconds(900),now)).hasErrors()).isTrue();
        assertThat(validate.validate(token(ISSUER,List.of(PROJECT),"uid",now.minusSeconds(300),now)).hasErrors()).isTrue();
        assertThat(validate.validate(token(ISSUER,List.of(PROJECT),"uid",now.plusSeconds(900),now.plusSeconds(900))).hasErrors()).isTrue();
    }

    @Test void onlyVerifiedEmailsAreUsedForInvitations() {
        var now = Instant.now();
        var good = token(ISSUER,List.of(PROJECT),"uid",now.plusSeconds(900),now);
        assertThat(Identity.from(good).email()).isEqualTo("user@example.test");
        var unverified = Jwt.withTokenValue("example").header("alg","RS256").subject("uid").claim("email","user@example.test").build();
        assertThat(Identity.from(unverified).email()).isNull();
    }
}
