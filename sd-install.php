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
