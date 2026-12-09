package dev.syncspace.auth;

import java.util.Locale;
import org.springframework.security.oauth2.jwt.Jwt;

public record Identity(String id, String email, String name) {
    public static Identity from(Jwt jwt) {
        String email = jwt.getClaimAsString("email");
        return new Identity(jwt.getSubject(),
                Boolean.TRUE.equals(jwt.getClaimAsBoolean("email_verified")) && email != null && email.length() <= 254
                    ? email.toLowerCase(Locale.ROOT) : null,
                jwt.getClaimAsString("name"));
    }
}
