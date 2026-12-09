package net.ayoub.customerservice;

import net.ayoub.customerservice.config.CustomerConfigParams;
import net.ayoub.customerservice.entities.Customer;
import net.ayoub.customerservice.repository.CustomerRepository;
import org.springframework.boot.CommandLineRunner;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.context.annotation.Bean;

import java.util.List;

@SpringBootApplication
@EnableConfigurationProperties(CustomerConfigParams.class)
public class CustomerServiceApplication {

    public static void main(String[] args) {
        SpringApplication.run(CustomerServiceApplication.class, args);
    }

    @Bean
    @org.springframework.context.annotation.Profile("demo")
    CommandLineRunner commandLineRunner(CustomerRepository customerRepository) {
        return args -> {
            if (customerRepository.count() > 0) {
                return;
            }
            customerRepository.saveAll(List.of(
                    Customer.builder().name("Mohamed").email("customer2@example.com").build(),
                    Customer.builder().name("Imane").email("customer2@example.com").build(),
                    Customer.builder().name("Yassine").email("customer2@example.com").build()
            ));
        };
    }
}
