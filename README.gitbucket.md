# Docker builder for PostgreSQL DB

Builds PostgresDB docker instance.

This is designed to be a git submodule to be used as part of the docker-compose method.

The docker image `postgres:18.x-alpine` comes with init features.
We can use a `init-db.sh`, abstract the secret environment variables and put it in
the designated folder.

Postgres will init database according to gitbucket requirements.

## Folder Structure

```text
.[docker-compose root dir]
├── src-nginx/
│   ├── certs/ # (this will be created by build script)
|   |   ├── nginx.crt
│   │   └── nginx.key
│   ├── templates/
│   │   └── default.conf.template # (refer to official docs, envsubst using nginx-docker-image's templates)
│   └── Dockerfile
|
├── src-pgdb/ # PostgresDB
│   └── ...
|
├── src-gitbucket/
|   ├── .env.docker
|   └── Dockerfile
|
├── .env
└── readme.md
```

## Example docker-compose.yml

```yaml
services:
  nginx:
    restart: unless-stopped
    container_name: ${PROJECT_NAME}_nginx
    build:
      context: ./src-nginx
      args:
        url_docker: ${url_docker_index}
    environment:
      - NGINX_ENVSUBST_TEMPLATE_SUFFIX=.template
      - NGINX_ENVSUBST_TEMPLATE_DIR=/etc/nginx/templates
      - NGINX_ENVSUBST_OUTPUT_DIR=/etc/nginx/conf.d
      - SHARED_DATA_DIR=${SHARED_DATA_DIR}
      - NGINX_LOG_FOLDER=${SHARED_LOGS_DIR}/nginx/
      - NGINX_STATIC_FOLDER=${SHARED_DATA_DIR}/www/static/
      - NGINX_MEDIA_FOLDER=${SHARED_DATA_DIR}/www/media/
      - NGINX_PORT_HTTP=${NGINX_PORT_HTTP}
      - NGINX_PORT_HTTPS=${NGINX_PORT_HTTPS}
      - GITBUCKET_PORT=${GITBUCKET_PORT}
      - GITBUCKET_PREFIX=${GITBUCKET_PREFIX}
    ports:
      - "${NGINX_PORT_HTTP}:${NGINX_PORT_HTTP}"
      - "${NGINX_PORT_HTTPS}:${NGINX_PORT_HTTPS}"
    volumes:
      - ./src-nginx/templates:/etc/nginx/templates
      - datashare:/datashare
      - appcache_nginx:/var/cache/nginx
    networks:
      - appnet

  pgdb:
    container_name: ${PROJECT_NAME}_pgdb
    restart: unless-stopped
    env_file:
      - ./src-pgdb/.env.docker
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
    volumes:
      - dbdata_pgdb:/var/lib/postgresql/data
    networks:
      - appnet

  gitbucket:
    restart: unless-stopped
    environment:
      - GITBUCKET_DB_URL=jdbc:postgresql://pgdb:${PGDB_PORT}/gitbucket
      - GITBUCKET_DB_DRIVER=org.postgresql.Driver
      - GITBUCKET_PORT=${GITBUCKET_PORT}
      - GITBUCKET_PREFIX=${GITBUCKET_PREFIX}
    container_name: ${PROJECT_NAME}_gitbucket
    build:
      context: ./src-gitbucket
      args:
        url_docker: ${url_docker_index}
    env_file:
      - ./src-gitbucket/.env.docker
    volumes:
      - data_gitbucket:/gitbucket
    ports:
      - "${GITBUCKET_PORT}:${GITBUCKET_PORT}"
    networks:
      - appnet

networks:
  appnet:

volumes:
  datashare:
  data_gitbucket:
  dbdata_pgdb:
  applogs:
  appcache_nginx:
```

## Quickstart

Assuming you are loaded using the docker-compose.yml configured above,
run the full stack using `docker compose up`.

## Database configuration for Gitbucket

[official-gh-wiki](github.com/gitbucket/gitbucket/wiki/External-database-configuration)

```bash
sudo su - postgres
psql
```

```sql
CREATE DATABASE gitbucket;
CREATE USER gitbucket_user WITH ENCRYPTED PASSWORD 'YOUR_PASSWORD!';
GRANT ALL PRIVILEGES ON DATABASE gitbucket TO gitbucket_user;
GRANT CONNECT ON database gitbucket to gitbucket_user;
```

```json
db {
  url = "jdbc:postgresql://localhost/gitbucket"
  user = "gitbucket_user"
  password = "YOUR_PASSWORD!"
}
```
