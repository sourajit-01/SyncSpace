package dev.syncspace.auth;

import jakarta.servlet.DispatcherType;
import java.util.Arrays;
import java.util.List;
import io.swagger.v3.oas.annotations.OpenAPIDefinition;
import io.swagger.v3.oas.annotations.info.Info;
import io.swagger.v3.oas.annotations.enums.SecuritySchemeType;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.security.SecurityScheme;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.oauth2.core.OAuth2Error;
import org.springframework.security.oauth2.core.OAuth2TokenValidator;
import org.springframework.security.oauth2.core.OAuth2TokenValidatorResult;
import org.springframework.security.oauth2.core.DelegatingOAuth2TokenValidator;
import org.springframework.security.oauth2.jose.jws.SignatureAlgorithm;
import org.springframework.security.oauth2.jwt.*;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.web.cors.*;

@Configuration
@OpenAPIDefinition(info = @Info(title="SyncSpace", version="1"), security=@SecurityRequirement(name="firebase"))
@SecurityScheme(name="firebase", type=SecuritySchemeType.HTTP, scheme="bearer", bearerFormat="Firebase ID token")
public class SecurityConfiguration {
    @Bean
    JwtDecoder jwtDecoder(@Value("${syncspace.firebase-project-id}") String project) {
        if (!project.matches("[a-z][a-z0-9-]{4,29}"))
            throw new IllegalStateException("Set FIREBASE_PROJECT_ID to your Firebase project ID.");
        NimbusJwtDecoder decoder = NimbusJwtDecoder.withJwkSetUri(
                "https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com")
                .jwsAlgorithm(SignatureAlgorithm.RS256).build();
        decoder.setJwtValidator(firebaseValidator(project));
        return decoder;
    }

    public static OAuth2TokenValidator<Jwt> firebaseValidator(String project) {
        return new DelegatingOAuth2TokenValidator<>(
            JwtValidators.createDefaultWithIssuer("https://securetoken.google.com/" + project),
            jwt -> jwt.getAudience() != null && jwt.getAudience().equals(List.of(project))
                    && jwt.getSubject() != null && !jwt.getSubject().isBlank() && jwt.getSubject().length() <= 128
                    && jwt.getExpiresAt() != null && jwt.getIssuedAt() != null
                    && !jwt.getIssuedAt().isAfter(java.time.Instant.now().plusSeconds(60))
                    && validAuthTime(jwt)
                    ? OAuth2TokenValidatorResult.success()
                    : OAuth2TokenValidatorResult.failure(new OAuth2Error("invalid_token","Invalid Firebase token claims",null))
        );
    }

    private static boolean validAuthTime(Jwt jwt) {
        var authTime = jwt.getClaims().get("auth_time");
        return authTime instanceof Number number && number.longValue() > 0
                && number.longValue() <= java.time.Instant.now().plusSeconds(60).getEpochSecond();
    }

    @Bean SecurityFilterChain filter(HttpSecurity http, @Qualifier("corsSource") CorsConfigurationSource cors,
                                    @Value("${springdoc.api-docs.enabled:false}") boolean docs) throws Exception {
        return http.csrf(csrf -> csrf.disable()).cors(c -> c.configurationSource(cors))
                .sessionManagement(s -> s.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .authorizeHttpRequests(a -> {
                    a.dispatcherTypeMatchers(DispatcherType.ASYNC, DispatcherType.ERROR).permitAll();
                    a.requestMatchers(HttpMethod.GET,"/actuator/health","/actuator/health/liveness","/actuator/health/readiness").permitAll();
                    if (docs) a.requestMatchers(HttpMethod.GET,"/v3/api-docs/**","/swagger-ui/**","/swagger-ui.html").permitAll();
                    a.requestMatchers("/api/v1/**").authenticated().anyRequest().denyAll();
                }).oauth2ResourceServer(o -> o.jwt(j -> {})).build();
    }

    @Bean CorsConfigurationSource corsSource(@Value("${syncspace.cors-origins:}") String origins) {
        CorsConfiguration config = new CorsConfiguration();
        config.setAllowedOrigins(Arrays.stream(origins.split(",")).map(String::trim).filter(v -> !v.isEmpty() && !v.equals("*")).toList());
        config.setAllowedMethods(List.of("GET","POST","PATCH","PUT","DELETE","OPTIONS"));
        config.setAllowedHeaders(List.of("Authorization","Content-Type"));
        config.setMaxAge(600L);
        UrlBasedCorsConfigurationSource src = new UrlBasedCorsConfigurationSource();
        src.registerCorsConfiguration("/api/**",config);
        return src;
    }
}
