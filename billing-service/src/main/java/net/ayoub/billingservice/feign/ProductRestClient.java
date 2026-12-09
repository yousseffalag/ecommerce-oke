package net.ayoub.billingservice.feign;

import net.ayoub.billingservice.model.Product;
import org.springframework.cloud.openfeign.FeignClient;

import org.springframework.hateoas.PagedModel;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;


@FeignClient(name = "inventory-service", url = "${services.inventory.url:}")
public interface ProductRestClient {
    @GetMapping("/api/products/{id}")
    Product getProductById(@PathVariable String id);
    @GetMapping("/api/products")
    PagedModel<Product> getAllProducts();
}
