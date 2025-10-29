#!/bin/sh
# This script is POSIX-compliant and compatible with ash/alpine.
# It is executed when the container starts for the first time.

# Exit immediately if a command exits with a non-zero status.
set -e

# Step 1: Create generic 'readonly' and 'readwrite' roles.
echo "Creating readonly and readwrite roles..."
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
    DO
    \$do\$
    BEGIN
       IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'readonly') THEN
          CREATE ROLE readonly;
       END IF;
       IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'readwrite') THEN
          CREATE ROLE readwrite;
       END IF;
    END
    \$do\$;
EOSQL

# Step 2: Loop through the databases to be created (POSIX-compliant loop).
for i in 1 2 3
do
    # Dynamically construct the names of the environment variables.
    DB_NAME_VAR="PGDB_DB${i}_NAME"
    RW_USER_VAR="PGDB_DB${i}_USER1"
    RW_PASS_VAR="PGDB_DB${i}_USER1_PASSWORD"
    RO_USER_VAR="PGDB_DB${i}_USER2"
    RO_PASS_VAR="PGDB_DB${i}_USER2_PASSWORD"

    # Use 'eval' for POSIX-compliant indirect expansion.
    eval DB_NAME=\$"$DB_NAME_VAR"
    eval RW_USER=\$"$RW_USER_VAR"
    eval RW_PASS=\$"$RW_PASS_VAR"
    eval RO_USER=\$"$RO_USER_VAR"
    eval RO_PASS=\$"$RO_PASS_VAR"

    # If the database name is not defined, skip to the next iteration.
    if [ -z "$DB_NAME" ]; then
        echo "Database index $i is not configured. Skipping."
        continue
    fi

    echo "--- Processing configuration for database: $DB_NAME ---"

    # Step 3: Create users idempotently.
    echo "Creating users '$RW_USER' and '$RO_USER' (if they don't exist)..."
    psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
        DO \$do\$ BEGIN
           IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = '$RW_USER') THEN
              CREATE USER $RW_USER WITH PASSWORD '$RW_PASS';
           END IF;
        END \$do\$;
        GRANT readwrite TO $RW_USER;

        DO \$do\$ BEGIN
           IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = '$RO_USER') THEN
              CREATE USER $RO_USER WITH PASSWORD '$RO_PASS';
           END IF;
        END \$do\$;
        GRANT readonly TO $RO_USER;
EOSQL

    # Step 4: Create the database.
    echo "Creating database '$DB_NAME' (if it does not exist)..."
    psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" -tc "SELECT 1 FROM pg_database WHERE datname = '$DB_NAME'" | grep -q 1 || psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" -c "CREATE DATABASE \"$DB_NAME\""

    # Step 5: Grant permissions within the new database.
    echo "Applying permissions to roles on database '$DB_NAME'..."
    psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname="$DB_NAME" <<-EOSQL
        GRANT CONNECT ON DATABASE "$DB_NAME" TO readwrite;
        GRANT CONNECT ON DATABASE "$DB_NAME" TO readonly;

        GRANT USAGE, CREATE ON SCHEMA public TO readwrite;
        GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO readwrite;
        ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO readwrite;
        GRANT USAGE, SELECT, UPDATE ON ALL SEQUENCES IN SCHEMA public TO readwrite;
        ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT USAGE, SELECT, UPDATE ON SEQUENCES TO readwrite;

        GRANT USAGE ON SCHEMA public TO readonly;
        GRANT SELECT ON ALL TABLES IN SCHEMA public TO readonly;
        ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO readonly;
        GRANT SELECT ON ALL SEQUENCES IN SCHEMA public TO readonly;
        ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON SEQUENCES TO readonly;
EOSQL

    echo "--- Finished configuration for database: $DB_NAME ---"
done

echo ""
echo "Database initialization complete."