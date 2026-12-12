package net.ayoub.customerservice;

import java.security.KeyPairGenerator;
import java.util.Base64;

import jakarta.servlet.Filter;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;
import org.springframework.boot.test.context.SpringBootTest;

@SpringBootTest
class CustomerServiceApplicationTests {

    @DynamicPropertySource
    static void keys(DynamicPropertyRegistry registry) throws Exception {
        var keys = KeyPairGenerator.getInstance("RSA").generateKeyPair();
        var encoder = Base64.getEncoder();
        registry.add("COMMERCE_SIGNING_KEY", () -> encoder.encodeToString(keys.getPrivate().getEncoded()));
        registry.add("COMMERCE_VERIFY_KEY", () -> encoder.encodeToString(keys.getPublic().getEncoded()));
        registry.add("COMMERCE_VIEWER_HASH", () -> "000102030405060708090a0b0c0d0e0ff2fdca7b71942720943fa0636cefa4120aea7dd5cce3545eb95e4179bb644870");
        registry.add("COMMERCE_ADMIN_HASH", () -> "unused");
    }

    @Test
    void onlyLoginIsPublic(@Autowired WebApplicationContext context,
                           @Autowired @Qualifier("springSecurityFilterChain") Filter security) throws Exception {
        var mvc = MockMvcBuilders.webAppContextSetup(context).addFilters(security).build();
        mvc.perform(get("/api/customers")).andExpect(status().isUnauthorized());
        mvc.perform(post("/api/customers/auth/login")
                        .header("Origin", "http://localhost:5173")
                        .contentType("application/json")
                        .content("""
                                {"username":"viewer","password":"fixture"}
                                """))
                .andExpect(status().isOk())
                .andExpect(header().string("Access-Control-Allow-Origin", "http://localhost:5173"))
                .andExpect(jsonPath("$.token").isNotEmpty())
                .andExpect(jsonPath("$.canWrite").value(false));
    }
}
