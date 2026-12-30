#!/usr/bin/env bash
set -euo pipefail

# Install `wphx build` plugins, each with one static block, on WordPress 7.0.
# For every plugin, prove that WordPress registered the block from the
# generated block.json with the plugin's editor script editor/editor.js under
# the handle its editor.asset.php names, wphx-<slug>-editor, with the bundle's
# dependencies and version. For the first plugin, also prove that the editor
# saves the block and the public page renders its saved markup.
#
# With --dynamic, install one more plugin, with a dynamic block, a static
# block and two editor entries (an onLoad function and a sidebar), in the same
# site. Prove that WordPress registered both blocks with one shared block
# script, with the plugin's translations, the dynamic one with the generated
# render adapter as its render_callback; that render_block() renders hostile
# attributes escaped and mistyped ones as nothing; that both blocks are
# inserted through the inserter, saved and rendered, while the editor loads
# the block script and the editor extensions script once each; that the front
# end follows attributes inserted and then changed in the editor; and that
# Appearance > Widgets loads the block script but not the editor extensions
# script, whose sidebar needs wp-editor, with no _doing_it_wrong() call in any
# request of the editor checks. The dynamic block's render function also gets
# its block context (given, missing, mistyped, and inside a Query Loop) and
# its inner blocks' markup, compared with a hand-written render.php; its
# stylesheet and each block's view entry load only on pages displaying the
# block, with the shared runtime loaded once; and the editor shows its
# server markup and follows an attribute changed there.
#
# usage: test-plugin-blocks-wordpress.sh <dependencies-json>
#          (<generated-plugin-dir> <slug> <block-name> <version>)...
#          [--dynamic <generated-plugin-dir> <slug> <block-name> <version> <dependencies-json> <view-versions-json>]

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
compose_file="${repository_root}/docker/wordpress/compose.yml"
playwright_image="mcr.microsoft.com/playwright@sha256:6446946a1d9fd62d9ae501312a2d76a43ee688542b21622056a372959b65d63d"
node_modules="${repository_root}/packages/gutenberg/build-tooling/node_modules"
expected_dependencies="${1:-}"
project_name="wordpresshx-plugin-blocks-$$"
shift || true
usage="usage: $0 <dependencies-json> (<generated-plugin-dir> <slug> <block-name> <version>)... [--dynamic <generated-plugin-dir> <slug> <block-name> <version> <dependencies-json> <view-versions-json>]"
plugin_dirs=()
slugs=()
block_names=()
versions=()
dynamic_index=""
dynamic_dependencies="null"
dynamic_view_versions=""
check_plugin() {
  local plugin_dir="$1" slug="$2" block_name="$3" version="$4"
  if [[ ! -d "${plugin_dir}" ]] || [[ -L "${plugin_dir}" ]] || [[ ! -f "${plugin_dir}/${slug}.php" ]]; then
    echo "generated plugin must be a real directory with ${slug}.php: ${plugin_dir}" >&2
    exit 2
  fi
  if [[ ! "${slug}" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]] || [[ ! "${block_name}" =~ ^[a-z][a-z0-9-]*/[a-z][a-z0-9-]*$ ]] || [[ ! "${version}" =~ ^[0-9a-f]{20}$ ]]; then
    echo "invalid slug, block name, or bundle version" >&2
    exit 2
  fi
  plugin_dirs+=("$(cd "${plugin_dir}" && pwd -P)")
  slugs+=("${slug}")
  block_names+=("${block_name}")
  versions+=("${version}")
}
while (( $# > 0 )); do
  if [[ "$1" == "--dynamic" ]]; then
    if (( $# != 7 )) || [[ -n "${dynamic_index}" ]] || (( ${#plugin_dirs[@]} == 0 )); then
      echo "${usage}" >&2
      exit 2
    fi
    dynamic_index="${#plugin_dirs[@]}"
    check_plugin "$2" "$3" "$4" "$5"
    dynamic_dependencies="$6"
    dynamic_view_versions="$7"
    shift 7
    continue
  fi
  if (( $# < 4 )); then
    echo "${usage}" >&2
    exit 2
  fi
  check_plugin "$1" "$2" "$3" "$4"
  shift 4
done
if (( ${#plugin_dirs[@]} == 0 )); then
  echo "${usage}" >&2
  exit 2
fi
if [[ ! -f "${node_modules}/playwright/package.json" ]]; then
  echo "install the Gutenberg build tooling first: bash packages/gutenberg/scripts/install-build-tooling.sh" >&2
  exit 1
fi
for command_name in docker python3; do
  command -v "${command_name}" >/dev/null 2>&1 || {
    echo "plugin block WordPress gate requires ${command_name}" >&2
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
tooling_root="$(mktemp -d "${TMPDIR:-/tmp}/wordpresshx-plugin-blocks-tooling.XXXXXX")"
cleanup() {
  "${compose[@]}" down --volumes --remove-orphans >&2
  rm -rf -- "${tooling_root}" || echo "could not remove ${tooling_root}" >&2
}

# Run the harness inside WordPress. PHP CLI prints fatal errors to stdout, so
# show the captured output when the request fails.
wordpress_php() {
  local output status
  output="$("${compose[@]}" exec --no-TTY "${wordpress_service}" php /opt/wordpresshx/plugin-blocks-wordpress.php "$@")" && status=0 || status=$?
  if (( status != 0 )); then
    echo "plugin-blocks-wordpress.php $* exited ${status}: ${output}" >&2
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
# The hand-written oracle/card block that the dynamic card's wrapper attributes are
# compared with; the dynamic probe below renders it, so it is in place first.
"${compose[@]}" exec --no-TTY "${wordpress_service}" mkdir -p /var/www/html/wp-content/mu-plugins >&2
"${compose[@]}" cp "${repository_root}/scripts/scaffold/block-wrapper-oracle.php" \
  "${wordpress_service}:/var/www/html/wp-content/mu-plugins/block-wrapper-oracle.php" >&2
"${compose[@]}" cp "${repository_root}/scripts/scaffold/block-wrapper-oracle" \
  "${wordpress_service}:/var/www/html/wp-content/mu-plugins/block-wrapper-oracle" >&2
"${compose[@]}" cp "${repository_root}/scripts/scaffold/plugin-blocks-wordpress.php" \
  "${wordpress_service}:/opt/wordpresshx/plugin-blocks-wordpress.php" >&2
records="${tooling_root}/records.tsv"
for index in "${!plugin_dirs[@]}"; do
  "${compose[@]}" cp "${plugin_dirs[index]}" "${wordpress_service}:/var/www/html/wp-content/plugins/${slugs[index]}" >&2
  activation_json="$(wordpress_php activate "${slugs[index]}" "${block_names[index]}")"
  printf 'activation\t%s\t%s\t%s\t%s\n' "${slugs[index]}" "${block_names[index]}" "${versions[index]}" "${activation_json}" >>"${records}"
done
# Probe after every plugin is active, so each request loads all of them, as on a real site.
for index in "${!plugin_dirs[@]}"; do
  mode=probe
  if [[ "${index}" == "${dynamic_index}" ]]; then
    mode=dynamic
  fi
  probe_json="$(wordpress_php "${mode}" "${slugs[index]}" "${block_names[index]}")"
  printf '%s\t%s\t%s\t%s\t%s\n' "${mode}" "${slugs[index]}" "${block_names[index]}" "${versions[index]}" "${probe_json}" >>"${records}"
done

# From here on, record every _doing_it_wrong() call of the browser's requests, and
# open Appearance > Widgets, the block widgets editor, by registering a widget area.
"${compose[@]}" exec --no-TTY "${wordpress_service}" mkdir -p /var/www/html/wp-content/mu-plugins >&2
"${compose[@]}" cp "${repository_root}/scripts/scaffold/widgets-probe-mu-plugin.php" \
  "${wordpress_service}:/var/www/html/wp-content/mu-plugins/widgets-probe-mu-plugin.php" >&2
cp -f "${repository_root}/scripts/scaffold/plugin-blocks-playwright.mjs" "${tooling_root}/plugin-blocks-playwright.mjs"
cp -f "${repository_root}/scripts/scaffold/plugin-dynamic-block-playwright.mjs" "${tooling_root}/plugin-dynamic-block-playwright.mjs"
dynamic_block=""
if [[ -n "${dynamic_index}" ]]; then
  dynamic_block="${block_names[dynamic_index]}"
  # Provide a translation only for the shared script, at the location WordPress
  # uses for plugin language packs. An entry's own catalog cannot supply it.
  catalog="$(python3 -c 'import hashlib; print("typed-cards-de_DE-" + hashlib.md5(b"view/shared.js").hexdigest() + ".json")')"
  cat >"${tooling_root}/${catalog}" <<'JSON'
{"domain":"messages","locale_data":{"messages":{"":{"domain":"messages","lang":"de_DE"},"Reading notes":["Lesenotizen"]}}}
JSON
  "${compose[@]}" exec --no-TTY "${wordpress_service}" mkdir -p /var/www/html/wp-content/languages/plugins >&2
  "${compose[@]}" cp "${tooling_root}/${catalog}" "${wordpress_service}:/var/www/html/wp-content/languages/plugins/${catalog}" >&2
fi
playwright_status=0
# One container runs the static check, then the dynamic one when there is a dynamic block.
docker run --rm --network "${project_name}_default" --ipc=host \
  --mount "type=bind,src=${tooling_root},dst=/tooling" \
  --mount "type=bind,src=${node_modules},dst=/tooling/node_modules,readonly" \
  -w /tooling "${playwright_image}" \
  sh -eu -c '
    node plugin-blocks-playwright.mjs http://wordpress-mariadb "$1" /tooling/editor-evidence.json
    if [ -n "$2" ]; then
      node plugin-dynamic-block-playwright.mjs http://wordpress-mariadb "$2" /tooling/dynamic-editor-evidence.json
    fi
  ' sh "${block_names[0]}" "${dynamic_block}" >&2 \
  || playwright_status=$?
if (( playwright_status != 0 )); then
  echo "the Playwright editor check exited ${playwright_status} (137 means the container was killed)" >&2
  exit 1
fi
# No request of the editor checks, the widgets editor included, called _doing_it_wrong():
# in the widgets editor WordPress loads every block's editor script, and refuses wp-editor
# (wp_check_widget_editor_deps), which the dynamic plugin's sidebar needs.
doing_it_wrong_json="$(wordpress_php doing-it-wrong "${slugs[0]}" "${block_names[0]}")"
if [[ "${doing_it_wrong_json}" != "[]" ]]; then
  echo "WordPress reported _doing_it_wrong() during the editor checks: ${doing_it_wrong_json}" >&2
  exit 1
fi
if [[ -z "${dynamic_index}" ]]; then
  printf 'null\n' >"${tooling_root}/dynamic-editor-evidence.json"
fi

python3 - "${expected_dependencies}" "${install_json}" "${records}" "${tooling_root}/editor-evidence.json" \
  "${dynamic_dependencies}" "${tooling_root}/dynamic-editor-evidence.json" "${dynamic_view_versions}" <<'PY'
import json
import re
import sys
from html.parser import HTMLParser

dependencies_source, install_source, records_path, editor_path, dynamic_dependencies_source, dynamic_editor_path, view_versions_source = sys.argv[1:]


class RootTag(HTMLParser):
    """The first start tag of some markup: its name and its attributes, decoded."""

    def __init__(self, markup: str) -> None:
        super().__init__(convert_charrefs=True)
        self.root: tuple[str, dict[str, str | None]] | None = None
        self.feed(markup)

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        if self.root is None:
            self.root = (tag, dict(attrs))


def compared_root(markup: str, generated_class: str) -> tuple[str, dict[str, str | None], str]:
    """The root tag with the generated class named for the card, and the markup after the root's start tag."""
    root = RootTag(markup).root
    if root is None:
        raise SystemExit(f"no root element in {markup!r}")
    tag, attributes = root
    if attributes.get("class") is not None:
        attributes["class"] = " ".join(
            "wp-block-typed-cards-card" if token == generated_class else token for token in str(attributes["class"]).split(" ")
        )
    return tag, attributes, markup[markup.index(">") + 1 :]
install = json.loads(install_source)
with open(editor_path, encoding="utf-8") as handle:
    editor = json.load(handle)
with open(dynamic_editor_path, encoding="utf-8") as handle:
    dynamic_editor = json.load(handle)


def check_dynamic(slug: str, block_name: str, version: str, document: dict[str, object]) -> dict[str, object]:
    """The dynamic block's registration and render_block() results, against hand-written expectations."""
    if document.get("wordpressVersion") != "7.0" or document.get("pluginActive") is not True:
        raise SystemExit(f"unexpected WordPress runtime for {slug}: {document!r}")
    # The asset file names the handle, so WordPress registers the plugin's one editor script once
    # for both blocks (register_block_script_handle in wp-includes/blocks.php).
    handle = f"wphx-{slug}-editor"
    expected_block = {
        # WordPress keeps the block.json schema; the render adapter is the generated PrivateBridge method.
        "attributes": {
            "count": {"default": 3, "type": "integer"},
            "highlighted": {"default": False, "type": "boolean"},
            "title": {"default": "Untitled", "type": "string"},
        },
        "category": "widgets",
        "editorScriptHandles": [handle],
        "isDynamic": True,
        "renderCallback": "Typed\\Cards\\PrivateBridge::renderCard",
        "title": "Typed card",
        # block.json's usesContext, from the fields of the card's context class.
        "usesContext": ["postId", "postType", "queryId"],
    }
    if document.get("block") != expected_block:
        raise SystemExit(f"WordPress registered a different {block_name}: {document.get('block')!r}")
    # block.json registers the block script (in the header: WordPress passes no arguments),
    # with the plugin's translations, because block.json names the text domain and the
    # card's edit view uses __ (wp-i18n). The editor extensions script is separate.
    expected_script = {
        "deps": json.loads(dynamic_dependencies_source),
        "footer": False,
        "src": f"http://wordpress-mariadb/wp-content/plugins/{slug}/editor/editor.js",
        "textdomain": slug,
        "ver": version,
    }
    if document.get("scripts") != {handle: expected_script}:
        raise SystemExit(f"WordPress registered a different editor script for {block_name}: {document.get('scripts')!r}")
    expected_plugin_blocks = {
        block_name: {"editorScriptHandles": [handle], "isDynamic": True},
        f"{slug}/note": {"editorScriptHandles": [handle], "isDynamic": False},
    }
    if document.get("pluginBlocks") != expected_plugin_blocks:
        raise SystemExit(f"WordPress registered other blocks for {slug}: {document.get('pluginBlocks')!r}")
    # The two blocks share only the runtime. Each declares its own entry after it.
    versions_by_view = json.loads(view_versions_source)
    if set(versions_by_view) != {"shared", "block-card", "block-note"} or not all(
        re.fullmatch("[0-9a-f]{20}", value) for value in versions_by_view.values()
    ):
        raise SystemExit(f"Invalid view script versions: {versions_by_view!r}")
    style_handle = f"{slug}-card-style"
    handles = {part: f"wphx-{slug}-view--{part}" for part in versions_by_view}
    expected_assets = {
        block_name: {"styleHandles": [style_handle], "viewScriptHandles": [handles["shared"], handles["block-card"]]},
        f"{slug}/note": {"styleHandles": [], "viewScriptHandles": [handles["shared"], handles["block-note"]]},
    }
    if document.get("assets") != expected_assets:
        raise SystemExit(f"WordPress registered other front-end assets for {slug}: {document.get('assets')!r}")
    # The stylesheet has no version. WordPress defers each of the three scripts
    # and takes its version and dependencies from the adjacent asset file.
    expected_registrations = {
        "styles": {
            style_handle: {"deps": [], "src": f"http://wordpress-mariadb/wp-content/plugins/{slug}/blocks/card/style.css", "ver": False}
        },
        "scripts": {
            handles[part]: {
                "deps": ["wp-i18n"],
                "src": f"http://wordpress-mariadb/wp-content/plugins/{slug}/view/{part}.js",
                "strategy": "defer",
                "ver": version_of_part,
            }
            for part, version_of_part in versions_by_view.items()
        },
    }
    if document.get("assetRegistrations") != expected_registrations:
        raise SystemExit(f"WordPress registered the front-end assets differently: {document.get('assetRegistrations')!r}")

    def card(
        title: str, count: int, highlighted: bool, post_type: str = "", post_id: int = 0, query_id: int = 0, content: str = ""
    ) -> str:
        """CardView.render, as written in the fixture, with an already-escaped title, and the root's
        class merged with the generated class wp-block-typed-cards-card, as get_block_wrapper_attributes()
        merges a render.php's class with the supports of a block that sets none. Without context, the
        context values are CardContext's defaults: an empty post type, post 0 and query 0."""
        featured = "<strong>Featured</strong>" if highlighted else ""
        return (
            f'<section class="typed-card wp-block-typed-cards-card" data-title="{title}" data-post-type="{post_type}"><h2>{title}</h2>'
            f'<p>{count} items</p>{featured}<p class="typed-card__context">Post {post_id} in query {query_id}</p>{content}</section>'
        )

    adapter = "Typed\\Cards\\PrivateBridge::renderCard"
    expected_renders = {
        # A missing attribute takes its block.json default.
        "defaults": {"html": card("Untitled", 3, False), "doingItWrong": []},
        # esc_html and esc_attr write & < > " ' as &amp; &lt; &gt; &quot; &#039;.
        "hostile": {
            "html": card("&lt;img src=x onerror=alert(1)&gt; &quot;Tom&quot; &amp; &#039;Jerry&#039;", 2, True),
            "doingItWrong": [],
        },
        # WP_Block_Type::prepare_attributes_for_render() replaces values that fail
        # the attribute schema (an array for a string, text for an integer, null
        # for a boolean) with their defaults before the callback runs.
        "schemaInvalid": {"html": card("Untitled", 3, False), "doingItWrong": []},
        # The schema accepts "5" for an integer, "true" for a boolean, and 2.0 or
        # 4294967301 for an integer, but none is the declared type (Haxe's Int
        # is 32-bit): the adapter renders nothing and reports the call.
        "numericString": {"html": "", "doingItWrong": [adapter]},
        "booleanString": {"html": "", "doingItWrong": [adapter]},
        "floatCount": {"html": "", "doingItWrong": [adapter]},
        "wideCount": {"html": "", "doingItWrong": [adapter]},
        "directNonArray": {"html": "", "doingItWrong": [adapter]},
        # A caller other than WordPress passed inner content that is not a string.
        "directContentNotString": {"html": "", "doingItWrong": [adapter]},
        # The context values that usesContext lists, from the WP_Block.
        "contextGiven": {"html": card("Context", 3, False, "page", 42, 7), "doingItWrong": []},
        # A null context value is missing, as a null attribute is: the default.
        "contextNull": {"html": card("Context", 3, False), "doingItWrong": []},
        # The values are not the declared PHP types (a numeric string, an integer beyond Haxe's
        # 32-bit Int, an array): the adapter renders nothing and reports the call.
        "contextNumericString": {"html": "", "doingItWrong": [adapter]},
        "contextWide": {"html": "", "doingItWrong": [adapter]},
        "contextArray": {"html": "", "doingItWrong": [adapter]},
        # Inner blocks: their markup as WordPress rendered it, inside the card's root, not escaped. WordPress 7.0
        # adds the class wp-block-paragraph when it renders a paragraph (block_core_paragraph_add_class, on
        # render_block_core/paragraph in wp-includes/blocks/paragraph.php).
        "innerParagraph": {
            "html": card("Outer", 3, False, content='<p class="wp-block-paragraph">Inner <em>text</em> &amp; more</p>'),
            "doingItWrong": [],
        },
        "nestedCard": {"html": card("Outer", 3, False, content=card("Inner", 1, False)), "doingItWrong": []},
        # Markup.empty(): nothing, not even a wrapper element, and no report.
        "emptyTitle": {"html": "", "doingItWrong": []},
        # Called outside WP_Block::render(), where core renders no block: the render function's
        # markup as it wrote it, without wrapper attributes, and no warning (below).
        "directOutsideRender": {
            "html": '<section class="typed-card" data-title="Direct" data-post-type=""><h2>Direct</h2><p>2 items</p>'
            '<p class="typed-card__context">Post 0 in query 0</p></section>',
            "doingItWrong": [],
        },
    }
    if document.get("directOutsideRenderWarnings") != []:
        raise SystemExit(f"the direct call warned: {document.get('directOutsideRenderWarnings')!r}")
    renders = dict(document.get("renders") or {})
    supports = renders.pop("supports", None)
    hostile_supports = renders.pop("hostileSupports", None)
    # The two identical "Listed" attributes must resolve to the two post titles through Posts.find
    # in the private loader. The card beside the Post Template keeps its own title.
    # The Query Loop, through WordPress's own core/query and core/post-template render functions: the
    # Post Template gives each card of its items that item's post (render_block_context, in
    # wp-includes/blocks/post-template.php) and nothing of the Query Loop's context, and the Query Loop
    # gives the card beside the Post Template its queryId (its block.json providesContext). Without a
    # current post, the card beside gets no post. Only the cards are compared, not core's markup around them.
    query_loop = renders.pop("queryLoop", None)
    probe_posts = document.get("probePosts")
    if not isinstance(query_loop, dict) or query_loop.get("doingItWrong") != [] or not isinstance(probe_posts, list) or len(probe_posts) != 2:
        raise SystemExit(f"no Query Loop render: {query_loop!r} {probe_posts!r}")
    loop_cards = re.findall(r'<section class="typed-card[^"]*"[^>]*>.*?</section>', str(query_loop["html"]))
    expected_loop_cards = [
        card("Context probe A", 3, False, "post", int(probe_posts[0])),
        card("Context probe B", 3, False, "post", int(probe_posts[1])),
        card("Beside", 3, False, "", 0, 7),
    ]
    if loop_cards != expected_loop_cards:
        raise SystemExit(f"the Query Loop rendered other cards:\n{loop_cards!r}\nexpected:\n{expected_loop_cards!r}\nin {query_loop['html']}")
    # The supports case against the oracle: the same root attributes as core's own render.php
    # gives a block with the same block.json, apart from the generated class's name, and the
    # same markup inside. Core decides what applies: the facts below are what WordPress 7.0's
    # block supports write (align, custom-classname, generated-classname, colors, spacing).
    oracle = document.get("oracle")
    if not isinstance(oracle, dict) or not isinstance(supports, dict) or supports.get("doingItWrong") != []:
        raise SystemExit(f"no oracle or supports render: {oracle!r} {supports!r}")
    if not isinstance(hostile_supports, dict) or hostile_supports.get("doingItWrong") != []:
        raise SystemExit(f"no hostile supports render: {hostile_supports!r}")
    special = {"supports": supports["html"], "hostileSupports": hostile_supports["html"]}
    for name in ("defaults", "hostile", "emptyTitle", "supports", "hostileSupports", "contextGiven", "innerParagraph"):
        ours = special[name] if name in special else renders[name]["html"]
        if ours == "" or oracle[name] == "":
            if ours != oracle[name]:
                raise SystemExit(f"{name}: the card rendered {ours!r}, the oracle {oracle[name]!r}")
            continue
        if compared_root(ours, "wp-block-typed-cards-card") != compared_root(oracle[name], "wp-block-oracle-card"):
            raise SystemExit(f"{name}: the card's wrapper differs from the oracle's:\n  card:   {ours}\n  oracle: {oracle[name]}")
    _, styled, _ = compared_root(supports["html"], "wp-block-typed-cards-card")
    classes = str(styled.get("class")).split(" ")
    style = str(styled.get("style"))
    if classes[:1] != ["typed-card"]:
        raise SystemExit(f"the root's own class is not first: {supports['html']}")
    for expected_class in ("wp-block-typed-cards-card", "extra-one", "alignwide", "has-background", "has-vivid-red-background-color", "has-text-color"):
        if expected_class not in classes:
            raise SystemExit(f"the styled card's root lacks the class {expected_class}: {supports['html']}")
    for declaration in ("color:#123456", "padding-top:10px", "padding-left:2em"):
        if declaration not in style:
            raise SystemExit(f"the styled card's root lacks {declaration}: {supports['html']}")
    # Hostile supports values stay inside their attributes: the root has only its own and core's
    # attributes, and the markup holds no element or handler that the values tried to add.
    _, breakout, inner = compared_root(hostile_supports["html"], "wp-block-typed-cards-card")
    if not set(breakout) <= {"class", "id", "style", "data-title", "data-post-type"} or "<script" in hostile_supports["html"] or "<img" in hostile_supports["html"]:
        raise SystemExit(f"a hostile supports value left its attribute: {hostile_supports['html']}")
    if "onmouseover" in breakout or inner != '<h2>Hostile</h2><p>3 items</p><p class="typed-card__context">Post 0 in query 0</p></section>':
        raise SystemExit(f"a hostile supports value changed the markup: {hostile_supports['html']}")
    # WordPress 7.0's anchor support writes the anchor as the root's id on the server too.
    anchor = styled.get("id")
    if anchor != "card-anchor":
        raise SystemExit(f"the styled card's root has the id {anchor!r}: {supports['html']}")
    if renders != expected_renders:
        raise SystemExit(
            f"WordPress rendered {block_name} differently:\n"
            + json.dumps(renders, indent=2, sort_keys=True)
            + "\nexpected:\n"
            + json.dumps(expected_renders, indent=2, sort_keys=True)
        )
    return {
        "block": block_name,
        "editorScript": handle,
        "renderCallback": "PrivateBridge::renderCard",
        "renders": sorted(expected_renders) + ["hostileSupports", "queryLoop", "supports"],
        "wrapper": {"oracleCases": 7, "styledClasses": classes, "anchorId": anchor, "hostileRoot": breakout},
        "assets": {"style": style_handle, "viewScripts": handles},
    }


if install != {"freshInstall": True, "installed": True, "seed": "sdk-090"}:
    raise SystemExit(f"unexpected clean install: {install!r}")
blocks = []
dynamic_blocks = []
with open(records_path, encoding="utf-8") as handle:
    for line in handle:
        kind, slug, block_name, version, document_source = line.rstrip("\n").split("\t")
        document = json.loads(document_source)
        if kind == "activation":
            if document != {"activationOutputBytes": 0, "pluginActive": True}:
                raise SystemExit(f"generated plugin {slug} activation failed: {document!r}")
            continue
        if kind == "dynamic":
            dynamic_blocks.append(check_dynamic(slug, block_name, version, document))
            continue
        if document.get("wordpressVersion") != "7.0" or document.get("pluginActive") is not True:
            raise SystemExit(f"unexpected WordPress runtime for {slug}: {document!r}")
        # WordPress registers a block.json script under the handle that its
        # editor.asset.php names, with that file's dependencies and version
        # (register_block_script_handle). WP_Block_Type keeps no block.json "version".
        handle = f"wphx-{slug}-editor"
        expected_block = {
            "category": "text",
            "description": "A short note written in Haxe.",
            "editorScriptHandles": [handle],
            "title": "Typed note",
        }
        if document.get("block") != expected_block:
            raise SystemExit(f"WordPress registered a different {block_name}: {document.get('block')!r}")
        # Registered by block.json, in the header; the note's views use no __, so the script
        # has no wp-i18n dependency and no translations.
        expected_script = {
            "deps": json.loads(dependencies_source),
            "footer": False,
            "src": f"http://wordpress-mariadb/wp-content/plugins/{slug}/editor/editor.js",
            "textdomain": None,
            "ver": version,
        }
        if document.get("scripts") != {handle: expected_script}:
            raise SystemExit(f"WordPress registered a different editor script for {block_name}: {document.get('scripts')!r}")
        if document.get("pluginBlocks") != {block_name: {"editorScriptHandles": [handle], "isDynamic": False}}:
            raise SystemExit(f"WordPress registered other blocks for {slug}: {document.get('pluginBlocks')!r}")
        blocks.append({"block": block_name, "editorScript": handle})
if len(blocks) == 0:
    raise SystemExit("no block was probed")
if editor.get("outcome") != "passed":
    raise SystemExit(f"editor check failed: {editor!r}")
summary = {
    "check": "wordpresshx-plugin-blocks-wordpress-v4",
    "blocks": blocks,
    "editor": "insert-publish-reload-valid",
    "frontEnd": "saved-markup-rendered",
    "wordpress": "7.0",
    "outcome": "passed",
}
if dynamic_dependencies_source != "null":
    if len(dynamic_blocks) != 1 or dynamic_editor is None or dynamic_editor.get("outcome") != "passed":
        raise SystemExit(f"dynamic block check failed: {dynamic_blocks!r} {dynamic_editor!r}")
    summary["dynamic"] = dict(
        dynamic_blocks[0],
        editor="two-blocks-inserted-saved-rendered-block-and-extensions-scripts-once, hostile-insert-then-edit-follows-on-front-end",
        widgetsEditor="block-script-only-no-doing-it-wrong",
    )
elif dynamic_blocks or dynamic_editor is not None:
    raise SystemExit("a dynamic block was checked without --dynamic")
print(json.dumps(summary, sort_keys=True, separators=(",", ":")))
PY
