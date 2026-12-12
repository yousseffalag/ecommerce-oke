package net.ayoub.billingservice.entities;

import jakarta.persistence.*;
import lombok.*;
import net.ayoub.billingservice.model.Customer;

import java.time.Instant;
import java.util.ArrayList;
import java.util.Date;
import java.util.List;

@Entity
@NoArgsConstructor @AllArgsConstructor @Getter @Setter @Builder
public class Bill {

  @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
  private long id;
  private Date billingDate;
  private long customerId;
  private Instant paidAt;
  @org.hibernate.annotations.BatchSize(size = 100)
  @OneToMany(mappedBy = "bill")
  @Builder.Default
  private List<ProductItem> productItems = new ArrayList<>();
  @Transient private Customer customer;

}
