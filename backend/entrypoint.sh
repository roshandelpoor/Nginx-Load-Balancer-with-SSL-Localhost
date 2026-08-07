#!/bin/sh

if [ ! -f .env ]; then
    cp .env.example .env
    php artisan key:generate --force
fi

if [ -n "$BACKEND_ID" ]; then
    sed -i "s/^BACKEND_ID=.*/BACKEND_ID=$BACKEND_ID/" .env
fi

mkdir -p storage/framework/cache/data storage/framework/sessions storage/framework/views storage/logs bootstrap/cache
chown -R www-data:www-data storage bootstrap/cache
chmod -R 775 storage bootstrap/cache

exec "$@"
