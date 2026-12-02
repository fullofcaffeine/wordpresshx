# shellcheck shell=bash
# Source this file. It defines wait_for_wordpress.
#
# The WordPress image copies the WordPress files into /var/www/html and then
# writes wp-config.php with awk, after the container already counts as
# running. A lane that installs WordPress before both steps finish gets
# non-JSON install output or "Undefined constant WP_CONTENT_DIR".
#
# wait_for_wordpress TIMEOUT_SECONDS COMMAND...
#
# COMMAND... runs a command inside the WordPress container, for example
# `docker compose ... exec --no-TTY wordpress-mysql` or a shell function. The
# function returns when wp-includes/version.php exists and wp-config.php
# contains its last statement, the wp-settings.php require. It returns 1 with
# a message on stderr when that does not happen within TIMEOUT_SECONDS. It
# writes nothing to stdout.
wait_for_wordpress() {
	local timeout_seconds="$1"
	shift
	local deadline=$((SECONDS + timeout_seconds))
	while true; do
		if "$@" sh -c 'test -f /var/www/html/wp-includes/version.php && grep -q "wp-settings.php" /var/www/html/wp-config.php 2>/dev/null' >&2; then
			return 0
		fi
		if ((SECONDS >= deadline)); then
			echo "WordPress did not finish materializing within ${timeout_seconds} seconds: wp-includes/version.php or a complete wp-config.php is missing" >&2
			return 1
		fi
		sleep 1
	done
}
