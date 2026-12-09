package net.ayoub.billingservice.service;

import feign.FeignException;
import net.ayoub.billingservice.entities.Bill;
import net.ayoub.billingservice.entities.ProductItem;
import net.ayoub.billingservice.feign.CustomerRestClient;
import net.ayoub.billingservice.feign.ProductRestClient;
import net.ayoub.billingservice.model.Customer;
import net.ayoub.billingservice.model.Product;
import net.ayoub.billingservice.repository.BillRepository;
import net.ayoub.billingservice.repository.ProductItemRepository;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import java.time.Instant;
import java.util.ArrayList;
import java.util.Date;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.function.Supplier;

@Service
public class BillingService {
    public record BillRequest(long customerId, List<BillLine> items) {}
    public record BillLine(String productId, int quantity) {}
    public record Payment(Instant paidAt) {}

    private final BillRepository bills;
    private final ProductItemRepository items;
    private final CustomerRestClient customers;
    private final ProductRestClient products;

    public BillingService(BillRepository bills, ProductItemRepository items,
                          CustomerRestClient customers, ProductRestClient products) {
        this.bills = bills;
        this.items = items;
        this.customers = customers;
        this.products = products;
    }

    @Transactional(readOnly = true)
    public Bill getBill(long id) {
        Bill bill = findBill(id);
        bill.setCustomer(fetch(() -> customers.getCustomerById(bill.getCustomerId()), HttpStatus.BAD_GATEWAY));
        for (ProductItem item : bill.getProductItems()) {
            item.setProduct(fetch(() -> products.getProductById(item.getProductId()), HttpStatus.BAD_GATEWAY));
        }
        return bill;
    }

    @Transactional
    public Bill createBill(BillRequest request) {
        if (request.customerId() <= 0 || request.items() == null || request.items().isEmpty()) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Un client et au moins un produit sont requis.");
        }

        Customer customer = fetch(() -> customers.getCustomerById(request.customerId()), HttpStatus.UNPROCESSABLE_ENTITY);
        Bill bill = Bill.builder().billingDate(new Date()).customerId(customer.getId()).customer(customer).build();
        Set<String> productIds = new HashSet<>();
        List<ProductItem> lines = new ArrayList<>();
        for (BillLine line : request.items()) {
            if (line == null || line.productId() == null || line.productId().isBlank()
                    || line.quantity() <= 0 || !productIds.add(line.productId())) {
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Les lignes de facture sont invalides.");
            }
            Product product = fetch(() -> products.getProductById(line.productId()), HttpStatus.UNPROCESSABLE_ENTITY);
            if (line.quantity() > product.getQuantity()) {
                throw new ResponseStatusException(HttpStatus.CONFLICT, "Quantité supérieure au stock disponible.");
            }
            lines.add(ProductItem.builder()
                    .bill(bill)
                    .productId(product.getId())
                    .product(product)
                    .quantity(line.quantity())
                    .unitPrice(product.getPrice())
                    .build());
        }

        bills.save(bill);
        bill.setProductItems(items.saveAll(lines));
        return bill;
    }

    @Transactional
    public Payment payBill(long id) {
        bills.markPaid(id, Instant.now());
        return new Payment(findBill(id).getPaidAt());
    }

    private Bill findBill(long id) {
        return bills.findById(id)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Facture introuvable."));
    }

    private <T> T fetch(Supplier<T> request, HttpStatus missingStatus) {
        try {
            T result = request.get();
            if (result != null) {
                return result;
            }
        } catch (FeignException e) {
            if (e.status() != 404) {
                throw new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE, "Service distant indisponible.", e);
            }
        }
        throw new ResponseStatusException(missingStatus, "Client ou produit introuvable.");
    }
}
