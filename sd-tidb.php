<?php
/** Plugin Name: Vercel and TiDB settings */
require_once WP_PLUGIN_DIR . '/tidb-compatibility/tidb-compatibility.php';
// The function filesystem is not durable. Hide media uploads rather than accepting and losing files.
add_filter('user_has_cap', static function (array $caps): array {
    $caps['upload_files'] = false;
    return $caps;
});
