#!/bin/sh

SSL_DIR=/etc/nginx/ssl
ACME_DIR=/var/www/acme

generate_self_signed() {
    echo "Generating self-signed certificate..."
    mkdir -p "$SSL_DIR"
    openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
        -keyout "$SSL_DIR/private.key" \
        -out "$SSL_DIR/certificate.crt" \
        -subj "/CN=${DOMAIN:-localhost}" 2>/dev/null
    echo "Self-signed certificate generated."
}

request_letsencrypt() {
    echo "Requesting Let's Encrypt certificate for $DOMAIN..."
    mkdir -p "$ACME_DIR"
    certbot certonly --webroot \
        -w "$ACME_DIR" \
        -d "$DOMAIN" \
        --email "$LETSENCRYPT_EMAIL" \
        --agree-tos \
        --non-interactive \
        --no-eff-email 2>&1

    if [ -f "/etc/letsencrypt/live/$DOMAIN/fullchain.pem" ]; then
        cp "/etc/letsencrypt/live/$DOMAIN/fullchain.pem" "$SSL_DIR/certificate.crt"
        cp "/etc/letsencrypt/live/$DOMAIN/privkey.pem" "$SSL_DIR/private.key"
        echo "Let's Encrypt certificate installed for $DOMAIN"
        return 0
    else
        echo "Failed to get Let's Encrypt certificate. Falling back to self-signed."
        return 1
    fi
}

renew_letsencrypt() {
    echo "Checking Let's Encrypt certificate renewal for $DOMAIN..."
    certbot renew --webroot -w "$ACME_DIR" --non-interactive 2>&1

    if [ -f "/etc/letsencrypt/live/$DOMAIN/fullchain.pem" ]; then
        cp "/etc/letsencrypt/live/$DOMAIN/fullchain.pem" "$SSL_DIR/certificate.crt"
        cp "/etc/letsencrypt/live/$DOMAIN/privkey.pem" "$SSL_DIR/private.key"
        echo "Let's Encrypt certificate renewed for $DOMAIN"
    fi
}

# Step 1: Ensure certificates exist (self-signed as fallback)
if [ ! -f "$SSL_DIR/certificate.crt" ] || [ ! -f "$SSL_DIR/private.key" ]; then
    generate_self_signed
fi

# Step 2: Start Nginx in background with existing certs
echo "Starting Nginx..."
nginx -g "daemon off;" &
NGINX_PID=$!

# Step 3: If DOMAIN is set, try Let's Encrypt
if [ -n "$DOMAIN" ] && [ -n "$LETSENCRYPT_EMAIL" ]; then
    sleep 3

    if [ ! -f "/etc/letsencrypt/live/$DOMAIN/fullchain.pem" ]; then
        request_letsencrypt
        if [ $? -eq 0 ]; then
            nginx -s reload
        fi
    else
        renew_letsencrypt
        nginx -s reload
    fi
fi

# Step 4: Keep Nginx in foreground
wait $NGINX_PID
