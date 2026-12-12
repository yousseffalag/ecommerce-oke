package net.ayoub.inventoryservice;

import java.util.List;
import org.springframework.boot.CommandLineRunner;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;

@Component
public class CafeMenu implements CommandLineRunner {
    record Item(String id, String name, int price) {}
    private static final List<Item> MENU = List.of(
            new Item("moka-cappuccino", "Cappuccino", 24),
            new Item("moka-latteGlace", "Latte glacé", 28),
            new Item("moka-matcha", "Matcha latte", 32),
            new Item("moka-croissant", "Croissant pur beurre", 14),
            new Item("moka-espresso", "Espresso", 14),
            new Item("moka-latte", "Café latte", 26),
            new Item("moka-caramel", "Caramel glacé", 32),
            new Item("moka-cookie", "Cookie chocolat", 16),
            new Item("moka-americano", "Americano", 18),
            new Item("moka-the", "Thé glacé citron", 22),
            new Item("moka-brownie", "Brownie fondant", 20),
            new Item("moka-frappe", "Moka frappé", 34));

    private final JdbcTemplate db;

    CafeMenu(JdbcTemplate db) {
        this.db = db;
    }

    @Override
    public void run(String... args) {
        // Stable IDs keep restarts and simultaneous OKE replicas from resetting edited items.
        for (Item item : MENU) {
            try {
                db.update("""
                        insert into product (id, name, price, quantity)
                        select ?, ?, ?, 30
                        where not exists (select 1 from product where id = ? or lower(name) = lower(?))
                        """, item.id(), item.name(), item.price(), item.id(), item.name());
            } catch (DuplicateKeyException concurrentInsert) {
                if (!Boolean.TRUE.equals(db.queryForObject(
                        "select exists(select 1 from product where id = ?)", Boolean.class, item.id()))) {
                    throw concurrentInsert;
                }
            }
        }
    }
}
