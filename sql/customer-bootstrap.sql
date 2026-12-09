-- Exécuter ce script sur la base postgres avec le compte administrateur OCI.
-- Les variables customer_username et customer_password sont fournies par psql.
SELECT format('CREATE ROLE %I LOGIN PASSWORD %L', :'customer_username', :'customer_password')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'customer_username')
\gexec

SELECT format('ALTER ROLE %I LOGIN PASSWORD %L', :'customer_username', :'customer_password')
\gexec

-- Keep the database owned by the OCI administrator. The application role gets
-- only the database and schema privileges required by customer-service.
SELECT format('CREATE DATABASE %I OWNER %I', 'customer', 'ecommerce_admin')
WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = 'customer')
\gexec

GRANT CONNECT, CREATE, TEMPORARY ON DATABASE customer TO customer_app;
\connect customer
GRANT USAGE, CREATE ON SCHEMA public TO customer_app;
