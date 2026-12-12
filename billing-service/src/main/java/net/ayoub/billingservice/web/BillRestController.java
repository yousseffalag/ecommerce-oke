package net.ayoub.billingservice.web;

import net.ayoub.billingservice.entities.Bill;
import net.ayoub.billingservice.service.BillingService;
import net.ayoub.billingservice.service.BillingService.BillRequest;
import net.ayoub.billingservice.service.BillingService.Payment;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

@CrossOrigin(origins = "${app.web-origin}")
@RestController
@RequestMapping("/bills")
public class BillRestController {
    private final BillingService billing;

    public BillRestController(BillingService billing) {
        this.billing = billing;
    }

    @GetMapping("/history")
    public BillingService.History history(@RequestParam(defaultValue = "0") int page) {
        return billing.history(page);
    }

    @GetMapping("/{id}")
    public Bill getBill(@PathVariable long id) {
        return billing.getBill(id);
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public Bill createBill(@RequestBody BillRequest request) {
        return billing.createBill(request);
    }

    @PostMapping("/{id}/payments")
    public Payment payBill(@PathVariable long id) {
        return billing.payBill(id);
    }
}
