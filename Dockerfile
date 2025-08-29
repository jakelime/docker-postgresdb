ARG url_docker=docker.io
ARG PGDB_PORT=23501
FROM ${url_docker}/postgres:17.2-alpine

COPY init_db.sh /docker-entrypoint-initdb.d/init_db.sh
RUN chmod +x /docker-entrypoint-initdb.d/init_db.sh
