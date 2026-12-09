CREATE TABLE IF NOT EXISTS product (id varchar(255) PRIMARY KEY, name varchar(255) NOT NULL, price double precision NOT NULL CHECK (price >= 0), quantity integer NOT NULL CHECK (quantity >= 0));
