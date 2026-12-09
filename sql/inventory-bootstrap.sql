-- Run against the PostgreSQL maintenance database with the OCI admin role.
-- psql variables app_username and app_password come from the Inventory Vault secret.
SELECT format('CREATE ROLE %I LOGIN PASSWORD %L', :'app_username', :'app_password')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'app_username')
\gexec

SELECT format('ALTER ROLE %I LOGIN PASSWORD %L', :'app_username', :'app_password')
\gexec

SELECT format('CREATE DATABASE %I OWNER %I', 'inventory', 'ecommerce_admin')
WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = 'inventory')
\gexec

GRANT CONNECT, CREATE, TEMPORARY ON DATABASE inventory TO inventory_app;
\connect inventory
GRANT USAGE, CREATE ON SCHEMA public TO inventory_app;
