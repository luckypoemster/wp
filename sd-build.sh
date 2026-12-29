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
