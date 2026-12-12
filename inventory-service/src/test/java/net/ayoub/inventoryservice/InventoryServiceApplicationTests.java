package net.ayoub.inventoryservice;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.annotation.Transactional;
import static org.junit.jupiter.api.Assertions.*;

@SpringBootTest
class InventoryServiceApplicationTests {
    @Test @Transactional
    void startupPreservesChanges(@Autowired CafeMenu menu, @Autowired JdbcTemplate db) {
        db.update("update product set price=19,quantity=0 where id='moka-espresso'");
        menu.run();
        assertEquals(12, db.queryForObject("select count(*) from product where id like 'moka-%'", Integer.class));
        assertEquals(1, db.queryForObject("select count(*) from product where id='moka-espresso' and price=19 and quantity=0", Integer.class));
    }
}
