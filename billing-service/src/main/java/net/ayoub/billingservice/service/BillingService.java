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
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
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
    public record BillRequest(Long customerId, List<BillLine> items, boolean paid) {}
    public record BillLine(String productId, int quantity, Double expectedPrice) {}
    public record Payment(Instant paidAt) {}

    public record Entry(String productId, int quantity, double unitPrice) {}
    public record Ticket(long id, long customerId, Date billingDate, Instant paidAt, List<Entry> productItems) {}
    public record History(List<Ticket> orders, boolean hasNext) {}

    // Resolve names in the UI from its existing catalog and customer list, without per-line Feign calls.
    @Transactional(readOnly = true)
    public History history(int page) {
        if (page < 0) throw new ResponseStatusException(HttpStatus.BAD_REQUEST);
        var result = bills.findAll(PageRequest.of(page, 100, Sort.by("id").descending()));
        var orders = result.getContent().stream().map(b -> new Ticket(b.getId(), b.getCustomerId(),
                b.getBillingDate(), b.getPaidAt(), b.getProductItems().stream()
                .map(i -> new Entry(i.getProductId(), i.getQuantity(), i.getUnitPrice())).toList())).toList();
        return new History(orders, result.hasNext());
    }

    // Zero represents a walk-in sale. Persisted customer IDs are strictly positive.
    private Customer customer(long id, HttpStatus missingStatus) {
        if (id != 0) return fetch(() -> customers.getCustomerById(id), missingStatus);
        Customer guest = new Customer();
        guest.setId(0L);
        guest.setName("Client de passage");
        return guest;
    }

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
        bill.setCustomer(customer(bill.getCustomerId(), HttpStatus.BAD_GATEWAY));
        for (ProductItem item : bill.getProductItems()) {
            item.setProduct(fetch(() -> products.getProductById(item.getProductId()), HttpStatus.BAD_GATEWAY));
        }
        return bill;
    }

    @Transactional
    public Bill createBill(BillRequest request) {
        if (request.customerId() == null || request.customerId() < 0 || request.items() == null || request.items().isEmpty()) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Un client et au moins un produit sont requis.");
        }

        Customer customer = customer(request.customerId(), HttpStatus.UNPROCESSABLE_ENTITY);
        Bill bill = Bill.builder().billingDate(new Date()).customerId(customer.getId()).customer(customer).build();
        Set<String> productIds = new HashSet<>();
        List<ProductItem> lines = new ArrayList<>();
        for (BillLine line : request.items()) {
            if (line == null || line.productId() == null || line.productId().isBlank()
                    || line.quantity() <= 0 || !productIds.add(line.productId())) {
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Les lignes de facture sont invalides.");
            }
            Product product = fetch(() -> products.getProductById(line.productId()), HttpStatus.UNPROCESSABLE_ENTITY);
            if (line.expectedPrice() != null && Double.compare(line.expectedPrice(), product.getPrice()) != 0) {
                throw new ResponseStatusException(HttpStatus.CONFLICT, "Le prix du produit a changé.");
            }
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

        if (request.paid()) bill.setPaidAt(Instant.now());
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
