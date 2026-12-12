package net.ayoub.customerservice.config;

import java.security.KeyPairGenerator;
import java.util.Base64;
import java.util.Set;

import org.junit.jupiter.api.Test;
import org.springframework.security.oauth2.jwt.JwtException;
import org.springframework.security.oauth2.server.resource.authentication.JwtAuthenticationConverter;

import static org.junit.jupiter.api.Assertions.*;

class LoginControllerTests {
    // PBKDF2-SHA256 fixture generated using the same format as the provisioning script.
    private static final String HASH = "000102030405060708090a0b0c0d0e0ff2fdca7b71942720943fa0636cefa4120aea7dd5cce3545eb95e4179bb644870";

    @Test
    void checksCredentialsAndSignsScopedSessions() throws Exception {
        var generator = KeyPairGenerator.getInstance("RSA");
        generator.initialize(2048);
        var keys = generator.generateKeyPair();
        var encoder = Base64.getEncoder();
        var login = new LoginController(encoder.encodeToString(keys.getPrivate().getEncoded()), HASH, HASH);
        var decoder = ApiSecurityConfig.jwtDecoder(encoder.encodeToString(keys.getPublic().getEncoded()));
        assertEquals(401, login.login(new LoginController.Credentials("admin", "wrong")).getStatusCode().value());
        assertEquals(401, login.login(new LoginController.Credentials("unknown", "fixture")).getStatusCode().value());

        for (String username : Set.of("admin", "viewer")) {
            var session = login.login(new LoginController.Credentials(username, "fixture")).getBody();
            assertNotNull(session);
            var jwt = decoder.decode(session.token());
            assertEquals(username, jwt.getSubject());
            assertEquals(1800, jwt.getExpiresAt().getEpochSecond() - jwt.getIssuedAt().getEpochSecond());
            var authorities = new JwtAuthenticationConverter().convert(jwt).getAuthorities();
            for (String resource : Set.of("customers", "products", "bills")) {
                assertTrue(authorities.stream().anyMatch(a -> a.getAuthority().equals("SCOPE_" + resource + ".read")));
                assertEquals(username.equals("admin"), authorities.stream()
                        .anyMatch(a -> a.getAuthority().equals("SCOPE_" + resource + ".write")));
            }
            var other = ApiSecurityConfig.jwtDecoder(encoder.encodeToString(generator.generateKeyPair().getPublic().getEncoded()));
            assertThrows(JwtException.class, () -> other.decode(session.token()));
        }
        for (int i = 0; i < 16; ++i) {
            login.login(new LoginController.Credentials(null, null));
        }
        assertEquals(429, login.login(new LoginController.Credentials("admin", "fixture")).getStatusCode().value());
    }
}
