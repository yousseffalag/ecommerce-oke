package net.ayoub.billingservice;

import java.util.List;
import net.ayoub.billingservice.feign.CustomerRestClient;
import net.ayoub.billingservice.feign.ProductRestClient;
import net.ayoub.billingservice.model.Product;
import net.ayoub.billingservice.service.BillingService;
import net.ayoub.billingservice.service.BillingService.BillLine;
import net.ayoub.billingservice.service.BillingService.BillRequest;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.web.server.ResponseStatusException;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

@SpringBootTest
class BillingServiceApplicationTests {
    @MockitoBean ProductRestClient products;
    @MockitoBean CustomerRestClient customers;

    @Test
    void walkInSalesAndHistory(@Autowired BillingService service) {
        Product coffee = new Product();
        coffee.setId("moka-latte");
        coffee.setPrice(26);
        coffee.setQuantity(5);
        when(products.getProductById(coffee.getId())).thenReturn(coffee);
        var lines = List.of(new BillLine(coffee.getId(), 2, 26.0));
        var pending = service.createBill(new BillRequest(0L, lines, false));
        var paid = service.createBill(new BillRequest(0L, lines, true));
        assertNull(pending.getPaidAt());
        assertNotNull(paid.getPaidAt());
        var history = service.history(0);
        assertEquals(2, history.orders().size());
        assertEquals(paid.getId(), history.orders().getFirst().id());
        assertEquals(26, history.orders().getFirst().productItems().getFirst().unitPrice());
        assertEquals("Client de passage", service.getBill(paid.getId()).getCustomer().getName());
        assertEquals(service.payBill(pending.getId()), service.payBill(pending.getId()));
        assertThrows(ResponseStatusException.class, () -> service.createBill(new BillRequest(0L,
                List.of(new BillLine(coffee.getId(), 6, null)), true)));
        assertThrows(ResponseStatusException.class, () -> service.createBill(new BillRequest(0L,
                List.of(new BillLine(coffee.getId(), 1, 20.0)), true)));
        verifyNoInteractions(customers);
    }
}
