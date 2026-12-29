<?php
/** Plugin Name: Vercel and TiDB settings */
require_once WP_PLUGIN_DIR . '/tidb-compatibility/tidb-compatibility.php';
// The function filesystem is not durable. Hide media uploads rather than accepting and losing files.
add_filter('user_has_cap', static function (array $caps): array {
    $caps['upload_files'] = false;
    return $caps;
});
// SnapDeploy's shared domain allows 100 requests/minute per IP and then blocks for 10 minutes.
// Keep admin screens light: classic editor, no command palette, no media library, few TinyMCE plugins.
add_filter('use_block_editor_for_post', '__return_false', 100);
remove_action('admin_enqueue_scripts', 'wp_enqueue_command_palette_assets');
remove_action('admin_enqueue_scripts', 'wp_auth_check_load');
add_action('admin_bar_menu', static function (): void {
    remove_action('admin_bar_menu', 'wp_admin_bar_command_palette_menu', 55);
}, 1);
add_action('admin_init', static function (): void {
    remove_action('admin_print_scripts', 'print_emoji_detection_script');
});
add_action('init', static function (): void {
    remove_post_type_support('post', 'thumbnail');
    remove_post_type_support('page', 'thumbnail');
}, 100);
add_filter('wp_editor_settings', static function (array $settings): array {
    $settings['media_buttons'] = false;
    $settings['drag_drop_upload'] = false;
    return $settings;
});
add_filter('tiny_mce_plugins', static function (): array {
    return ['lists', 'paste', 'wordpress', 'wpautoresize', 'wplink'];
});
