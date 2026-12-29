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
