package net.ayoub.billingservice.config;

import java.util.Arrays;
import java.util.Set;
import java.util.stream.Collectors;

import feign.RequestInterceptor;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.security.oauth2.client.AuthorizedClientServiceOAuth2AuthorizedClientManager;
import org.springframework.security.oauth2.client.InMemoryOAuth2AuthorizedClientService;
import org.springframework.security.oauth2.client.OAuth2AuthorizeRequest;
import org.springframework.security.oauth2.client.OAuth2AuthorizedClientManager;
import org.springframework.security.oauth2.client.OAuth2AuthorizedClientService;
import org.springframework.security.oauth2.client.registration.ClientRegistration;
import org.springframework.security.oauth2.client.registration.ClientRegistrationRepository;
import org.springframework.security.oauth2.client.registration.InMemoryClientRegistrationRepository;
import org.springframework.security.oauth2.core.AuthorizationGrantType;
import org.springframework.security.oauth2.core.ClientAuthenticationMethod;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.oauth2.server.resource.authentication.JwtAuthenticationToken;

@Configuration(proxyBeanMethods = false)
public class BillingInternalOAuthConfiguration {
    private static final String REGISTRATION_ID = "billing-to-commerce-read";

    @Bean
    @ConditionalOnProperty(name = "billing.internal.oauth2.enabled", havingValue = "true")
    ClientRegistrationRepository internalClientRegistrations(
            @Value("${billing.internal.oauth2.token-uri}") String tokenUri,
            @Value("${billing.internal.oauth2.client-id}") String clientId,
            @Value("${billing.internal.oauth2.client-secret}") String clientSecret,
            @Value("${billing.internal.oauth2.scopes}") String scopes) {
        ClientRegistration registration = ClientRegistration.withRegistrationId(REGISTRATION_ID)
                .clientId(clientId)
                .clientSecret(clientSecret)
                .clientAuthenticationMethod(ClientAuthenticationMethod.CLIENT_SECRET_BASIC)
                .authorizationGrantType(AuthorizationGrantType.CLIENT_CREDENTIALS)
                .tokenUri(tokenUri)
                .scope(parseScopes(scopes))
                .build();
        return new InMemoryClientRegistrationRepository(registration);
    }

    @Bean
    @ConditionalOnProperty(name = "billing.internal.oauth2.enabled", havingValue = "true")
    OAuth2AuthorizedClientService internalAuthorizedClients(ClientRegistrationRepository registrations) {
        return new InMemoryOAuth2AuthorizedClientService(registrations);
    }

    @Bean
    @ConditionalOnProperty(name = "billing.internal.oauth2.enabled", havingValue = "true")
    OAuth2AuthorizedClientManager internalAuthorizedClientManager(
            ClientRegistrationRepository registrations,
            OAuth2AuthorizedClientService authorizedClients) {
        return new AuthorizedClientServiceOAuth2AuthorizedClientManager(registrations, authorizedClients);
    }

    @Bean
    RequestInterceptor internalBearerToken(
            ObjectProvider<OAuth2AuthorizedClientManager> managerProvider,
            @Value("${billing.internal.oauth2.enabled:false}") boolean enabled) {
        return template -> {
            if (!enabled) {
                Authentication authentication = SecurityContextHolder.getContext().getAuthentication();
                if (authentication instanceof JwtAuthenticationToken jwtAuthentication
                        && jwtAuthentication.isAuthenticated()) {
                    template.header("Authorization", "Bearer " + jwtAuthentication.getToken().getTokenValue());
                    return;
                }
                throw new IllegalStateException("No authenticated caller token is available for the internal request");
            }

            OAuth2AuthorizedClientManager manager = managerProvider.getIfAvailable();
            if (manager == null) {
                throw new IllegalStateException("Billing OAuth2 client credentials manager is unavailable");
            }

            var authorizedClient = manager.authorize(OAuth2AuthorizeRequest
                    .withClientRegistrationId(REGISTRATION_ID)
                    .principal("billing-service")
                    .build());
            if (authorizedClient == null || authorizedClient.getAccessToken() == null) {
                throw new IllegalStateException("Identity provider did not return a Billing service access token");
            }
            template.header("Authorization", "Bearer " + authorizedClient.getAccessToken().getTokenValue());
        };
    }

    private static Set<String> parseScopes(String scopes) {
        return Arrays.stream(scopes.split("[,\\s]+"))
                .map(String::trim)
                .filter(scope -> !scope.isEmpty())
                .collect(Collectors.toUnmodifiableSet());
    }
}
