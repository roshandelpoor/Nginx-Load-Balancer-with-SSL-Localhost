FROM nginx:alpine

RUN apk add --no-cache openssl certbot

COPY nginx-entrypoint.sh /nginx-entrypoint.sh
RUN chmod +x /nginx-entrypoint.sh

ENTRYPOINT ["/bin/sh", "/nginx-entrypoint.sh"]
