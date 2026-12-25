#!/usr/bin/env bash
set -euo pipefail

# Install two `wphx build` plugins, typed-news and typed-shop, on one
# WordPress 7.0 site. Each compiles server HXX from its markup package
# through reflaxe.php and registers TitleBadge.decorate on `the_title`; both
# also compile the same shared.Html helper class. Prove that both activate
# and load together, that WordPress's apply_filters and get_the_title render
# each plugin's markup with hostile input escaped in text and attribute
# positions, and that the markup classes, called directly as public PHP,
# neutralize hostile URLs. The expected HTML below is written by hand from
# the documented behavior of esc_html, esc_attr, and esc_url, never copied
# from this implementation's output.
#
# usage: test-plugin-markup-wordpress.sh <typed-news-plugin-dir> <typed-shop-plugin-dir>

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
compose_file="${repository_root}/docker/wordpress/compose.yml"
project_name="wordpresshx-plugin-markup-$$"
if (( $# != 2 )); then
  echo "usage: $0 <typed-news-plugin-dir> <typed-shop-plugin-dir>" >&2
  exit 2
fi
slugs=(typed-news typed-shop)
plugin_dirs=()
for index in 0 1; do
  plugin_dir="${@:index+1:1}"
  if [[ ! -d "${plugin_dir}" ]] || [[ -L "${plugin_dir}" ]] || [[ ! -f "${plugin_dir}/${slugs[index]}.php" ]]; then
    echo "generated plugin must be a real directory with ${slugs[index]}.php: ${plugin_dir}" >&2
    exit 2
  fi
  plugin_dirs+=("$(cd "${plugin_dir}" && pwd -P)")
done
for command_name in docker python3; do
  command -v "${command_name}" >/dev/null 2>&1 || {
    echo "plugin markup WordPress gate requires ${command_name}" >&2
    exit 1
  }
done
docker info >/dev/null
docker compose version >/dev/null

wordpress_service="wordpress-mariadb"
compose=(
  docker compose
  --project-name "${project_name}"
  --file "${compose_file}"
  --profile mariadb
)
cleanup() {
  "${compose[@]}" down --volumes --remove-orphans >&2
}

php_options=(-d error_reporting=-1 -d display_errors=1)
# PHP CLI prints fatal errors to stdout, so show the output when a request fails.
wordpress_php() {
  local output status
  output="$("${compose[@]}" exec --no-TTY "${wordpress_service}" \
    php "${php_options[@]}" /opt/wordpresshx/plugin-markup-wordpress.php "$@")" && status=0 || status=$?
  if (( status != 0 )); then
    echo "plugin-markup-wordpress.php $* exited ${status}: ${output}" >&2
    return "${status}"
  fi
  printf '%s' "${output}"
}
trap cleanup EXIT

python3 "${repository_root}/scripts/docker/check-image-lock.py" >&2
"${compose[@]}" down --volumes --remove-orphans >&2
bash "${repository_root}/scripts/ci/fetch.sh" "${compose[@]}" pull mariadb "${wordpress_service}" >&2
python3 "${repository_root}/scripts/wordpress/verify-distribution.py" >&2
python3 "${repository_root}/scripts/wordpress/start-containers.py" "${compose[@]}" up --detach --wait --wait-timeout 180 mariadb "${wordpress_service}" >&2

# shellcheck source=scripts/wordpress/wait-for-wordpress.sh
source "${repository_root}/scripts/wordpress/wait-for-wordpress.sh"
wait_for_wordpress 120 "${compose[@]}" exec --no-TTY "${wordpress_service}"

install_json="$("${compose[@]}" exec --no-TTY "${wordpress_service}" php /opt/wordpresshx/install.php)"
"${compose[@]}" cp "${repository_root}/scripts/scaffold/plugin-markup-wordpress.php" \
  "${wordpress_service}:/opt/wordpresshx/plugin-markup-wordpress.php" >&2
activations=()
for index in 0 1; do
  "${compose[@]}" cp "${plugin_dirs[index]}" "${wordpress_service}:/var/www/html/wp-content/plugins/${slugs[index]}" >&2
  activations+=("$(wordpress_php activate "${slugs[index]}")")
done
# Render after both plugins are active, so the request loads both, as on a real site.
render_json="$(wordpress_php render)"
# Since PHP 8.0 a disabled function is not defined at all, as without the extension.
php_options+=(-d disable_functions=mb_convert_case)
refused_json="$(wordpress_php without-mbstring)"

python3 - "${install_json}" "${activations[0]}" "${activations[1]}" "${render_json}" "${refused_json}" <<'PY'
import json
import sys

install = json.loads(sys.argv[1])
activations = [json.loads(value) for value in sys.argv[2:4]]
render = json.loads(sys.argv[4])
refused = json.loads(sys.argv[5])

if install != {"freshInstall": True, "installed": True, "seed": "sdk-090"}:
    raise SystemExit(f"unexpected clean install: {install!r}")
for activation in activations:
    if activation != {"activationOutputBytes": 0, "pluginActive": True}:
        raise SystemExit(f"generated plugin activation failed: {activation!r}")
if render.pop("wordpressVersion") != "7.0":
    raise SystemExit(f"unexpected WordPress version: {render!r}")
post_id = render.pop("postId")
if not isinstance(post_id, int) or post_id < 1:
    raise SystemExit(f"unexpected stored post: {post_id!r}")

HOSTILE_TEXT = '<script>alert("x")</script> & \'q\' café 🚀'
HOSTILE_ATTRIBUTE = 'x" onmouseover="alert(1)'
# esc_html and esc_attr write & < > " ' as &amp; &lt; &gt; &quot; &#039;
# and leave other characters.
ESCAPED_TEXT = "&lt;script&gt;alert(&quot;x&quot;)&lt;/script&gt; &amp; &#039;q&#039; café 🚀"
ESCAPED_ATTRIBUTE = "x&quot; onmouseover=&quot;alert(1)"


def badge(escaped: str, characters: int, post: int, following: int) -> str:
    """TitleBadge.decorate, as written in the fixture, with already-escaped parts.

    The title is element text (esc_html) and the data-title attribute
    (esc_attr); data-length is shared.Html.characters, the title's length in
    Unicode characters (Python's len counts the same code points, so the
    multibyte é and 🚀 count once each); the post ID is Int text, and
    following is shared.Html.next, the Int after it.
    """
    return (
        f'<span class="typed-title" data-title="{escaped}" data-length="{characters}">'
        f"{escaped} <small>#{post} {following}</small></span>"
    )


def card(heading: str, label: str, href: str) -> str:
    """TitleBadge.card with already-escaped parts."""
    return f'<article class="typed-card" aria-label="{label}"><h2>{heading}</h2><a href="{href}">Read more</a></article>'


cards = {
    "hostile": card(ESCAPED_TEXT, ESCAPED_ATTRIBUTE, "/news/7"),
    # esc_url: a scheme outside wp_allowed_protocols() yields an empty URL.
    "urlJavascript": card("Title", "Label", ""),
    # esc_url drops " < > (not URL characters), then prefixes http:// to a
    # value with no scheme that does not start with / # or ?.
    "urlAttributeBreakout": card("Title", "Label", "http://scriptalert(1)/script"),
    # esc_url keeps an allowed URL and writes & as &#038; for display.
    "urlSafeAbsolute": card("Title", "Label", "https://example.test/news/7?mode=edit&#038;from=hxx"),
}
expected = {
    "active": {"news": True, "shop": True},
    # has_filter returns the priority of the registered native callback.
    "callbacks": {"news": 10, "shop": 10},
    "sharedHelpers": True,
    # The probe removes WordPress's own title formatting for these two calls,
    # so each callback receives the hostile title unchanged.
    "newsOnly": badge(ESCAPED_TEXT, len(HOSTILE_TEXT), 42, 43),
    # The largest 32-bit Int: Haxe's addition wraps to the smallest.
    "shopOnly": badge(ESCAPED_ATTRIBUTE, len(HOSTILE_ATTRIBUTE), 2147483647, -2147483648),
    # get_the_title runs WordPress's own wptexturize, convert_chars, and trim
    # first. wptexturize leaves the <script> element's text alone and writes a
    # bare & as &#038;; the callback receives that, and esc_html and esc_attr
    # keep the existing character reference.
    "storedTitle": badge(
        "&lt;script&gt;alert(1)&lt;/script&gt; Fish &#038; Chips",
        len("<script>alert(1)</script> Fish &#038; Chips"),
        post_id,
        post_id + 1,
    ),
    "cards": {"news": cards, "shop": cards},
}
if render != expected:
    raise SystemExit(
        "WordPress rendered different markup:\n"
        + json.dumps(render, indent=2, sort_keys=True)
        + "\nexpected:\n"
        + json.dumps(expected, indent=2, sort_keys=True)
    )
# typed-shop's markup calls toUpperCase; typed-news's does not, so it runs.
message = "Typed Shop (typed-shop) cannot run: it needs the PHP mbstring extension."
notices = refused.pop("notices")
if notices.count(message) != 1 or notices.count("notice-error") != 1:
    raise SystemExit(f"unexpected admin notices without mbstring: {notices!r}")
if refused != {"callbacks": {"news": 10, "shop": False}, "refusal": message, "shopActive": False}:
    raise SystemExit(f"unexpected plugins without mbstring: {refused!r}")
print(json.dumps({
    "check": "wordpresshx-plugin-markup-wordpress-v1",
    "plugins": ["typed-news", "typed-shop"],
    "coexistence": "both-active-shared-helper-in-each-namespace",
    "theTitle": "apply_filters-and-get_the_title-escaped",
    "positions": ["text", "attribute", "url"],
    "withoutMbstring": "typed-shop-refused-typed-news-runs",
    "wordpress": "7.0",
    "outcome": "passed",
}, sort_keys=True, separators=(",", ":")))
PY
