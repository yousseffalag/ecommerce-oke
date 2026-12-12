package net.ayoub.billingservice.repository;

import net.ayoub.billingservice.entities.Bill;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.data.rest.core.annotation.RepositoryRestResource;

import java.time.Instant;

@RepositoryRestResource(exported = false)
public interface BillRepository extends JpaRepository<Bill,Long> {
    @Modifying
    @Query("update Bill b set b.paidAt = :paidAt where b.id = :id and b.paidAt is null")
    int markPaid(@Param("id") long id, @Param("paidAt") Instant paidAt);
}
