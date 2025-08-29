# Docker builder for PostgreSQL DB

Builds PostgresDB docker instance.

This is designed to be a git submodule to be used as part of the docker-compose method.

The docker image `postgres:17.2-alpine` comes with init features.
We can use a `init-db.sh`, abstract the secret environment variables and put it in
the designated folder.

Postgres will automatically deploy the init accordingly (refer to documentation on Dockerhub)

## Folder Structure

```text
.[docker-compose root dir]
├── src-pgdb/ (this repo)
│   ├── .env
│   ├── .env.prod
│   ├── Dockerfile
│   └── init_db.sh
├── [ ... ]/ (other git submodule)
├── .env
├── .gitignore
├── .gitmodules
├── docker-compose.yml
├── c1-_modules.sh
├── c1-init.sh
└── readme.md
```

## Example docker-compose.yml

The `Dockerfile` in this project is designed to work with `docker-compose.yml` in this format.

- Ports to be exposed are controlled from the `docker-compose`.
- Entrypoint is also controlled from `docker-compose`

The reason why this is done this way is to have the env variables control from the
root, at compose level.

```yaml
services:
  nginx:
    profiles: [prod, dev]
    restart: unless-stopped
    container_name: nginx
    build:
      context: ./src-nginx
      args:
        url_docker: ${url_docker_index}
    ports:
      - "80:80"
      - "443:443"
    volumes:
      - "${MOUNTED_DATA_DISK}/jetforge/www/static:/www/static"
      - "${MOUNTED_DATA_DISK}/jetforge/www/media:/www/media"
    networks:
      - jf_net

  jetforge:
    profiles: [prod, dev]
    restart: unless-stopped
    container_name: jetforge
    env_file:
      - ./src-jetforge/.env.prod
    build:
      context: ./src-jetforge
      args:
        url_pypi: ${url_pypi_index}
        url_docker: ${url_docker_index}
    ports:
      - ${JETFORGE_PORT}:${JETFORGE_PORT}
    volumes:
      ## Maps host dir, mount into to container vol
      - ${MOUNTED_DATA_DISK}/jetforge/www/static:${MOUNTED_DATA_DISK}/jetforge/www/static
      - ${MOUNTED_DATA_DISK}/jetforge/www/media:${MOUNTED_DATA_DISK}/jetforge/www/media
      - ${MOUNTED_DATA_DISK}/jetforge/jetforge_data:${MOUNTED_DATA_DISK}/jetforge/jetforge_data
    networks:
      - jf_net
    entrypoint:
      - bash
      - "-c"
      - "gunicorn main.wsgi:application --bind 0.0.0.0:${JETFORGE_PORT}"
    depends_on:
      pgdb:
        condition: service_healthy

  pgdb:
    profiles: [prod, dev]
    container_name: pgdb
    restart: unless-stopped
    env_file:
      - path: ./src-pgdb/.env
    build:
      context: ./src-pgdb
      args:
        url_docker: ${url_docker_index}
    ports:
      - "$PGDB_PORT:$PGDB_PORT"
    command:
      - postgres
      - "-p"
      - ${PGDB_PORT}
    healthcheck:
      test:
        - CMD-SHELL
        - "pg_isready -d jetforge_db -U jetforgeapp -p ${PGDB_PORT}"
    volumes:
      - ${MOUNTED_DATA_DISK}/jetforge/postgresql/data:/var/lib/postgresql/data
    networks:
      - jf_net

networks:
  jf_net:
```

## Example builder script

Since the docker image `postgres:17.2-alpine` comes with nice initialization features,
we do not need to write our own scripts to do this.
The PostgresDB should be automatically initialized and built with simple docker-compose
commands.

The example below illustrate building a App service, with depends on PostgresDB.

```bash
#!/bin/bash
source c1-_modules.sh

loads_env_file

STATIC_DIR="$MOUNTED_DATA_DISK/jetforge/www/static"
MEDIA_DIR="$MOUNTED_DATA_DISK/jetforge/www/media"
JETFORGE_DATA_DIR="$MOUNTED_DATA_DISK/jetforge/jetforge_data"
GITBUCKET_DATA_DIR="$MOUNTED_DATA_DISK/jetforge/gitbucket_data"
JUPYTER_DATA_DIR="$MOUNTED_DATA_DISK/jetforge/jupyter_data"
JFAPI_DATA_DIR="$MOUNTED_DATA_DISK/jetforge/jfapi_data"
PARTYAPP_DATA_DIR="$MOUNTED_DATA_DISK/jetforge/partyapp_data"


# Function to create directories if they don't exist
create_directories_with_permissions() {
    echo "Creating directories if they do not exist..."
    create_directory_and_fix_permission "$STATIC_DIR"
    create_directory_and_fix_permission "$MEDIA_DIR"
    create_directory_and_fix_permission "$JETFORGE_DATA_DIR"
    create_directory_and_fix_permission "$GITBUCKET_DATA_DIR"
    create_directory_and_fix_permission "$JUPYTER_DATA_DIR"
    create_directory_and_fix_permission "$JFAPI_DATA_DIR"
    create_directory_and_fix_permission "$PARTYAPP_DATA_DIR"
}

# Main script execution
create_directories_with_permissions

echo "Directory setup and permission fixing complete."

source c1-build-nginx.sh
source c1-build-jetforge.sh
source c1-build-mgdb.sh
docker compose --profile prod up
```
