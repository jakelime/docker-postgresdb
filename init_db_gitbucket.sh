#!/bin/sh
# This script is POSIX-compliant and compatible with ash/alpine.
set -e

DB_NAME="${GB_DB_NAME:-gitbucket}"
DB_USER="${GB_DB_USER:-gitbucket}"
DB_PASS="${GB_DB_PASSWORD:-gitbucket}"

# Create users idempotently.
echo "Creating user '$DB_USER'..."
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
   DO \$do\$ BEGIN
      IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = '$DB_USER') THEN
         CREATE USER $DB_USER WITH PASSWORD '$DB_PASS';
      END IF;
   END \$do\$;
EOSQL

# Create the database.
echo "Creating database '$DB_NAME' (if it does not exist)..."
# Check if DB exists before creating to prevent errors
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" -tc "SELECT 1 FROM pg_database WHERE datname = '$DB_NAME'" | grep -q 1 ||
   psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" -c "CREATE DATABASE \"$DB_NAME\" OWNER \"$DB_USER\""

# Grant permissions
echo "Applying permissions to role '$DB_USER' on database '$DB_NAME'..."
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname="$DB_NAME" <<-EOSQL
   GRANT ALL PRIVILEGES ON DATABASE "$DB_NAME" TO $DB_USER;
   GRANT ALL ON SCHEMA public TO $DB_USER;
EOSQL

echo "Gitbucket database init complete for DB_NAME($DB_NAME) and DB_USER($DB_USER)."
