# WordPress for SnapDeploy. Same setup as Dockerfile.vercel, split into sd-* files to stay under 3,000 bytes.
FROM dunglas/frankenphp:1-php8.4-alpine
RUN apk add --no-cache ca-certificates curl unzip && install-php-extensions mysqli gd intl zip exif
ENV PORT=80 XDG_CONFIG_HOME=/tmp/caddy-config XDG_DATA_HOME=/tmp/caddy-data
EXPOSE 80
WORKDIR /app
COPY sd-build.sh /opt/wp-deploy/build.sh
RUN sh /opt/wp-deploy/build.sh
COPY sd-Caddyfile /etc/caddy/Caddyfile
COPY sd-wp-config.php /app/wp-config.php
COPY sd-tidb.php /app/wp-content/mu-plugins/vercel-tidb.php
COPY sd-enable-tls.php /opt/wp-deploy/enable-tls.php
COPY sd-install.php /opt/wp-deploy/install.php
RUN php /opt/wp-deploy/enable-tls.php && rm /opt/wp-deploy/enable-tls.php /opt/wp-deploy/build.sh && \
    php -l /app/wp-config.php && php -l /app/wp-includes/class-wpdb.php && \
    php -l /app/wp-content/mu-plugins/vercel-tidb.php && php -l /opt/wp-deploy/install.php
CMD ["sh", "-ec", "if [ -n \"${WP_SETUP_ADMIN_PASSWORD:-}\" ]; then php /opt/wp-deploy/install.php; unset WP_SETUP_ADMIN_PASSWORD WP_SETUP_ADMIN_EMAIL; fi; exec frankenphp run --config /etc/caddy/Caddyfile"]
