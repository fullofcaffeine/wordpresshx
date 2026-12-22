# WordPress 7.0 on PHP 7.4, the lowest PHP that WordPress 7.0 and the headers
# of generated plugins accept. There is no official WordPress 7.0 image for
# PHP 7.4, so this takes PHP 7.4.33, Apache and the PHP extensions from the
# last official WordPress image that has them (WordPress 6.1.1) and replaces
# its WordPress files with those of the locked WordPress 7.0 image, which
# scripts/wordpress/verify-distribution.py compares with the official release.
# scripts/docker/check-image-lock.py keeps both references equal to
# docker/images.lock.json. compose.php-floor.yml builds this file.
FROM docker.io/library/wordpress@sha256:9a37e25aa7cb8b01a7a6c9ff0af7b9c0aca1ff78b489dd3756f90142a58d3161 AS wordpress70

FROM docker.io/library/wordpress@sha256:7e46cf3373751b6d62b7a0fc3a7d6686f641a34a2a0eb18947da5375c55fd009
# Every PHP message of the web server and of the command line goes to one file
# that both users can write.
RUN rm -rf /usr/src/wordpress \
	&& install -m 0666 /dev/null /var/log/wordpresshx-php-errors.log \
	&& printf '%s\n' \
		'error_reporting = -1' \
		'log_errors = On' \
		'error_log = /var/log/wordpresshx-php-errors.log' \
		'ignore_repeated_errors = Off' \
		> /usr/local/etc/php/conf.d/zz-wordpresshx-errors.ini
COPY --from=wordpress70 --chown=www-data:www-data /usr/src/wordpress /usr/src/wordpress
