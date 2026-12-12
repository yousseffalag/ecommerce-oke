package net.ayoub.customerservice.config;

import java.security.KeyFactory;
import java.security.interfaces.RSAPrivateKey;
import java.security.spec.PKCS8EncodedKeySpec;
import java.time.Instant;
import java.util.Base64;
import java.util.Date;
import java.util.Map;
import java.util.UUID;

import com.nimbusds.jose.JOSEException;
import com.nimbusds.jose.JWSAlgorithm;
import com.nimbusds.jose.JWSHeader;
import com.nimbusds.jose.crypto.RSASSASigner;
import com.nimbusds.jwt.JWTClaimsSet;
import com.nimbusds.jwt.SignedJWT;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.http.CacheControl;
import org.springframework.http.ResponseEntity;
import org.springframework.security.crypto.password.Pbkdf2PasswordEncoder;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

@RestController
@ConditionalOnProperty(name = "COMMERCE_SIGNING_KEY")
public class LoginController {
    private static final String READ = "customers.read products.read bills.read";
    private static final String WRITE = "customers.write products.write bills.write";
    private static final int LIFETIME_SECONDS = 1800;
    private final Map<String, String> hashes;
    private final RSASSASigner signer;
    private final Pbkdf2PasswordEncoder passwords = new Pbkdf2PasswordEncoder("", 16, 600000,
            Pbkdf2PasswordEncoder.SecretKeyFactoryAlgorithm.PBKDF2WithHmacSHA256);
    private long windowEnd;
    private int attempts;

    LoginController(@Value("${COMMERCE_SIGNING_KEY}") String signingKey,
                    @Value("${COMMERCE_ADMIN_HASH}") String adminHash,
                    @Value("${COMMERCE_VIEWER_HASH}") String viewerHash) throws Exception {
        hashes = Map.of("admin", adminHash, "viewer", viewerHash);
        var spec = new PKCS8EncodedKeySpec(Base64.getDecoder().decode(signingKey));
        signer = new RSASSASigner((RSAPrivateKey) KeyFactory.getInstance("RSA").generatePrivate(spec));
    }

    record Credentials(String username, String password) {}
    record Session(String username, String token, int expiresIn, boolean canWrite) {}

    // Bound the number of expensive hash operations per replica, including unknown accounts.
    private synchronized boolean allowAttempt() {
        long now = System.currentTimeMillis();
        if (now >= windowEnd) {
            windowEnd = now + 60_000;
            attempts = 0;
        }
        return ++attempts <= 20;
    }

    @PostMapping(path = "/api/customers/auth/login", consumes = "application/json")
    ResponseEntity<Session> login(@RequestBody Credentials input) throws JOSEException {
        if (!allowAttempt()) {
            return ResponseEntity.status(429).header("Retry-After", "60").build();
        }
        String name = input.username();
        if (name == null || name.length() > 64 || input.password() == null || input.password().length() > 128
                || !passwords.matches(input.password(), hashes.getOrDefault(name, hashes.get("viewer")))
                || !hashes.containsKey(name)) {
            return ResponseEntity.status(401).build();
        }

        boolean canWrite = "admin".equals(name);
        Instant now = Instant.now();
        JWTClaimsSet claims = new JWTClaimsSet.Builder()
                .issuer("https://comptoir.internal").audience("commerce-api").subject(name)
                .issueTime(Date.from(now)).expirationTime(Date.from(now.plusSeconds(LIFETIME_SECONDS)))
                .jwtID(UUID.randomUUID().toString())
                .claim("scope", canWrite ? READ + " " + WRITE : READ).build();
        SignedJWT jwt = new SignedJWT(new JWSHeader(JWSAlgorithm.RS256), claims);
        jwt.sign(signer);
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                .body(new Session(name, jwt.serialize(), LIFETIME_SECONDS, canWrite));
    }
}
