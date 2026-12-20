# ==============================================================================
# Stage 1: Base PHP-FPM 8.3 with required extensions
# ==============================================================================
FROM php:8.3-fpm-alpine AS base

WORKDIR /var/www/html

# Install system dependencies
RUN apk add --no-cache \
    bash \
    curl \
    git \
    unzip \
    libpng-dev \
    libjpeg-turbo-dev \
    freetype-dev \
    libzip-dev \
    icu-dev \
    oniguruma-dev \
    libxml2-dev \
    mysql-client \
    supervisor \
    shadow

# Install PHP extensions using mlocati/php-extension-installer
COPY --from=mlocati/php-extension-installer:2 /usr/bin/install-php-extensions /usr/bin/
RUN install-php-extensions \
    pdo_mysql \
    mbstring \
    exif \
    pcntl \
    bcmath \
    gd \
    zip \
    intl \
    opcache \
    redis

# Install Composer
COPY --from=composer:2 /usr/bin/composer /usr/bin/composer

# Copy PHP configuration
COPY docker/php/php.ini /usr/local/etc/php/conf.d/99-custom.ini

# ==============================================================================
# Stage 2: Development image
# ==============================================================================
FROM base AS dev

ARG UID=1000
ARG GID=1000

RUN apk add --no-cache nodejs npm

RUN usermod -u ${UID} www-data && groupmod -g ${GID} www-data || true

COPY docker/entrypoint.sh /usr/local/bin/entrypoint.sh
RUN sed -i 's/\r$//' /usr/local/bin/entrypoint.sh && chmod +x /usr/local/bin/entrypoint.sh

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["php-fpm"]

# ==============================================================================
# Stage 3: Frontend asset builder (Production)
# ==============================================================================
FROM node:22-alpine AS node-builder

WORKDIR /app

COPY package.json package-lock.json ./
RUN npm ci

COPY resources ./resources
COPY public ./public
COPY vite.config.js ./
RUN npm run build

# ==============================================================================
# Stage 4: Production PHP-FPM image
# ==============================================================================
FROM base AS prod

COPY docker/php/opcache-prod.ini /usr/local/etc/php/conf.d/99-opcache-prod.ini

# Install Composer dependencies first (better layer caching)
COPY composer.json composer.lock ./
RUN composer install --no-dev --no-scripts --no-autoloader --prefer-dist --no-interaction

# Copy application source
COPY . .

# Copy built frontend assets from node-builder
COPY --from=node-builder /app/public/build ./public/build

# Finish composer autoload & discovery (disable reverb broadcaster during build when .env is absent)
RUN BROADCAST_DRIVER=null BROADCAST_CONNECTION=null composer dump-autoload --optimize --no-interaction

# Ensure writable directories
RUN mkdir -p storage/framework/cache/data \
    storage/framework/sessions \
    storage/framework/views \
    storage/logs \
    storage/app/public \
    bootstrap/cache \
    && chown -R www-data:www-data storage bootstrap/cache

COPY docker/entrypoint.sh /usr/local/bin/entrypoint.sh
RUN sed -i 's/\r$//' /usr/local/bin/entrypoint.sh && chmod +x /usr/local/bin/entrypoint.sh

USER www-data

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["php-fpm"]

# ==============================================================================
# Stage 5: Production Nginx image (with baked static assets)
# ==============================================================================
FROM nginx:1.27-alpine AS nginx-prod

WORKDIR /var/www/html

COPY public ./public
COPY --from=node-builder /app/public/build ./public/build
COPY docker/nginx/default.conf /etc/nginx/conf.d/default.conf
