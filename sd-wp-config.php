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
