ARG url_docker=docker.io
FROM ${url_docker}/postgres:18.1-alpine3.23

# COPY init_db.sh /docker-entrypoint-initdb.d/init_db.sh
# RUN chmod +x /docker-entrypoint-initdb.d/init_db.sh

COPY init_db_gitbucket.sh /docker-entrypoint-initdb.d/init_db_gitbucket.sh
RUN chmod +x /docker-entrypoint-initdb.d/init_db_gitbucket.sh
