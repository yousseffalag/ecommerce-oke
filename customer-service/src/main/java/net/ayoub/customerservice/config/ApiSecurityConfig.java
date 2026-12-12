package net.ayoub.customerservice.config;

import java.util.Arrays;
import java.util.List;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.core.GrantedAuthority;
import org.springframework.security.oauth2.core.DelegatingOAuth2TokenValidator;
import org.springframework.security.oauth2.core.OAuth2Error;
import org.springframework.security.oauth2.core.OAuth2ErrorCodes;
import org.springframework.security.oauth2.core.OAuth2TokenValidator;
import org.springframework.security.oauth2.jwt.JwtValidators;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.security.oauth2.jwt.JwtDecoder;
import org.springframework.security.oauth2.jwt.NimbusJwtDecoder;
import org.springframework.security.oauth2.server.resource.authentication.JwtAuthenticationConverter;
import org.springframework.security.oauth2.server.resource.authentication.JwtGrantedAuthoritiesConverter;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.web.cors.CorsConfiguration;
import org.springframework.web.cors.CorsConfigurationSource;
import org.springframework.web.cors.UrlBasedCorsConfigurationSource;

@Configuration(proxyBeanMethods = false)
public class ApiSecurityConfig {
    @Bean
    SecurityFilterChain apiSecurity(
            HttpSecurity http,
            @Value("${app.security.oidc.issuer-uri:}") String issuer,
            @Value("${app.security.oidc.jwks-uri:}") String jwksUri,
            @Value("${app.security.oidc.audience:}") String audience) throws Exception {
        http.csrf(csrf -> csrf.disable())
                .cors(cors -> {})
                .sessionManagement(session -> session.sessionCreationPolicy(SessionCreationPolicy.STATELESS));

        http.authorizeHttpRequests(auth -> {
            auth.requestMatchers(HttpMethod.OPTIONS, "/**").permitAll()
                    .requestMatchers("/actuator/health/**").permitAll();

            if (configured(issuer, jwksUri, audience)) {
                auth.requestMatchers(HttpMethod.GET, "/", "/index.html", "/assets/**").permitAll();
                auth.requestMatchers(HttpMethod.GET, "/api/customers", "/api/customers/**")
                        .hasAuthority("SCOPE_customers.read")
                        .requestMatchers(HttpMethod.POST, "/api/customers", "/api/customers/**")
                        .hasAuthority("SCOPE_customers.write")
                        .requestMatchers(HttpMethod.PUT, "/api/customers", "/api/customers/**")
                        .hasAuthority("SCOPE_customers.write")
                        .requestMatchers(HttpMethod.PATCH, "/api/customers", "/api/customers/**")
                        .hasAuthority("SCOPE_customers.write")
                        .requestMatchers(HttpMethod.DELETE, "/api/customers", "/api/customers/**")
                        .hasAuthority("SCOPE_customers.write")
                        .anyRequest().denyAll();
            } else {
                auth.anyRequest().denyAll();
            }
        });

        if (configured(issuer, jwksUri, audience)) {
            http.oauth2ResourceServer(oauth2 -> oauth2.jwt(jwt -> jwt
                    .decoder(jwtDecoder(issuer, jwksUri, audience))
                    .jwtAuthenticationConverter(jwtAuthenticationConverter())));
        }
        return http.build();
    }

    @Bean
    CorsConfigurationSource corsConfigurationSource(
            @Value("${app.security.cors.allowed-origins:http://localhost:5173}") String allowedOrigins) {
        CorsConfiguration configuration = new CorsConfiguration();
        configuration.setAllowedOrigins(Arrays.stream(allowedOrigins.split(","))
                .map(String::trim).filter(origin -> !origin.isEmpty()).toList());
        configuration.setAllowedMethods(List.of("GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"));
        configuration.setAllowedHeaders(List.of("Authorization", "Content-Type", "Accept"));
        configuration.setAllowCredentials(false);
        configuration.setMaxAge(3600L);

        UrlBasedCorsConfigurationSource source = new UrlBasedCorsConfigurationSource();
        source.registerCorsConfiguration("/**", configuration);
        return source;
    }

    private static boolean configured(String issuer, String jwksUri, String audience) {
        return !issuer.isBlank() && !jwksUri.isBlank() && !audience.isBlank();
    }

    private static JwtDecoder jwtDecoder(String issuer, String jwksUri, String audience) {
        NimbusJwtDecoder decoder = NimbusJwtDecoder.withJwkSetUri(jwksUri).build();
        OAuth2TokenValidator<Jwt> issuerValidator = JwtValidators.createDefaultWithIssuer(issuer);
        OAuth2TokenValidator<Jwt> audienceValidator = jwt -> jwt.getAudience().contains(audience)
                ? org.springframework.security.oauth2.core.OAuth2TokenValidatorResult.success()
                : org.springframework.security.oauth2.core.OAuth2TokenValidatorResult.failure(
                        new OAuth2Error(OAuth2ErrorCodes.INVALID_TOKEN, "Token audience does not match", null));
        decoder.setJwtValidator(new DelegatingOAuth2TokenValidator<>(issuerValidator, audienceValidator));
        return decoder;
    }

    private static JwtAuthenticationConverter jwtAuthenticationConverter() {
        JwtGrantedAuthoritiesConverter scopes = new JwtGrantedAuthoritiesConverter();
        JwtAuthenticationConverter converter = new JwtAuthenticationConverter();
        converter.setJwtGrantedAuthoritiesConverter(jwt -> scopes.convert(jwt).stream()
                .map(authority -> authority.getAuthority())
                .map(authority -> {
                    String scope = authority.startsWith("SCOPE_") ? authority.substring(6) : authority;
                    int lastSlash = scope.lastIndexOf('/');
                    return (GrantedAuthority) new SimpleGrantedAuthority(
                            "SCOPE_" + (lastSlash >= 0 ? scope.substring(lastSlash + 1) : scope));
                })
                .toList());
        return converter;
    }
}
