#!/usr/bin/env bash
# Tests wait_for_wordpress without Docker or WordPress.
#
# A stub stands in for the container command. It maps /var/www/html to a
# temporary directory and changes wp-config.php on each call, as the
# WordPress image does while it starts.
set -euo pipefail

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=scripts/wordpress/wait-for-wordpress.sh
source "${repository_root}/scripts/wordpress/wait-for-wordpress.sh"

temporary_root="$(mktemp -d "${TMPDIR:-/tmp}/wordpresshx-wait-for-wordpress.XXXXXX")"
trap 'rm -rf -- "${temporary_root}"' EXIT
web_root="${temporary_root}/html"
mkdir -p "${web_root}/wp-includes"
printf '<?php\n' > "${web_root}/wp-includes/version.php"

partial_config="<?php
define( 'DB_NAME', 'wordpresshx' );
"
complete_config="${partial_config}require_once ABSPATH . 'wp-settings.php';
"

stub_mode=""
stub_calls=0
stub_container() {
	if [[ "$#" -ne 3 || "$1" != "sh" || "$2" != "-c" ]]; then
		echo "stub container received an unexpected command: $*" >&2
		return 2
	fi
	stub_calls=$((stub_calls + 1))
	case "${stub_mode}:${stub_calls}" in
		sequence:1) rm -f -- "${web_root}/wp-config.php" ;;
		sequence:2 | never:*) printf '%s' "${partial_config}" > "${web_root}/wp-config.php" ;;
		sequence:*) printf '%s' "${complete_config}" > "${web_root}/wp-config.php" ;;
		*)
			echo "unknown stub mode: ${stub_mode}" >&2
			return 2
			;;
	esac
	sh -c "${3//\/var\/www\/html/${web_root}}"
}

fail() {
	echo "wait_for_wordpress test failed: $*" >&2
	exit 1
}

stdout_file="${temporary_root}/stdout"
stderr_file="${temporary_root}/stderr"

# Missing config, then partial config, then complete config: ready on the
# third call.
stub_mode="sequence"
stub_calls=0
if ! wait_for_wordpress 30 stub_container > "${stdout_file}" 2> "${stderr_file}"; then
	cat "${stderr_file}" >&2
	fail "a complete wp-config.php was not accepted"
fi
[[ "${stub_calls}" -eq 3 ]] || fail "expected 3 calls before ready, got ${stub_calls}"
[[ ! -s "${stdout_file}" ]] || fail "wrote to stdout"

# The config never completes: time out with the message.
stub_mode="never"
stub_calls=0
if wait_for_wordpress 2 stub_container > "${stdout_file}" 2> "${stderr_file}"; then
	fail "a partial wp-config.php was accepted"
fi
expected_message="WordPress did not finish materializing within 2 seconds: wp-includes/version.php or a complete wp-config.php is missing"
[[ "$(cat "${stderr_file}")" == "${expected_message}" ]] \
	|| fail "unexpected timeout message: $(cat "${stderr_file}")"
[[ "${stub_calls}" -ge 2 ]] || fail "expected at least 2 calls before the timeout, got ${stub_calls}"
[[ ! -s "${stdout_file}" ]] || fail "wrote to stdout"

echo "wait_for_wordpress tests passed"
