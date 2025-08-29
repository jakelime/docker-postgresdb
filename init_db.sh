#!/bin/bash
# This script should be placed in /docker-entrypoint-initdb.d/
# It will be executed automatically by the postgres container on startup.
# Make sure this script is executable (e.g., chmod +x init-db.sh)

# Exit immediately if a command exits with a non-zero status.
set -e

# Perform all role and user creation as the default postgres superuser.
# The `psql` command is run with a "here document" (<<-EOSQL), which allows
# the shell to substitute variables like ${PGDB_USER1} before sending the
# script to the postgres server.
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL

    -- Step 1: Create roles idempotently (only if they don't exist)
    DO
    \$do\$
    BEGIN
       IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'readonly') THEN
          CREATE ROLE readonly;
       END IF;
    END
    \$do\$;

    DO
    \$do\$
    BEGIN
       IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'readwrite') THEN
          CREATE ROLE readwrite;
       END IF;
    END
    \$do\$;


    -- Step 2: Create users idempotently and assign their properties.
    -- Create Application user with read-write privileges
    DO
    \$do\$
    BEGIN
       IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = '${PGDB_USER1}') THEN
          CREATE USER ${PGDB_USER1} WITH PASSWORD '${PGDB_USER1_PASSWORD}';
       END IF;
    END
    \$do\$;
    
    -- Grant privileges and set properties (these commands are safe to run multiple times)
    GRANT readwrite TO ${PGDB_USER1};
    ALTER ROLE ${PGDB_USER1} WITH SUPERUSER CREATEDB CREATEROLE LOGIN;
    ALTER ROLE ${PGDB_USER1} SET client_encoding TO 'utf8';
    ALTER ROLE ${PGDB_USER1} SET default_transaction_isolation TO 'read committed';
    ALTER ROLE ${PGDB_USER1} SET timezone TO 'UTC';

    -- Create reader user with read-only privileges
    DO
    \$do\$
    BEGIN
       IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = '${PGDB_USER2}') THEN
          CREATE USER ${PGDB_USER2} WITH PASSWORD '${PGDB_USER2_PASSWORD}';
       END IF;
    END
    \$do\$;

    GRANT readonly TO ${PGDB_USER2};
    ALTER ROLE ${PGDB_USER2} SET client_encoding TO 'utf8';
    ALTER ROLE ${PGDB_USER2} SET default_transaction_isolation TO 'read committed';
    ALTER ROLE ${PGDB_USER2} SET timezone TO 'UTC';

EOSQL


# Step 3, 4, 5: Create databases and apply grants for each one.
# We loop through the environment variables POSTGRES_DB1 and POSTGRES_DB2.
for DB in "$POSTGRES_DB1" "$POSTGRES_DB2"
do
  echo "Setting up database: $DB"

  # Create the database if it doesn't exist.
  # We have to run this in a separate command because CREATE DATABASE cannot be in a transaction block.
  psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" -tc "SELECT 1 FROM pg_database WHERE datname = '$DB'" | grep -q 1 || psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" -c "CREATE DATABASE \"$DB\""
  
  # Now, connect to the newly created (or existing) database and apply permissions.
  psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname="$DB" <<-EOSQL
    -- Grant CONNECT privilege to the roles for this database.
    -- This allows the users to connect to it.
    GRANT CONNECT ON DATABASE "$DB" TO readonly;
    GRANT CONNECT ON DATABASE "$DB" TO readwrite;

    -- Grant schema-level permissions for the 'public' schema.
    -- Permissions for readonly role in this database
    GRANT USAGE ON SCHEMA public TO readonly;
    GRANT SELECT ON ALL TABLES IN SCHEMA public TO readonly;
    ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO readonly;

    -- Permissions for readwrite role in this database
    GRANT USAGE ON SCHEMA public TO readwrite;
    GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO readwrite;
    ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO readwrite;
EOSQL
done

echo "Database initialization complete."
