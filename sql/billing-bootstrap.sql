-- Run against the PostgreSQL maintenance database with the OCI admin role.
-- psql variables app_username and app_password come from the Billing Vault secret.
SELECT format('CREATE ROLE %I LOGIN PASSWORD %L', :'app_username', :'app_password')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'app_username')
\gexec

SELECT format('ALTER ROLE %I LOGIN PASSWORD %L', :'app_username', :'app_password')
\gexec

SELECT format('CREATE DATABASE %I OWNER %I', 'billing', 'ecommerce_admin')
WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = 'billing')
\gexec

GRANT CONNECT, CREATE, TEMPORARY ON DATABASE billing TO billing_app;
\connect billing
GRANT USAGE, CREATE ON SCHEMA public TO billing_app;
