package net.ayoub.inventoryservice;

import net.ayoub.inventoryservice.entities.Product;
import net.ayoub.inventoryservice.repository.ProductRepository;
import org.springframework.boot.CommandLineRunner;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.context.annotation.Bean;

import java.util.List;

@SpringBootApplication
public class InventoryServiceApplication {

    public static void main(String[] args) {
        SpringApplication.run(InventoryServiceApplication.class, args);
    }

    @Bean
    @org.springframework.context.annotation.Profile("demo")
    CommandLineRunner commandLineRunner(ProductRepository productRepository) {
        return args -> {
            if (productRepository.count() > 0) {
                return;
            }
            productRepository.saveAll(List.of(
                    Product.builder().name("Computer").price(3200).quantity(11).build(),
                    Product.builder().name("Printer").price(1299).quantity(10).build(),
                    Product.builder().name("Smart Phone").price(5400).quantity(8).build()
            ));

            productRepository.findAll().forEach(p->{
                System.out.println(p.toString());
            });
        };
    }

}
