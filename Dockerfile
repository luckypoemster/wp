# syntax=docker/dockerfile:1.7
# Production uses the WordPress.org stable release; the upstream mirror's master stays untouched.
FROM dunglas/frankenphp:1-php8.4-alpine
RUN apk add --no-cache ca-certificates curl unzip && install-php-extensions mysqli gd intl zip exif
ENV PORT=80 XDG_CONFIG_HOME=/tmp/caddy-config XDG_DATA_HOME=/tmp/caddy-data
EXPOSE 80
WORKDIR /app
RUN <<'BUILD'
set -eu
curl -fsSLo /tmp/wordpress.tar.gz https://downloads.wordpress.org/release/wordpress-7.2.tar.gz
printf '%s  %s\n' acacf7a3a824549863e0815ad0f6b2733af8e57483957d44144bf1ba0fa8fc40 /tmp/wordpress.tar.gz | sha256sum -c -
tar -xzf /tmp/wordpress.tar.gz --strip-components=1 -C /app
curl -fsSLo /tmp/tidb.zip https://github.com/pingcap/wordpress-tidb-plugin/releases/download/1.0.3/tidb-compatibility-1.0.3.zip
printf '%s  %s\n' 315850fb41e88a81f74c59c3607d8b9689336d5845d1225bf023269e75639178 /tmp/tidb.zip | sha256sum -c -
unzip -q /tmp/tidb.zip -d /app/wp-content/plugins
mkdir -p /app/wp-content/mu-plugins /opt/wp-deploy
rm /tmp/wordpress.tar.gz /tmp/tidb.zip
cp "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"
printf '%s\n' 'display_errors=Off' 'expose_php=Off' 'log_errors=On' 'upload_tmp_dir=/tmp' > "$PHP_INI_DIR/conf.d/99-wp-production.ini"
BUILD
COPY <<'CADDY' /etc/caddy/Caddyfile
{
    auto_https off
    admin off
    persist_config off
    frankenphp
}
:{$PORT:80} {
    root * /app
    encode gzip
    header {
        X-Content-Type-Options nosniff
        Referrer-Policy strict-origin-when-cross-origin
        -Server
    }
    respond /healthz "OK" 200
    @blocked path /wp-admin/install.php* /wp-admin/setup-config.php* /wp-config.php* /wp-config-sample.php* /xmlrpc.php* /readme.html /license.txt /.git/* /.htaccess
    respond @blocked 404
    php_server
}
CADDY
COPY <<'WPCONFIG' /app/wp-config.php
<?php
function vercel_wp_setting(string $name): string {
    $value = getenv($name);
    if ($value === false || $value === '') {
        http_response_code(503);
        exit('WordPress configuration is not ready.');
    }
    return $value;
}
$host = getenv('WP_SITE_HOST') ?: vercel_wp_setting('VERCEL_PROJECT_PRODUCTION_URL');
if (!filter_var($host, FILTER_VALIDATE_DOMAIN, FILTER_FLAG_HOSTNAME)) {
    http_response_code(503);
    exit('WordPress configuration is not ready.');
}
$_SERVER['HTTPS'] = 'on';
$_SERVER['SERVER_PORT'] = 443;
$_SERVER['HTTP_HOST'] = $host;
$_SERVER['REQUEST_URI'] ??= '/';
define('WP_HOME', 'https://' . $host);
define('WP_SITEURL', WP_HOME);
define('FORCE_SSL_ADMIN', true);
define('DB_NAME', vercel_wp_setting('WP_DB_NAME'));
define('DB_USER', vercel_wp_setting('WP_DB_USER'));
$dbSecret = vercel_wp_setting('WP_DB_PASSWORD');
define('DB_PASSWORD', $dbSecret);
define('DB_HOST', vercel_wp_setting('WP_DB_HOST'));
define('DB_CHARSET', 'utf8mb4');
// TiDB supports 0900_ai_ci but not the unicode_520_ci alias that WordPress would otherwise infer.
define('DB_COLLATE', 'utf8mb4_0900_ai_ci');
define('MYSQL_CLIENT_FLAGS', MYSQLI_CLIENT_SSL | MYSQLI_CLIENT_SSL_VERIFY_SERVER_CERT);
// Signing keys are stable across instances, independent per purpose, and derived from a dedicated high-entropy runtime secret.
$authSecret = vercel_wp_setting('WP_AUTH_SECRET');
foreach (['AUTH_KEY','SECURE_AUTH_KEY','LOGGED_IN_KEY','NONCE_KEY','AUTH_SALT','SECURE_AUTH_SALT','LOGGED_IN_SALT','NONCE_SALT'] as $label) {
    define($label, hash_hmac('sha256', $label, $authSecret));
}
unset($authSecret, $dbSecret);
$table_prefix = 'wp_';
define('WP_DEBUG', false);
define('DISALLOW_FILE_MODS', true);
define('AUTOMATIC_UPDATER_DISABLED', true);
if (!defined('ABSPATH')) define('ABSPATH', __DIR__ . '/');
require_once ABSPATH . 'wp-settings.php';
WPCONFIG
COPY <<'MUPLUGIN' /app/wp-content/mu-plugins/vercel-tidb.php
<?php
/** Plugin Name: Vercel and TiDB settings */
require_once WP_PLUGIN_DIR . '/tidb-compatibility/tidb-compatibility.php';
// The function filesystem is not durable. Hide media uploads rather than accepting and losing files.
add_filter('user_has_cap', static function (array $caps): array {
    $caps['upload_files'] = false;
    return $caps;
});
MUPLUGIN
COPY <<'TLSPATCH' /opt/wp-deploy/enable-tls.php
<?php
$file = '/app/wp-includes/class-wpdb.php';
$source = file_get_contents($file);
$point = '$this->dbh = mysqli_init();';
if (substr_count($source, $point) !== 1) exit(1);
$patch = <<<'PATCH'
$this->dbh = mysqli_init();
		if ( ! mysqli_options( $this->dbh, MYSQLI_OPT_CONNECT_TIMEOUT, 5 ) ||
			! mysqli_ssl_set( $this->dbh, null, null, '/etc/ssl/certs/ca-certificates.crt', null, null ) ) {
			$this->dbh = null;
			if ( $allow_bail ) {
				wp_die( 'Database TLS configuration failed.', 'Database error', array( 'response' => 503 ) );
			}
			return false;
		}
PATCH;
if (file_put_contents($file, str_replace($point, $patch, $source)) === false) exit(1);
TLSPATCH
COPY <<'INSTALL' /opt/wp-deploy/install.php
<?php
// Not placed in the web root. Runs only during cold start while setup credentials are configured.
if (PHP_SAPI !== 'cli' || !getenv('WP_SETUP_ADMIN_PASSWORD')) exit(0);
define('WP_INSTALLING', true);
require '/app/wp-load.php';
require_once ABSPATH . 'wp-admin/includes/upgrade.php';
if (!isset($wpdb) || !$wpdb->ready) exit(1);
$lock = 'wp-first-install-'.substr(hash('sha256', DB_NAME), 0, 32);
if ('1' !== (string) $wpdb->get_var($wpdb->prepare('SELECT GET_LOCK(%s, 20)', $lock))) {
    fwrite(STDERR, "WordPress initialization could not get its database lock.\n");
    exit(1);
}
try {
    $login = 'brightmann';
    $email = filter_var(getenv('WP_SETUP_ADMIN_EMAIL') ?: '', FILTER_VALIDATE_EMAIL);
    if (!$email) exit(1);
    if (!is_blog_installed()) {
        add_filter('pre_wp_mail', '__return_false');
        $installed = wp_install('WordPress', $login, $email, true, '', getenv('WP_SETUP_ADMIN_PASSWORD'));
        if (empty($installed['user_id'])) exit(1);
        update_option('default_comment_status', 'closed');
        update_option('default_ping_status', 'closed');
        update_option('users_can_register', 0);
        update_option('permalink_structure', '/%postname%/');
    }
    $admin = get_user_by('login', $login);
    if (!$admin || !in_array('administrator', $admin->roles, true)) exit(1);
} finally {
    $wpdb->get_var($wpdb->prepare('SELECT RELEASE_LOCK(%s)', $lock));
}
INSTALL
RUN php /opt/wp-deploy/enable-tls.php && rm /opt/wp-deploy/enable-tls.php && \
    php -l /app/wp-config.php && php -l /app/wp-includes/class-wpdb.php && \
    php -l /app/wp-content/mu-plugins/vercel-tidb.php && php -l /opt/wp-deploy/install.php
CMD ["sh", "-ec", "if [ -n \"${WP_SETUP_ADMIN_PASSWORD:-}\" ]; then php /opt/wp-deploy/install.php; unset WP_SETUP_ADMIN_PASSWORD WP_SETUP_ADMIN_EMAIL; fi; exec frankenphp run --config /etc/caddy/Caddyfile"]
