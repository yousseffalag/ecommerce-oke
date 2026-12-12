package net.ayoub.inventoryservice.config;

import net.ayoub.inventoryservice.entities.Product;
import org.springframework.context.annotation.Configuration;
import org.springframework.data.rest.core.config.RepositoryRestConfiguration;
import org.springframework.data.rest.webmvc.config.RepositoryRestConfigurer;
import org.springframework.web.servlet.config.annotation.CorsRegistry;

@Configuration
public class RestRepositoryConfig implements RepositoryRestConfigurer {
    @org.springframework.beans.factory.annotation.Value("${app.web-origin}")
    private String origin;

    @Override
    public void configureRepositoryRestConfiguration(RepositoryRestConfiguration config, CorsRegistry cors) {
        cors.addMapping("/**").allowedOrigins(origin).allowedMethods("GET","POST","PATCH","OPTIONS");
        config.exposeIdsFor(Product.class);
    }

}
