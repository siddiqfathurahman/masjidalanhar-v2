#!/bin/bash
set -e

cd /var/www/html

# Ensure storage directories exist
mkdir -p \
    storage/framework/cache/data \
    storage/framework/sessions \
    storage/framework/views \
    storage/logs \
    storage/app/public \
    bootstrap/cache

# Fix Windows junction / broken symlink on public/storage
if [ -L "public/storage" ] && [ ! -e "public/storage" ]; then
    rm -f public/storage
fi

if [ ! -e "public/storage" ] && [ -f "artisan" ]; then
    php artisan storage:link --relative 2>/dev/null || php artisan storage:link 2>/dev/null || true
fi

# Install composer dependencies if vendor is missing (dev bind-mount)
if [ ! -f "vendor/autoload.php" ] && [ -f "composer.json" ]; then
    echo "[entrypoint] vendor/autoload.php not found, running composer install..."
    composer install --no-interaction --prefer-dist
fi

# Wait for MySQL if DB_HOST is set and we are running app/queue/reverb
if [ -n "$DB_HOST" ] && [ "$DB_CONNECTION" = "mysql" ]; then
    echo "[entrypoint] Waiting for MySQL at ${DB_HOST}:${DB_PORT:-3306}..."
    max_tries=30
    count=0
    until php -r "try { new PDO('mysql:host=' . getenv('DB_HOST') . ';port=' . (getenv('DB_PORT') ?: 3306), getenv('DB_USERNAME'), getenv('DB_PASSWORD')); exit(0); } catch (Exception \$e) { exit(1); }" >/dev/null 2>&1; do
        count=$((count + 1))
        if [ "$count" -ge "$max_tries" ]; then
            echo "[entrypoint] MySQL not ready after ${max_tries} attempts, continuing anyway..."
            break
        fi
        sleep 2
    done
fi

exec "$@"
