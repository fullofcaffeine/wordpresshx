#!/usr/bin/env python3
"""Compile the Haxe project API against hook fixtures.

The positive fixture must produce the hand-written plan in
test/project-api/expected/hooks-plan.json. Each negative fixture must fail
with one positioned Haxe error: the expected line, the exact source text the
error range covers (or the line range of a multi-line entry), and the
expected message are written by hand below. The contract table that the wphx
plan reader uses must expand to the hand-written rows in CONTRACT_ROWS.

The generated adapter methods are checked at their own level: the CLI's
adapter generator, run on the Haxe interpreter, must print the hand-written
test/hook-adapter/expected/PrivateBridge.php.txt for a test-only action with
parameters, a String filter, an Int filter, a filter whose Int
argument comes before a settings object, and the save actions of a post
type, and that PHP must call the typed method on matching arguments and
report _doing_it_wrong only on mismatched ones; the adapter of
PostTypes.afterSave also skips, without a report, a WP_Post of another
post type. An Int argument may be an int or the canonical decimal
string of one; the Int filter gets every edge value from a hand-written
table, which must give the hand-written outcome on the host's PHP and in the
pinned PHP 7.4 and 8.4 images (docker/images.lock.json). The core hook type
recorder's rule (scripts/wordpress-hooks/type-matches.php) must accept
exactly the values the adapter passes on, in the same runs. The REST adapter
generator must print test/rest-adapter/expected/PrivateBridge.php.txt, and
that PHP must give the hand-written answers in the same three PHP runs,
among them 500 for an enum abstract's value that is none of its constants.

WordPress 7.0 core hooks have generated contracts in wordpresshx.CoreHooks
(scripts/wordpress-hooks/generate.sh). Every public field of CoreHooks must
pass the checks of a registration, and the contracts of hand-picked hooks must
be the rows in CORE_CONTRACT_ROWS, written by hand from the WordPress 7.0
docblocks. The positive fixture fixture.core.Site must produce
test/project-api/expected/core-plan.json, and the negative fixtures must fail
for a core hook declared as the other kind, a filter whose value is never a
String, Int or Bool, a callback that takes an argument the contract leaves
out, the wrong kind, and the wrong argument type. fixture.redeclared.Site
declares two core hooks with its own contracts; it must compile with the two
hand-written warnings and record its contracts.

Hooks without a reviewed contract are declared with Hook.declareAction and
Hook.declareFilter. The positive fixture fixture.declared.Site must produce
test/project-api/expected/declared-plan.json, which records each declared
contract once, and the negative fixtures must fail for a bad hook name, a
hook name that is not a literal, a
hook that the adapter's own _doing_it_wrong() report fires, a reference
initialized by a helper instead of the hook constructor, a callback that takes
more arguments than the contract, a setting parameter in the place of a
contract argument of the same name, a reviewed hook declared again, an argument type a callback cannot receive, an
unnamed argument, two arguments with one name, an optional argument, a
contract that is not a function type, a filter contract without arguments, a
filter that does not return its first argument's type, an
action that returns a value, a declaration without its contract type, a
declaration of the other kind, a callback that does not fit the contract, a
duplicate registration, one hook declared by two fields, and a hook reference
made without Hook.declareFilter, which the registration checks again. A
registration also fails for a `hooks` value that is not an array literal, a
hook field that is not a hook, a missing callback, a priority that is a
`String`, and a callback that is a variable, is in a module's secondary class,
has a type parameter, or has a parameter without a type.

Every argument of a declaration is optional in its macro's signature only, so
that an editor can complete an entry that is still being typed. A call of
`Hook.filter`, `Hook.action`, `Rest.get`, `SettingsPage.of`,
`Blocks.dynamicBlock`, `Editor.sidebar`, `Editor.store` or `Editor.onLoad`
without arguments, a block or a sidebar without its options, and a
`Blocks.deprecated` entry of a static block's `deprecations` without
arguments or without options, must fail with a coded error at the call, not
Haxe's "Not enough arguments" or nothing at all in the server compile. Options
written as `null` are not left out: block and sidebar options keep the error
they had before (WPHX7012 at the `null`), and a deprecation's get the same.

Settings pages are checked the same way: the positive fixture must produce
test/project-api/expected/settings-plan.json (two settings classes, one with
an @:option, a derived label, sanitize methods for some fields, an intro, and
a filter, an action, a markup filter, a route and a render function that take
settings classes), and the Settings API generator must print
test/settings-adapter/expected/SettingsAdapter.php.txt. That PHP, run against
recording stand-ins for the WordPress functions, must pass only values of the
setting's type to the typed sanitize method (or store them as they are for a
setting without one), keep the stored value otherwise, read a stored value of
another PHP type as the setting's default, route a stored text value through
esc_attr, print the form only for a user with the capability, and print a
page's server HXX intro between its heading and its form, given the page's
settings record. A filter and an action that take a settings object must get
one built from the setting methods, by the same rule, and only the title from
WordPress.

The negative fixtures cover the settings class (unknown metadata, defaults,
types, field names and options, the class's shape and module, its package),
the page (listing, derived slugs and titles, options, sanitize methods), the
settings parameters of callbacks (an unlisted class, order, a filter's first
place, Null, optional, a repeat, a misspelled field, a route answer field),
the intro, and the private compile's check of a rewritten plan that turns a
WordPress argument into a settings object or names another settings class.
A fixture whose error is in the settings class it lists names that file in
NEGATIVE_PATHS.

Lifecycle callbacks are checked the same way: the positive fixture
fixture.lifecycle.Site must produce test/project-api/expected/lifecycle-plan.json
(an activation callback that takes the network-wide flag and a settings class,
a deactivation callback that is also an init callback, an uninstall callback,
and settings whose options uninstalling keeps), and the negative fixtures must
fail for an argument that is not the Bool WordPress passes, too many arguments,
a return value, an uninstall callback that takes a parameter, a callback in the
markup or editor package, an adapter name shared with a hook callback, and
keepDataOnUninstall without settings or as a non-literal. The generated
uninstall.php must be the hand-written test/uninstall-adapter/expected text and
behave as UNINSTALL_BEHAVIOR says against recording WordPress stand-ins.

Post types are checked the same way: the positive fixture fixture.content.Site
must produce test/project-api/expected/content-plan.json (a post type with
four meta values of the three types and a closed set, a label, a key of its own, a negative
default, two sanitize methods and a capability, and a hierarchical one
without meta and with a name of its own), and the post type generator must
print the reviewed test/content-adapter/expected/ContentAdapter.php.txt.
That PHP, run against recording stand-ins for the WordPress functions on the
host's PHP and in the pinned PHP 7.4 and 8.4 images, must register what the
plan says, flush the rewrite rules on activation and deactivation, store
only values of each meta value's type (of a closed set, only its words; or WordPress's stored forms of a Bool,
stored as '1' or '0', and the canonical text of an Int), and only an Int
method's result within Haxe's range, and the default otherwise, reporting
each other value once, even when a listener of the report writes another
wrong value or the report throws, and allow a write only to a user who may
edit the post and has the field's capability, for user and post IDs that
are positive integers. The negative fixtures (Content*)
cover the class's name, the derived and written post type names, names and
URL slugs that WordPress uses itself, duplicates, the options, the meta
fields' metadata, keys and types, `auth`, a sanitize method of the wrong
type, and a hook callback with the name of a generated method.

A check of the project API that has a stable code (wordpresshx._internal.PluginErrors)
writes its message as `WPHX7nnn: <problem>. Fix: <fix>.`; each such expected
message is written by hand with its code and fix, and none may use the internal
words that scripts/plugin-error-codes.py refuses. That script, run first, checks
the codes themselves and the table of them in packages/cli/README.md.

The plan's JSON comes from one definition, wordpresshx.plan.PluginPlanCodec,
which the macro runs in the Haxe interpreter to write a plan and wphx runs in
Node to read it. test/project-api/codec/PlanRoundTrip.hx reads each
hand-written plan and each plan the macro wrote, and writes it again; on both
targets the result must be the macro's exact bytes.

Some checks compare declarations in several modules: one name declared by two
hook fields, and a read of a class that `postTypes` does not list. Their
macros collect the facts of one compile, so on the compile server of wphx dev
they need every project module typed again (WordPress.retypeProjectSources).
WARM_STEPS edits a small plugin whose other modules stay as they are; after
each edit the server and a compile without one must both give the
hand-written result.

The test has two parts, which CI runs in two lanes to keep each well inside
its timeout. `test-project-api.py hooks` runs the hook, REST route, settings,
notice, lifecycle and admin URL checks, the error codes and the twelve plugin
plans; `test-project-api.py content` runs the block, editor, markup, theme,
template, post type, read, translation and compile server checks. A negative case belongs to
`content` when its name starts with one of CONTENT_CASES. With no argument,
both parts run.
"""

from __future__ import annotations

import html
import importlib.util
import json
import os
import re
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import time
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[1]
REPOSITORY = PACKAGE.parents[1]
sys.path.insert(0, str(REPOSITORY / "scripts/lib"))
from parallel_checks import run_checks  # noqa: E402

API = PACKAGE / "project-api"
# The class paths of the compile-time API: its own modules, and the reader of closed sets, which wphx packages from packages/build.
API_PATHS = ("-cp", str(API), "-cp", str(PACKAGE.parent / "build/src"))
FIXTURES = PACKAGE / "test/project-api"
ERROR = re.compile(
    r"^(?P<path>[^:]+\.hx):(?P<line>\d+): "
    r"(?:characters (?P<start>\d+)-(?P<end>\d+)|lines (?P<first>\d+)-(?P<last>\d+)) : (?P<message>.*)$"
)

# WordPress 7.0: do_action('init') passes nothing; apply_filters('the_title', $post_title, $post_id);
# do_action('rest_api_init', $wp_rest_server) in wp-includes/rest-api.php (rest_get_server);
# do_action('admin_menu', '') in wp-admin/includes/menu.php; do_action('admin_init') in wp-admin/admin.php.
CONTRACT_ROWS = (
    "init action () Void\n"
    "the_title filter (String,Int) String\n"
    "rest_api_init action (WP_REST_Server) Void\n"
    "admin_menu action (String) Void\n"
    "admin_init action () Void\n"
)

# Hand-written from the WordPress 7.0 docblocks and the generator's rules
# (scripts/wordpress-hooks/extract-core-hooks.php): `<field> <hook> <kind>
# (<arguments>) <result>`, and `reviewed` for the aliases of Hooks.
CORE_CONTRACT_ROWS = (
    # apply_filters( 'the_content', $content ) in wp-includes/post-template.php: @param string $content.
    "theContent the_content filter (content:String) String",
    # do_action( 'save_post', $post_id, $post, $update ): @param WP_Post $post, which a callback takes as a HookPost.
    "savePost save_post action (postId:Int, post:HookPost, update:Bool) Void",
    # @param string $new_status, string $old_status, WP_Post $post in wp-includes/post.php.
    "transitionPostStatus transition_post_status action (newStatus:String, oldStatus:String, post:HookPost) Void",
    "postUpdated post_updated action (postId:Int, postAfter:HookPost, postBefore:HookPost) Void",
    # do_action_ref_array( 'the_post', array( &$post, &$this ) ): the contract stops before WP_Query $query.
    "thePost the_post action (post:HookPost) Void",
    # @param null|WP_Post $post_before: the contract stops before it.
    "wpAfterInsertPost wp_after_insert_post action (postId:Int, post:HookPost, update:Bool) Void",
    # The Quick Edit row of the posts list passes a post that is not saved; overrides.json keeps 1.
    "defaultTitle default_title filter (postTitle:String) String",
    # @param int $number in wp-includes/formatting.php (wp_trim_excerpt).
    "excerptLength excerpt_length filter (number:Int) Int",
    # @param bool $comments_open, @param int $post_id in wp-includes/comment-template.php.
    "commentsOpen comments_open filter (commentsOpen:Bool, postId:Int) Bool",
    # @param string $tag, $handle, $src in wp-includes/class-wp-scripts.php.
    "scriptLoaderTag script_loader_tag filter (tag:String, handle:String, src:String) String",
    # @param string $translation, $text, $domain in wp-includes/l10n.php.
    "gettext gettext filter (translation:String, text:String, domain:String) String",
    # do_action_ref_array( 'pre_get_posts', array( &$this ) ): only WP_Query $query, so no argument.
    "preGetPosts pre_get_posts action () Void",
    # @param int $post_id, @param string $previous_status in wp-includes/post.php.
    "wpTrashPost wp_trash_post action (postId:Int, previousStatus:String) Void",
    # @param bool $public: a Haxe keyword, so the argument is publicValue.
    "robotsTxt robots_txt filter (output:String, publicValue:Bool) String",
    # A leading underscore stays: _core_updated_successfully passes string $wp_version.
    "_coreUpdatedSuccessfully _core_updated_successfully action (wpVersion:String) Void",
    # adminmenu, fired after the admin menu, differs from admin_menu only by an underscore.
    "adminmenu adminmenu action () Void",
    # @param int $comment_id, WP_Comment $comment in wp-includes/comment.php: core passes
    # $comment->comment_ID, a numeric string, which the adapter accepts for an Int.
    "spamComment spam_comment action (commentId:Int) Void",
    # @param int $object_id, int $tt_id, string $taxonomy in wp-includes/taxonomy.php: tt_id
    # comes from term_exists(), a numeric string, which the adapter accepts for an Int.
    "addTermRelationship add_term_relationship action (objectId:Int, ttId:Int, taxonomy:String) Void",
    # @param string $monthlink, int $year, int $month: overrides.json keeps 2, because
    # redirect_canonical() passes the month as a piece of ?m= such as '05'.
    "monthLink month_link filter (monthlink:String, year:Int) String",
    # Documented as int $blog_id but passed $blog['blog_id']; overrides.json keeps 1.
    "manageSitesCustomColumn manage_sites_custom_column action (columnName:String) Void",
    # Two docblocks: wp-admin/admin-footer.php documents string $data, the build pages none.
    "adminFooter admin_footer action () Void",
    # The five reviewed hooks are aliases of Hooks.
    "adminInit admin_init action () Void reviewed",
    "adminMenu admin_menu action (context:String) Void reviewed",
    "init init action () Void reviewed",
    "restApiInit rest_api_init action (server:wordpresshx.RestServer) Void reviewed",
    "theTitle the_title filter (title:String, postId:Int) String reviewed",
)

# Hand-written: hooks that must have no field. body_class and upload_mimes
# filter arrays, disable_captions, duplicate_comment_id and get_space_allowed
# are removed by overrides.json, doing_it_wrong_run is fired by the adapter's
# own report, _admin_menu is @access private, and allowed_block_types is fired
# with apply_filters_deprecated.
CORE_ABSENT_HOOKS = (
    "body_class",
    "upload_mimes",
    "disable_captions",
    "duplicate_comment_id",
    "get_space_allowed",
    "doing_it_wrong_run",
    "doing_it_wrong_trigger_error",
    "_admin_menu",
    "allowed_block_types",
)

# A hooks entry that is not one registration; {} is the entry as the message quotes it.
ONE_CALL = (
    "WPHX7024: `hooks` entry `{}` is not a `Hook.action` or `Hook.filter` call. "
    "Fix: Write the entry as one call, such as `Hook.filter(CoreHooks.theTitle, Titles.decorate)`."
)

# case: (line, source text under the error range or "lines A-B", message)
# The end of every message about a plan that differs from the source it was written from.
PLANNED = (
    ". Fix: Remove any project macro or `#if` that changes `WordPress.plugin` or the functions it names between builds; "
    "if there is none, report "
    "it at https://github.com/fullofcaffeine/wordpresshx/issues."
)


def pcre_refusal(path: str, pattern: str, reason: str) -> re.Pattern[str]:
    """The message for a route pattern that PHP's PCRE refuses.

    WordPressHx writes the path, the route pattern, "which PHP's PCRE
    refuses:" and the fix exactly. Between them is PCRE2's own reason and
    offset, which differ between the PCRE2 versions that PHP releases bundle
    (the same [z-a] is at offset 34 on one and 35 on another), so `reason` is
    a regular expression for its shape.
    """
    written = f"WPHX7208: `Rest.get` path `{path}` gives WordPress the route pattern `{pattern}`, which PHP's PCRE refuses: "
    fix = (
        f". Fix: Rewrite the pattern in `{path}` with characters, escapes such as `\\xHH`, classes such as `[a-z-]`, "
        "`(?:...)` groups and quantifiers."
    )
    return re.compile(re.escape(written) + reason + re.escape(fix))


# The fix of every route path that is not literal text and values in braces.
PATH_FIX = (
    "Fix: Write the path as a `/` followed by literal text and values in braces, such as `/todos/{id}/{slug:[a-z-]+}`."
)


TR_INITIALIZER = (
    "WPHX7851: `tr` runs in {}, which can run when the class loads, before WordPress loads translations. "
    "Fix: Move the `tr` call into a hook callback, route handler or render function."
)
TR_CONVERSION = "WPHX7859: `tr` text contains the `printf` conversion `{0}`. Fix: Replace `{0}` with a value written as `$name`."

NEGATIVE_CASES: dict[str, tuple[int, str, str | re.Pattern[str]]] = {
    # WordPress.theme, its templates and their records (WPHX80nn).
    "ThemeWithoutIndex": (
        8,
        "[Templates.of(Single, ThemeSingle.render)]",
        "WPHX8003: `WordPress.theme` declares no `Index` template. Fix: Add `Templates.of(Index, Listing.render)` to `templates`.",
    ),
    "TemplateSlotTwice": (
        9,
        "Index",
        "WPHX8004: Two templates fill `Index` (`index.php`); the first renders with `fixture.markup.ThemeIndex.render`. Fix: Remove one of the two templates of `Index` from `templates`.",
    ),
    # Templates.external: a hand-written PHP template for one slot, copied as it is.
    "TemplateExternalAndGenerated": (
        13,
        "Single",
        "WPHX8004: Two templates fill `Single` (`single.php`); the first renders with `fixture.markup.ThemeSingle.render`, and this one copies the hand-written `assets/templates/single.php`. Fix: Remove one of the two templates of `Single` from `templates`.",
    ),
    "TemplateExternalOutside": (
        11,
        '"../legacy-theme/single.php"',
        "WPHX8030: `Templates.external(Single)` path is `../legacy-theme/single.php`, which is outside the project. Fix: Copy the file into an asset root, such as `assets/templates/single.php`.",
    ),
    "TemplateExternalNotPhp": (
        11,
        '"assets/templates/single.html"',
        "WPHX8028: `Templates.external(Single)` path is `assets/templates/single.html`, which is not a `.php` file. Fix: Set the path to a `.php` file in an asset root (`assets/` by default; `paths.assetRoots` in `wordpress-hx.json` lists them), such as `assets/templates/single.php`.",
    ),
    # These two run with the project's asset roots, as wphx compiles a project.
    "TemplateExternalOutsideAssets": (
        11,
        '"src/templates/single.php"',
        "WPHX8028: `Templates.external(Single)` path is `src/templates/single.php`, which is outside the asset roots `assets`. Fix: Set the path to a `.php` file in an asset root (`assets/` by default; `paths.assetRoots` in `wordpress-hx.json` lists them), such as `assets/templates/single.php`.",
    ),
    "TemplateExternalMissing": (
        11,
        '"assets/templates/missing.php"',
        "WPHX8029: `Templates.external(Single)` path is `assets/templates/missing.php`, which is not a file. Fix: Create `assets/templates/missing.php`, or correct the path.",
    ),
    # test/project-api/assets/templates/single.php exists; a file system that ignores case, as macOS's does by
    # default, also opens it as assets/Templates/Single.php, so the report names the file as it is on disk.
    "TemplateExternalCase": (
        11,
        '"assets/Templates/Single.php"',
        "WPHX7064: `Templates.external(Single)` path is `assets/Templates/Single.php`, which is named "
        "`assets/templates/single.php` on disk; wphx requires the exact letter case, as Linux does. "
        'Fix: Write `"assets/templates/single.php"`.',
    ),
    "TemplateExternalBackslash": (
        11,
        '"assets\\\\templates\\\\single.php"',
        "WPHX8028: `Templates.external(Single)` path is `assets\\templates\\single.php`, which separates its folders with `\\`, not `/`. Fix: Set the path to a `.php` file in an asset root (`assets/` by default; `paths.assetRoots` in `wordpress-hx.json` lists them), such as `assets/templates/single.php`.",
    ),
    "TemplateExternalPathVariable": (
        10,
        "PATH",
        "WPHX7008: `Templates.external(Single)` path is `PATH`, not a string literal. Fix: Write it as a string literal in "
        'quotes, such as `"assets/templates/single.php"`.',
    ),
    "TemplateExternalOutsideTheme": (
        7,
        'Templates.external(Single, "assets/templates/single.php")',
        "WPHX8011: `Templates.external` is called outside the `templates` of `WordPress.theme`, so it adds no template. Fix: Move this `Templates.external` call into the `templates` array of `WordPress.theme`.",
    ),
    "TemplateIndexPost": (
        8,
        "ThemeSingle.render",
        "WPHX8006: `Templates.of(Index)` render function `fixture.markup.ThemeSingle.render` takes `post:fixture.theme.Entry`, but `Index` renders the posts of the Loop, which may be many. Fix: Take `posts:Array<Entry>`, the posts of the Loop, where `Entry` is a record of the post values it reads, and, if it shows them, `request:R`, a record of the request's values (`pagination`).",
    ),
    "TemplateFrontPagePost": (
        12,
        "ThemeSingle.render",
        "WPHX8006: `Templates.of(FrontPage)` render function `fixture.markup.ThemeSingle.render` takes `post:fixture.theme.Entry`, but `FrontPage` renders the front page, which lists the latest posts or shows one static page, as the site's `show_on_front` setting says, so it takes the posts of the Loop. Fix: Take `posts:Array<Entry>`, the posts of the Loop, where `Entry` is a record of the post values it reads, and, if it shows them, `request:R`, a record of the request's values (`pagination`).",
    ),
    "TemplateNotFoundPosts": (
        11,
        "ThemeIndex.render",
        "WPHX8006: `Templates.of(NotFound)` render function `fixture.markup.ThemeIndex.render` takes `posts:Array<fixture.theme.Summary>`, but `NotFound` renders a request that found nothing, so it takes the site. Fix: Take `site:SiteInfo`, a record of the site values it reads (`name`, `description`, `homeUrl`, `customLogo`, and the menu locations of `menus`).",
    ),
    "TemplateRequestOnSingle": (
        12,
        "ThemeSingleRequest.render",
        "WPHX8016: `Templates.of(Single)` render function `fixture.markup.ThemeSingleRequest.render` takes `post:fixture.theme.Entry`, `request:fixture.theme.SearchPage`, but only a template that lists posts (`Index`, `Archive`, `FrontPage`, `Search`) takes a second record. Fix: Remove `request:SearchPage`.",
    ),
    "TemplateRequestElsewhere": (
        5,
        "final searchQuery:String;",
        "WPHX8014: Field `searchQuery` of `fixture.theme.SearchPage` is a value of the request that `Search` reads, not one of the values `pagination`, `archiveTitle` that `Templates.of(Archive)` render function `fixture.markup.ThemeSearch.render` can read in its record of the request. Fix: Move `searchQuery` to a `Templates.of(Search, ...)` function, or remove it.",
    ),
    "TemplateListPageLinks": (
        10,
        "final pageLinks:TemplateTagHtml;",
        "WPHX8014: Field `pageLinks` of `fixture.theme.PageEntry` is a post value that `Single` and `Page` read, not one of the values `id`, `title`, `link`, `date`, `postClass`, `thumbnail`, `content` that `Templates.of(Index)` render function `fixture.markup.ThemeListLinks.render` can read. Fix: Move `pageLinks` to a `Templates.of(Single, ...)` or `Templates.of(Page, ...)` function, or remove it.",
    ),
    "TemplateListPagination": (
        8,
        "final pagination:TemplateTagHtml;",
        "WPHX8014: Field `pagination` of `fixture.theme.Paginated` is a value of the request that `Index`, `Archive`, `FrontPage` and `Search` read, not one of the values `id`, `title`, `link`, `date`, `postClass`, `thumbnail`, `content` that `Templates.of(Index)` render function `fixture.markup.ThemeListPaged.render` can read. Fix: Move `pagination` to a second parameter, such as `render(posts:Array<Paginated>, request:{final pagination:TemplateTagHtml;})`, or remove it.",
    ),
    "TemplateNotFoundRequest": (
        12,
        "ThemeMissingRequest.render",
        "WPHX8016: `Templates.of(NotFound)` render function `fixture.markup.ThemeMissingRequest.render` takes `site:fixture.theme.Colophon`, `request:fixture.theme.SearchPage`, but only a template that lists posts (`Index`, `Archive`, `FrontPage`, `Search`) takes a second record. Fix: Remove `request:SearchPage`.",
    ),
    "TemplateRequestOptional": (
        12,
        "ThemeArchiveOptional.render",
        "WPHX8006: `Templates.of(Archive)` render function `fixture.markup.ThemeArchiveOptional.render` takes `posts:Array<fixture.theme.Summary>`, `request:Null<fixture.theme.ArchivePage>`, with `request` optional, but the template passes every value it takes. Fix: Take `posts:Array<Entry>`, the posts of the Loop, where `Entry` is a record of the post values it reads, and, if it shows them, `request:R`, a record of the request's values (`pagination` and `archiveTitle`).",
    ),
    "TemplateRequestNotRecord": (
        12,
        "ThemeArchiveText.render",
        "WPHX8009: `Templates.of(Archive)` render function `fixture.markup.ThemeArchiveText.render` takes `String`, which is not a record. Fix: Declare the record as a typedef of `final` fields, such as `typedef Entry = {final title:String; final content:PostContent;}`.",
    ),
    "TemplateRequestFieldType": (
        7,
        "final pagination:String;",
        "WPHX8008: Field `pagination` of `{pagination:String}` is `String`, but WordPress gives `pagination` as `TemplateTagHtml`. Fix: Change the type of `pagination` to `TemplateTagHtml`.",
    ),
    "TemplateTakesNothing": (
        12,
        "ThemeNothing.render",
        "WPHX8006: `Templates.of(Single)` render function `fixture.markup.ThemeNothing.render` takes nothing, but a markup function takes at least one value. Fix: Take `post:Entry`, the current post of the Loop, or `posts:Array<Entry>`, where `Entry` is a record of the post values it reads.",
    ),
    "ThemeRendersNarrowed": (
        7,
        "lines 7-9",
        "WPHX7005: The theme renders its single with `fixture.markup.ThemeSingle.render` and its record as "
        '`{"fields":["title"],"kind":"post","menus":[],"parameter":"post"}`, but the markup package declares '
        '`{"fields":["comments","content","date","id","link","pageLinks","postClass","title"],"kind":"post","menus":[],"parameter":"post"}`' + PLANNED,
    ),
    "ThemeRendersRequest": (
        8,
        "lines 8-10",
        "WPHX7005: The theme renders its archive with `fixture.markup.ThemeArchive.render` and its record of the request as "
        '`{"fields":["pagination"],"kind":"request","menus":[],"parameter":"request"}`, but the markup package declares '
        '`{"fields":["archiveTitle","pagination"],"kind":"request","menus":[],"parameter":"request"}`' + PLANNED,
    ),
    "ThemeRendersKind": (
        7,
        "lines 7-9",
        "WPHX7005: The theme renders its index with `fixture.markup.ThemeIndex.render` and its record as "
        '`{"fields":["link","title"],"kind":"post","menus":[],"parameter":"posts"}`, but the markup package declares '
        '`{"fields":["link","title"],"kind":"posts","menus":[],"parameter":"posts"}`' + PLANNED,
    ),
    "TemplateSlotUnknown": (
        9,
        "Home",
        "WPHX8013: The template slot `Home` is not one of `Index`, `Single`, `Page`, `Archive`, `FrontPage`, `Search` and `NotFound`. Fix: Use `Index` instead of `Home`.",
    ),
    "TemplateSlotMisspelt": (
        10,
        "Singel",
        "WPHX8015: The template slot `Singel` is not one of `Index`, `Single`, `Page`, `Archive`, `FrontPage`, `Search` and `NotFound`. Fix: Rename `Singel` to `Single`.",
    ),
    "TemplateSlotSingular": (
        12,
        "Singular",
        "WPHX8013: The template slot `Singular` is not one of `Index`, `Single`, `Page`, `Archive`, `FrontPage`, `Search` and `NotFound`. Fix: Use `Single` and `Page` instead of `Singular`.",
    ),
    "TemplateParametersSwapped": (
        12,
        "ThemeArchiveSwapped.render",
        "WPHX8017: `Templates.of(Archive)` render function `fixture.markup.ThemeArchiveSwapped.render` takes `request:fixture.theme.ArchivePage`, `posts:Array<fixture.theme.Summary>`, the record of the request before the posts of the Loop. Fix: Put `posts` first: `render(posts:Array<Summary>, request:ArchivePage)`.",
    ),
    "ThemeMenuUnread": (
        9,
        'MenuLocations.of("primary", "Primary menu")',
        "WPHX8018: The menu location `primary` is declared, but no record of the header, the footer or `NotFound` has a field for it, so no template can show its menu. Fix: Read it as `final primary:TemplateTagHtml;` in the record of the header, the footer or `NotFound`, or remove it.",
    ),
    "ThemeLogoWithoutSupport": (
        10,
        "final customLogo:TemplateTagHtml;",
        "WPHX8019: Field `customLogo` of `fixture.theme.Masthead` reads the site's custom logo, which WordPress gives only with the theme support `CustomLogo`, and `supports` does not list it. Fix: Add `CustomLogo` to `supports`.",
    ),
    "ThemeThumbnailWithoutSupport": (
        9,
        "final thumbnail:TemplateTagHtml;",
        "WPHX8019: Field `thumbnail` of `fixture.theme.Featured` reads the post's featured image, which WordPress gives only with the theme support `PostThumbnails`, and `supports` does not list it. Fix: Add `PostThumbnails` to `supports`.",
    ),
    "ThemeMenuLocationName": (
        9,
        '"main menu"',
        "WPHX8020: The menu location `main menu` is not a name that a record can read as a field: a lowercase letter, then letters, digits and underscores, or lowercase words joined by hyphens. Fix: Rename `main menu` to `main-menu`.",
    ),
    "ThemeMenuLocationReserved": (
        9,
        '"homeUrl"',
        "WPHX8020: The menu location `homeUrl` is read as the field `homeUrl`, the name of a site value that a record reads. Fix: Rename `homeUrl` to `home-url-menu`.",
    ),
    "ThemeMenuTwice": (
        11,
        '"primary"',
        'WPHX8021: The menu location `primary` is declared twice. Fix: Remove the second `MenuLocations.of("primary", ...)`.',
    ),
    "MenuLocationOutsideTheme": (
        10,
        'MenuLocations.of("spare", "Spare menu")',
        "WPHX8022: `MenuLocations.of` is called outside the `menus` of `WordPress.theme`, so it adds no menu location. Fix: Move this `MenuLocations.of` call into the `menus` array of `WordPress.theme`.",
    ),
    "ThemeMenuLocationKeyword": (
        9,
        '"default"',
        "WPHX8020: The menu location `default` is read as the field `default`, a Haxe keyword, which no record field can be named. Fix: Rename `default` to `default-menu`.",
    ),
    "ThemeMenuDescription": (
        10,
        '" Footer menu"',
        "WPHX8025: The description of the menu location `footer` has spaces at its start or end. Fix: Change the description to `Footer menu`.",
    ),
    # WordPress translates the theme's name, and the generated PHP a menu description, with the theme's text domain:
    # each is written as plain text, and the fix suggests the text that tr was given.
    "ThemeMenuDescriptionTranslated": (
        11,
        'tr("Footer menu")',
        "WPHX7008: `MenuLocations.of` `description` is `tr(\"Footer menu\")`, not a string literal. Fix: Write it as a string "
        'literal in quotes, such as `description: "Footer menu"`.',
    ),
    "ThemeNameTranslated": (
        10,
        'tr("Quiet Press")',
        "WPHX7008: `WordPress.theme` `name` is `tr(\"Quiet Press\")`, not a string literal. Fix: Write it as a string "
        'literal in quotes, such as `name: "Quiet Press"`.',
    ),
    "ThemeMenuUndeclared": (
        8,
        "final footer:TemplateTagHtml;",
        'WPHX8026: Field `footer` of `fixture.theme.FooterNav` is `TemplateTagHtml`, as a menu location is, but `menus` declares no location `footer`, and it is not one of the values `name`, `description`, `homeUrl`, `customLogo` that `WordPress.theme` `footer` function `fixture.markup.ThemeColophon.render` can read. Fix: Declare it in `menus` as `MenuLocations.of("footer", "Footer menu")`, or remove it.',
    ),
    "ThemeMenuInPost": (
        8,
        "final footer:TemplateTagHtml;",
        "WPHX8014: Field `footer` of `fixture.theme.MenuSummary` is a menu location, which only the records of the header, the footer and `NotFound` read, not one of the values `id`, `title`, `link`, `date`, `postClass`, `thumbnail`, `content` that `Templates.of(Index)` render function `fixture.markup.ThemeIndexMenu.render` can read. Fix: Move `footer` to the record of the header, the footer or `NotFound`, or remove it.",
    ),
    "ThemeFooterComments": (
        8,
        "final comments:TemplateTagHtml;",
        "WPHX8014: Field `comments` of `fixture.theme.FooterComments` is a post value that `Single` and `Page` read, not one of the values `name`, `description`, `homeUrl`, `customLogo` that `WordPress.theme` `footer` function `fixture.markup.ThemeCommentsFooter.render` can read. Fix: Move `comments` to a `Templates.of(Single, ...)` or `Templates.of(Page, ...)` function, or remove it.",
    ),
    "ThemeMenuLocationValueName": (
        9,
        '"comments"',
        "WPHX8020: The menu location `comments` is read as the field `comments`, the name of a value of a post or of the request, which a record reads under that name. Fix: Rename `comments` to `comments-menu`.",
    ),
    "ThemeMenuDescriptionLine": (
        9,
        '"Footer\\nmenu"',
        "WPHX8025: The description of the menu location `footer` holds a line break or another control character. Fix: Change the description to `Footer menu`.",
    ),
    "ThemeMenuTypo": (
        8,
        "final primray:TemplateTagHtml;",
        "WPHX8007: Field `primray` of `fixture.theme.MastheadTypo` is not one of the values `name`, `description`, `homeUrl`, `customLogo`, `primary` that `WordPress.theme` `header` function `fixture.markup.ThemeTypoHeader.render` can read. Fix: Rename `primray` to `primary`, or remove it.",
    ),
    "ThemeMenuSameField": (
        11,
        '"footerMenu"',
        'WPHX8021: The menu locations `footer-menu` and `footerMenu` are both read as the field `footerMenu`. Fix: Remove the second `MenuLocations.of("footerMenu", ...)`.',
    ),
    "ThemeSupportUnknown": (
        9,
        "CustomHeader",
        "WPHX8023: The theme support `CustomHeader` is not one of `CustomLogo`, `PostThumbnails`, `OpinionatedBlockStyles` and `ResponsiveEmbeds`. Fix: Replace `CustomHeader` with one of `CustomLogo`, `PostThumbnails`, `OpinionatedBlockStyles` or `ResponsiveEmbeds`.",
    ),
    "ThemeSupportTwice": (
        9,
        "CustomLogo",
        "WPHX8027: The theme support `CustomLogo` is listed twice. Fix: Remove the second `CustomLogo`.",
    ),
    "ThemeMenuFallbackUnknown": (
        9,
        "Pages",
        "WPHX8024: The fallback `Pages` of the menu location `primary` is not a `MenuFallback` constructor. Fix: Rename `Pages` to `PageList`, or leave `fallback` out.",
    ),
    "ThemeMenuFieldType": (
        6,
        "final primary:String;",
        "WPHX8008: Field `primary` of `{primary:String}` is `String`, but WordPress gives `primary` as `TemplateTagHtml`. Fix: Change the type of `primary` to `TemplateTagHtml`.",
    ),
    "TemplateFieldUnknown": (
        6,
        "final titel:String;",
        "WPHX8007: Field `titel` of `{titel:String}` is not one of the values `id`, `title`, `link`, `date`, `postClass`, `thumbnail`, `content`, `pageLinks`, `comments` that `Templates.of(Single)` render function `fixture.markup.ThemeTypo.render` can read. Fix: Rename `titel` to `title`, or remove it.",
    ),
    "TemplateFieldType": (
        6,
        "final content:String;",
        "WPHX8008: Field `content` of `{content:String}` is `String`, but WordPress gives `content` as `PostContent`. Fix: Change the type of `content` to `PostContent`.",
    ),
    "TemplateRecordMutable": (
        6,
        "var title:String;",
        "WPHX8009: Field `title` of `{title:String}` is not a required `final` field. Fix: Declare the record as a typedef of `final` fields, such as `typedef Entry = {final title:String; final content:PostContent;}`.",
    ),
    "TemplateSlotVariable": (
        11,
        "home",
        "WPHX8005: The template slot `home` is not a `TemplateSlot` constructor written in place. Fix: Write the constructor itself, such as `Single`.",
    ),
    "PluginAndTheme": (
        9,
        "WordPress.theme({templates: [Templates.of(Index, ThemeIndex.render)]})",
        "WPHX8001: `WordPress.theme` is declared here, but `negative.PluginAndTheme` declares `WordPress.plugin`. Fix: Remove `WordPress.plugin` or `WordPress.theme`, and build the other in its own project.",
    ),
    "ThemeTwice": (
        9,
        "WordPress.theme({templates: [Templates.of(Index, ThemeIndex.render)]})",
        "WPHX8002: `WordPress.theme` is declared a second time here; the first declaration is in `negative.ThemeTwice`. Fix: Remove this `WordPress.theme` call.",
    ),
    "TemplateOutsideTheme": (
        8,
        "Templates.of(Index, ThemeIndex.render)",
        "WPHX8011: `Templates.of` is called outside the `templates` of `WordPress.theme`, so it adds no template. Fix: Move this `Templates.of` call into the `templates` array of `WordPress.theme`.",
    ),
    "TemplateOutsideMarkup": (
        7,
        "TemplateOutsideMarkup.render",
        "WPHX8012: `Templates.of(Index)` render function `negative.TemplateOutsideMarkup.render` is outside the markup package `fixture.markup`, where a theme's markup functions are. Fix: Move `negative.TemplateOutsideMarkup.render` into `fixture.markup`.",
    ),
    "ThemeStylesheetNotCss": (
        8,
        "\"assets/theme.scss\"",
        "WPHX8010: `stylesheet` is `assets/theme.scss`, which is not a relative path of a `.css` file. Fix: Set `stylesheet` to the path of a `.css` file in an asset root, such as `assets/theme.css`.",
    ),
    # These two run with the project's asset roots; test/project-api/assets/theme.css exists.
    "ThemeNamespaceReserved": (
        8,
        'WordPress.theme({namespace: "Quiet\\\\List", templates: [Templates.of(Index, ThemeIndex.render)]})',
        "WPHX7019: `namespace` `Quiet\\List` has the part `List`, a word that PHP reserves. Fix: Set `namespace` to `Quiet\\List_`.",
    ),
    # Nothing of this namespace is left to correct, so the fix is the theme's default for the slug of these fixtures.
    "ThemeNamespaceEmpty": (
        8,
        'WordPress.theme({namespace: "", templates: [Templates.of(Index, ThemeIndex.render)]})',
        "WPHX7019: `namespace` `` is empty. Fix: Set `namespace` to `Hook\\Tracer_Theme`.",
    ),
    "ThemeStylesheetMissing": (
        8,
        "\"assets/missing.css\"",
        "WPHX8010: `stylesheet` is `assets/missing.css`, which is not a file. Fix: Set `stylesheet` to the path of a `.css` file in an asset root, such as `assets/theme.css`.",
    ),
    "ThemeStylesheetCase": (
        8,
        "\"assets/Theme.css\"",
        "WPHX7064: `stylesheet` is `assets/Theme.css`, which is named `assets/theme.css` on disk; wphx requires the exact "
        'letter case, as Linux does. Fix: Write `"assets/theme.css"`.',
    ),
    # The Update URI header names the plugin's own update server. WordPress 5.8+
    # sends every installed plugin to the WordPress.org update check, and
    # WordPress.org skips a plugin whose Update URI is not its wordpress.org page.
    # An unknown option close to a known one is taken for a misspelling; any other is referred to the README,
    # because WordPress.plugin has too many options to list in one line.
    "PluginOptionMisspelled": (
        6,
        '"Hook Tracer"',
        "WPHX7007: `WordPress.plugin` has no option `nmae`. Fix: Rename `nmae` to `name`, or remove it.",
    ),
    "PluginOptionUnknown": (
        6,
        '"red"',
        "WPHX7007: `WordPress.plugin` has no option `colour`. Fix: Rename `colour` to one of the options that the CLI "
        "README lists for `WordPress.plugin`, or remove it.",
    ),
    "UpdateUriNotHttps": (
        6,
        '"http://updates.example.com/hook-tracer/"',
        "WPHX7009: `updateUri` is `http://updates.example.com/hook-tracer/`, which does not start with `https://`. "
        "Fix: Set `updateUri` to `https://updates.example.com/hook-tracer/`.",
    ),
    "FilterWrongReturn": (
        6,
        "titleLength",
        "WPHX7118: `Hook.filter` callback `negative.FilterWrongReturn.titleLength` returns `Int`, but `the_title` "
        "filters a `String`. Fix: Change the return type of `negative.FilterWrongReturn.titleLength` to `String`.",
    ),
    "FilterVoidReturn": (
        6,
        "logTitle",
        "WPHX7118: `Hook.filter` callback `negative.FilterVoidReturn.logTitle` returns `Void`, but `the_title` filters a "
        "`String`. Fix: Change the return type of `negative.FilterVoidReturn.logTitle` to `String`.",
    ),
    "NullableFilterReturn": (
        6,
        "maybeTitle",
        "WPHX7039: `Hook.filter` callback `negative.NullableFilterReturn.maybeTitle` returns `Null<String>`, which may "
        "be null. Fix: Change `Null<String>` to `String`.",
    ),
    "FilterWithoutValue": (
        6,
        "fixedTitle",
        "WPHX7117: `Hook.filter` callback `negative.FilterWithoutValue.fixedTitle` takes no parameters, but `the_title` "
        "passes the filtered value `title:String` first. Fix: Add `title:String` as the first parameter of "
        "`negative.FilterWithoutValue.fixedTitle`.",
    ),
    "ActionReturnsValue": (
        6,
        "boot",
        "WPHX7022: `Hook.action` callback `negative.ActionReturnsValue.boot` returns `String`, which WordPress ignores. "
        "Fix: Change the return type of `negative.ActionReturnsValue.boot` to `Void`.",
    ),
    "TooManyArguments": (
        6,
        "decorate",
        "WPHX7033: `Hook.filter` callback `negative.TooManyArguments.decorate` takes 3 parameters, but WordPress passes "
        "at most 2 arguments to `the_title`: `(title:String, postId:Int)`. Fix: Remove `suffix` from "
        "`negative.TooManyArguments.decorate`.",
    ),
    "ActionWithArguments": (
        6,
        "boot",
        "WPHX7033: `Hook.action` callback `negative.ActionWithArguments.boot` takes 1 parameter, but WordPress "
        "passes no arguments to `init`. Fix: Remove `stage` from `negative.ActionWithArguments.boot`.",
    ),
    "WrongArgumentType": (
        6,
        "decorate",
        "WPHX7036: `Hook.filter` callback `negative.WrongArgumentType.decorate` parameter `postId` has type `String`, "
        "but `the_title` passes `postId:Int` at position 2. Fix: Change the type of `postId` to `Int`.",
    ),
    "OptionalArgument": (
        6,
        "decorate",
        "WPHX7034: `Hook.filter` callback `negative.OptionalArgument.decorate` parameter `postId` is optional, but the "
        "generated PHP always passes it. Fix: Remove the `?` or the default value of `postId`.",
    ),
    "DuplicateRegistration": (
        9,
        "Hook.filter(Hooks.theTitle, decorate, Priority.of(20))",
        "WPHX7102: `negative.DuplicateRegistration.decorate` is already registered on `the_title` at priority `20`; "
        "WordPress keeps one entry per callback and priority. Fix: Remove this registration of "
        "`negative.DuplicateRegistration.decorate`.",
    ),
    "SharedAdapterName": (
        9,
        "NegativeTitles.decorate",
        "WPHX7032: Hook callbacks `negative.SharedAdapterName.decorate` and `negative.NegativeTitles.decorate` "
        "would both become the method `decorate` of the generated PHP. Fix: Rename "
        "`negative.NegativeTitles.decorate`, such as to `decorateCallback`.",
    ),
    "AnonymousCallback": (
        6,
        "(title:String) -> title",
        "WPHX7026: `Hook.filter` callback is the anonymous function `(title:String) -> title`, which has no name that "
        "the generated PHP can call. Fix: Declare the callback as a named `public static function` and pass its name.",
    ),
    "PrivateCallback": (
        6,
        "decorate",
        "WPHX7027: `Hook.filter` callback `negative.PrivateCallback.decorate` is not `public`. Fix: Declare it as "
        "`public static function decorate`.",
    ),
    # The callback is optional in the macro's signature only so that an editor can complete an entry still being typed.
    "HookWithoutCallback": (
        6,
        "Hook.filter(Hooks.theTitle)",
        "WPHX7121: `Hook.filter` registers no callback on `Hooks.theTitle`. Fix: Pass the public static method that "
        "WordPress calls as the second argument, such as `Hook.filter(Hooks.theTitle, Titles.decorate)`.",
    ),
    # The fix keeps the priority that the entry was written with.
    "HookWithoutCallbackPriority": (
        6,
        "Hook.filter(Hooks.theTitle, null, Priority.Late)",
        "WPHX7121: `Hook.filter` registers no callback on `Hooks.theTitle`. Fix: Pass the public static method that "
        "WordPress calls as the second argument, such as `Hook.filter(Hooks.theTitle, Titles.decorate, Priority.Late)`.",
    ),
    # Every argument of a declaration is optional in the macro's signature only, so that an editor can complete an
    # entry still being typed; a call without any is one mistake, whichever declaration it is.
    "HookFilterWithoutArguments": (
        6,
        "Hook.filter()",
        "WPHX7062: `Hook.filter` is called without arguments. Fix: Complete the call, such as "
        "`Hook.filter(Hooks.theTitle, Titles.decorate)`.",
    ),
    "HookActionWithoutArguments": (
        6,
        "Hook.action()",
        "WPHX7062: `Hook.action` is called without arguments. Fix: Complete the call, such as "
        "`Hook.action(Hooks.init, Site.onInit)`.",
    ),
    "RuntimePriority": (
        8,
        "late",
        "WPHX7103: Hook priority `late` is not a constant that wphx can read while it builds. Fix: Replace `late` with "
        "an `Int` literal or a `Priority` constant, such as `20` or `Priority.Late`.",
    ),
    # A priority of another type is the same mistake as one that is not a constant, reported at the priority.
    "PriorityString": (
        7,
        '"late"',
        'WPHX7103: Hook priority `"late"` is a `String`, not an `Int` or a `Priority`. Fix: Replace `"late"` with an '
        "`Int` literal or a `Priority` constant, such as `20` or `Priority.Late`.",
    ),
    "KindMismatch": (
        6,
        "Hooks.theTitle",
        "WPHX7101: `Hook.action` registers `the_title`, which is a filter. Fix: Replace `Hook.action` with `Hook.filter`.",
    ),
    "StringHookName": (
        6,
        '"the_title"',
        'WPHX7104: `Hook.filter` names its hook with `"the_title"`, not with a hook field. Fix: Replace `"the_title"` '
        "with `Hooks.theTitle`.",
    ),
    # Declared contracts (Hook.declareAction, Hook.declareFilter): the field's
    # type is the contract, checked where it is declared.
    "DeclaredBadName": (
        6,
        '"Woo-Payment"',
        "WPHX7129: Hook name `Woo-Payment` has `W`, which is not a lowercase letter, a digit, `_`, `/`, `-` or `.`, so a hook of "
        "another plugin with this name cannot be declared yet. Fix: Remove this declaration of `Woo-Payment`, because another "
        "name would never fire.",
    ),
    # The filter of one field in Advanced Custom Fields.
    "DeclaredFieldName": (
        6,
        '"acf/load_value/name=price"',
        "WPHX7129: Hook name `acf/load_value/name=price` has `=`, which is not a lowercase letter, a digit, `_`, `/`, `-` or `.`, "
        "so a hook of another plugin with this name cannot be declared yet. Fix: Remove this declaration of "
        "`acf/load_value/name=price`, because another name would never fire.",
    ),
    # The plugin can rename its own hook.
    "DeclaredOwnBadName": (
        6,
        '"Hook_Tracer_Shipped=now"',
        "WPHX7107: Hook name `Hook_Tracer_Shipped=now` has `H`, which is not a lowercase letter, a digit, `_`, `/`, `-` or `.`. "
        "Fix: Rename the hook to `hook_tracer_shipped_now`.",
    ),
    # A / joins two parts of a name: here nothing comes after it.
    "DeclaredOpenName": (
        6,
        '"acf/"',
        "WPHX7129: Hook name `acf/` starts or ends with a `/`, `-` or `.`, or has two of them in a row, so a hook of another "
        "plugin with this name cannot be declared yet. Fix: Remove this declaration of `acf/`, because another name would never "
        "fire.",
    ),
    # wp-admin/admin.php fires "load-{$pagenow}", and wp-includes/media-template.php 'pre-upload-ui' as it is.
    "DeclaredWordPressPattern": (
        6,
        '"load-post.php"',
        "WPHX7108: `load-post.php` cannot be declared: it is a hook of WordPress, which fires it as `load-*`, and those with a `/`, "
        "`-` or `.` in the name have no contract. Fix: Remove this declaration of `load-post.php`.",
    ),
    "DeclaredWordPressName": (
        6,
        '"pre-upload-ui"',
        "WPHX7108: `pre-upload-ui` cannot be declared: it is a hook of WordPress, and those with a `/`, `-` or `.` in the name have "
        "no contract. Fix: Remove this declaration of `pre-upload-ui`.",
    ),
    # A post that a hook passes.
    "HookPostFiltered": (
        7,
        'Hook.declareFilter("hook_tracer_post")',
        "WPHX7041: The `hook_tracer_post` contract filters `post:HookPost`, but a callback cannot give a post back to WordPress. "
        "Fix: Change `HookPost` to `String`, `Int` or `Bool`.",
    ),
    "HookPostNullable": (
        8,
        "sent",
        "WPHX7039: `Hook.action` callback `negative.HookPostNullable.sent` parameter `post` has type `Null<HookPost>`, which may be "
        "null. Fix: Change `Null<HookPost>` to `HookPost`.",
    ),
    "HookPostAsRecord": (
        8,
        "sent",
        "WPHX7041: `Hook.action` callback `negative.HookPostAsRecord.sent` parameter `post` has type `Post`, which the generated "
        "PHP cannot pass. Fix: Change `Post` to `String`, `Int`, `Bool` or `HookPost`.",
    ),
    # HookPost is offered only where one can be: not in the markup package, for a filter's value or as a result.
    "HookPostRecordInMarkup": (
        8,
        "NegativeViews.excerptOfRecord",
        "WPHX7041: `Hook.filter` callback `fixture.markup.NegativeViews.excerptOfRecord` parameter `post` has type `Post`, which "
        "the generated PHP cannot pass. Fix: Change `Post` to `String`, `Int` or `Bool`.",
    ),
    "DeclaredFilteredType": (
        6,
        'Hook.declareFilter("hook_tracer_price")',
        "WPHX7041: Argument `amount` of the `hook_tracer_price` contract has type `Float`, which the generated PHP cannot pass. "
        "Fix: Change `Float` to `String`, `Int` or `Bool`.",
    ),
    "CallbackResultType": (
        8,
        "longer",
        "WPHX7041: `Hook.filter` callback `negative.CallbackResultType.longer` returns `Float`, which the generated PHP cannot "
        "pass. Fix: Change `Float` to `String`, `Int` or `Bool`.",
    ),
    "HookPostForInt": (
        8,
        "saved",
        "WPHX7036: `Hook.action` callback `negative.HookPostForInt.saved` parameter `post` has type `HookPost`, but `save_post` "
        "passes `postId:Int` at position 1. Fix: Change the type of `post` to `Int`.",
    ),
    "HookPostFired": (
        10,
        "shown.fire(post)",
        "WPHX7127: `HookPostFired.shown.fire` passes a `HookPost`, which is a copy of a post's values and no `WP_Post` that other "
        "code can take. Fix: Change `post` in the contract of `hook_tracer_shown` to an `Int`, and pass the post's ID.",
    ),
    "HookPostInMarkup": (
        8,
        "NegativeViews.excerpt",
        "WPHX7128: `Hook.filter` callback `fixture.markup.NegativeViews.excerpt` returns `ServerMarkup` and takes `post:HookPost`, "
        "which only server code outside the markup package can take. Fix: Remove the parameter `post` from "
        "`fixture.markup.NegativeViews.excerpt`.",
    ),
    "DeclaredReviewed": (
        6,
        '"the_title"',
        "WPHX7109: `the_title` already has the contract `Hooks.theTitle`, which a declaration cannot replace. "
        "Fix: Use `Hooks.theTitle` in place of this declaration.",
    ),
    "DeclaredArgumentType": (
        6,
        'Hook.declareFilter("hook_tracer_price")',
        "WPHX7041: Argument `amount` of the `hook_tracer_price` contract has type `Float`, which the generated PHP "
        "cannot pass. Fix: Change `Float` to `String`, `Int`, `Bool` or `HookPost`.",
    ),
    "DeclaredUnnamedArgument": (
        6,
        'Hook.declareFilter("hook_tracer_badge")',
        "WPHX7112: Argument 1 of the `hook_tracer_badge` contract has no name. Fix: Name each argument of the contract, "
        "such as `(label:String, count:Int) -> String`.",
    ),
    "DeclaredFilterReturn": (
        6,
        'Hook.declareFilter("hook_tracer_badge")',
        "WPHX7116: The `hook_tracer_badge` contract returns `Int`, but a filter returns its first argument, "
        "`label:String`. Fix: Change the result of the contract to `String`.",
    ),
    "DeclaredActionReturn": (
        6,
        'Hook.declareAction("woocommerce_payment_complete")',
        "WPHX7116: The `woocommerce_payment_complete` contract returns `Bool`, but an action returns `Void`. Fix: Change "
        "the result of the contract to `Void`.",
    ),
    "DeclaredWithoutType": (
        6,
        'Hook.declareFilter("hook_tracer_badge")',
        'WPHX7106: `Hook.declareFilter("hook_tracer_badge")` initializes a field whose type is not a `FilterHook` with '
        "the hook's contract. Fix: Give the field the hook's contract as its type, such as `FilterHook<(html:String) -> "
        "String>`.",
    ),
    # The plugin fires its own hooks: the contract types the arguments and the result.
    "FireTooFewArguments": (
        9,
        'badge.apply("New")',
        "WPHX7124: `FireTooFewArguments.badge.apply` is given 1 argument, but the contract of `hook_tracer_badge` has 2. "
        "Fix: Pass the arguments of the contract, `(label:String, count:Int)`.",
    ),
    "FireTooManyArguments": (
        9,
        "sent.fire(7, true)",
        "WPHX7124: `FireTooManyArguments.sent.fire` is given 2 arguments, but the contract of `hook_tracer_sent` has 1. "
        "Fix: Pass the arguments of the contract, `(orderId:Int)`.",
    ),
    "FireArgumentType": (9, '"3"', "String should be Int"),
    "FireNullArgument": (10, "Std.parseInt(text)", "Null safety: Cannot assign nullable value here."),
    "FireResultType": (9, 'return badge.apply("New", 3)', "String should be Int"),
    "FireResultAsMarkup": (11, 'return badge.apply("New", 3)', "String should be wordpress.hx.hxx.ServerMarkup"),
    "FireActionAsFilter": (9, "apply", "wordpresshx.ActionHook<(orderId : Int) -> Void> has no field apply"),
    "FireCoreHook": (
        8,
        "CoreHooks.theTitle",
        "WPHX7125: `CoreHooks.theTitle.apply` fires `the_title`, a hook of WordPress. Fix: Declare a hook of the plugin "
        'with `Hook.declareFilter("hook_tracer_the_title")`, and fire that one.',
    ),
    "FireCoreHookOwnPrefix": (
        9,
        "CoreHooks.savePost",
        "WPHX7125: `CoreHooks.savePost.fire` fires `save_post`, a hook of WordPress. Fix: Declare a hook of the "
        'plugin with `Hook.declareAction("save_own_post")`, and fire that one.',
    ),
    # WordPress builds these names when it fires them: "save_post_{$post->post_type}", "widget_{$this->id_base}_instance".
    "FireDynamicCoreHook": (
        10,
        "product",
        "WPHX7125: `FireDynamicCoreHook.product.fire` fires `save_post_product`, a hook that WordPress fires as "
        "`save_post_*`, with its own values for `*`. Fix: Declare a hook of the plugin after you change `projectId` in "
        "`wordpress-hx.json`, because WordPress can fire every name that starts with `save_post_`.",
    ),
    "FireDynamicCoreFilter": (
        10,
        "perPage",
        "WPHX7125: `FireDynamicCoreFilter.perPage.apply` fires `widget_text_instance`, a hook that WordPress fires as "
        "`widget_*_instance`, with its own values for `*`. Fix: Declare a hook of the plugin with "
        '`Hook.declareFilter("widget_text_event")`, and fire that one.',
    ),
    "FireNameIsPrefix": (
        9,
        "sent",
        "WPHX7125: `FireNameIsPrefix.sent.fire` fires `hook_tracer_`, which is only the prefix of this plugin's hooks, without "
        'a name after it. Fix: Declare a hook of the plugin with `Hook.declareAction("hook_tracer_event")`, and fire that one.',
    ),
    "FireInEditor": (
        10,
        "opened.fire(7)",
        "WPHX7126: `negative.editor.FiringPanel` fires `hook_tracer_opened`, but the editor package `negative.editor` runs in the "
        "browser, where no PHP hook can run. Fix: Fire the hook in server code, such as the handler of a route that the editor "
        "code calls.",
    ),
    # One name, two declarations: the second use in the source is refused, fired or registered.
    "FireDeclaredTwice": (
        11,
        "sent",
        "WPHX7110: `hook_tracer_sent` is declared twice, by `negative.FireDeclaredTwice.alsoSent` and "
        "`negative.FireDeclaredTwice.sent`; one hook has one contract. Fix: Use `negative.FireDeclaredTwice.alsoSent` "
        "instead of `negative.FireDeclaredTwice.sent`.",
    ),
    "FireAfterRegistration": (
        14,
        "alsoSent",
        "WPHX7110: `hook_tracer_sent` is declared twice, by `negative.FireAfterRegistration.sent` and "
        "`negative.FireAfterRegistration.alsoSent`; one hook has one contract. Fix: Use `negative.FireAfterRegistration.sent` "
        "instead of `negative.FireAfterRegistration.alsoSent`.",
    ),
    "FireBeforeRegistration": (
        14,
        "sent",
        "WPHX7110: `hook_tracer_sent` is declared twice, by `negative.FireBeforeRegistration.alsoSent` and "
        "`negative.FireBeforeRegistration.sent`; one hook has one contract. Fix: Use `negative.FireBeforeRegistration.alsoSent` "
        "instead of `negative.FireBeforeRegistration.sent`.",
    ),
    "FireOtherPluginHook": (
        9,
        "orderPaid",
        "WPHX7125: `FireOtherPluginHook.orderPaid.fire` fires `woocommerce_payment_complete`, which does not start with "
        "`hook_tracer_`, so it is not a hook of this plugin. Fix: Declare a hook of the plugin with "
        '`Hook.declareAction("hook_tracer_woocommerce_payment_complete")`, and fire that one.',
    ),
    "FireLocalVariable": (
        10,
        "hook",
        "WPHX7104: `apply` is called on `hook`, not on the static field that declares the hook, so its name is not known when "
        "the plugin is built. Fix: Replace `hook` with the field that `Hook.declareFilter` initializes, such as `Shop.badge`.",
    ),
    "DeclaredKindMismatch": (
        6,
        'Hook.declareAction("hook_tracer_badge")',
        "WPHX7101: `Hook.declareAction` initializes a `FilterHook` field. Fix: Replace `Hook.declareAction` with "
        "`Hook.declareFilter`.",
    ),
    "DeclaredCallbackMismatch": (
        8,
        "decorate",
        "WPHX7036: `Hook.filter` callback `negative.DeclaredCallbackMismatch.decorate` parameter `count` has type "
        "`String`, but `hook_tracer_badge` passes `count:Int` at position 2. Fix: Change the type of `count` to `Int`.",
    ),
    "DeclaredDuplicateRegistration": (
        11,
        "Hook.filter(badge, NegativeTitles.decorate, Priority.Default)",
        "WPHX7102: `negative.NegativeTitles.decorate` is already registered on `hook_tracer_badge` at priority `10`; "
        "WordPress keeps one entry per callback and priority. Fix: Remove this registration of "
        "`negative.NegativeTitles.decorate`.",
    ),
    "DeclaredTwice": (
        10,
        "sameBadge",
        "WPHX7110: `hook_tracer_badge` is declared twice, by `negative.DeclaredTwice.badge` and "
        "`negative.DeclaredTwice.sameBadge`; one hook has one contract. Fix: Use "
        "`negative.DeclaredTwice.badge` instead of `negative.DeclaredTwice.sameBadge`.",
    ),
    # Generated core contracts (wordpresshx.CoreHooks): a plugin may replace
    # one with its own declaration (fixture.redeclared.Site), but only as the
    # hook's own kind.
    "CoreDeclaredOtherKind": (
        6,
        '"save_post"',
        "WPHX7101: `Hook.declareFilter` declares `save_post`, which is a WordPress action. Fix: Replace "
        "`Hook.declareFilter` with `Hook.declareAction`.",
    ),
    # allowed_block_types is fired with apply_filters_deprecated, so it has no
    # contract and may be declared, but only as the filter it is.
    "CoreUncontractedKind": (
        6,
        '"allowed_block_types"',
        "WPHX7101: `Hook.declareAction` declares `allowed_block_types`, which is a WordPress filter; an action would "
        "make `apply_filters` return `null`. Fix: Replace `Hook.declareAction` with `Hook.declareFilter`.",
    ),
    # A filter whose value the docblock types as string[] is never a String,
    # Int or Bool, so no declaration of it can match.
    "CoreRefusedFilter": (
        6,
        '"body_class"',
        "WPHX7108: `body_class` cannot be declared: WordPress 7.0 documents its filtered value as `string[]`, which is "
        "never a `String`, `Int` or `Bool`. Fix: Remove this declaration of `body_class`.",
    ),
    "CoreTooManyArguments": (
        8,
        "saved",
        "WPHX7033: `Hook.action` callback `negative.CoreTooManyArguments.saved` takes 4 parameters, but "
        "`CoreHooks.savePost` passes at most 3 arguments to `save_post`: `(postId:Int, post:HookPost, update:Bool)`. Fix: Remove `before` from "
        "`negative.CoreTooManyArguments.saved`.",
    ),
    "CoreKindMismatch": (
        7,
        "CoreHooks.theContent",
        "WPHX7101: `Hook.action` registers `the_content`, which is a filter. Fix: Replace `Hook.action` with "
        "`Hook.filter`.",
    ),
    "CoreWrongArgumentType": (
        7,
        "closed",
        "WPHX7036: `Hook.filter` callback `negative.CoreWrongArgumentType.closed` parameter `postId` has type `String`, "
        "but `comments_open` passes `postId:Int` at position 2. Fix: Change the type of `postId` to `Int`.",
    ),
    # The adapter reports a mismatch with _doing_it_wrong(), which fires all,
    # doing_it_wrong_run and doing_it_wrong_trigger_error: a callback on one of
    # them would report into itself until PHP runs out of memory.
    "DeclaredUndeclarable": (
        7,
        '"doing_it_wrong_run"',
        "WPHX7108: `doing_it_wrong_run` fires inside `_doing_it_wrong()`, with which the generated PHP reports a "
        "mismatched call, so a callback on it would run inside its own report without end. Fix: Remove this declaration "
        "of `doing_it_wrong_run`.",
    ),
    # Only the hook type's constructor is read: a helper given "helper" could
    # return a reference to another hook.
    "DeclaredHelperInitializer": (
        7,
        'public static final probe:FilterHook<(label:String) -> String> = named("helper");',
        "WPHX7105: Hook field `probe` is not initialized with `Hook.declareFilter` and a literal hook name, so its hook "
        "is not known while wphx builds. Fix: Initialize `probe` with a declaration that names the hook in quotes, such as "
        '`Hook.declareFilter("woocommerce_get_price_html")`.',
    ),
    # A declared contract is the author's word, not WordPress's.
    "DeclaredTooManyArguments": (
        8,
        "decorate",
        "WPHX7033: `Hook.filter` callback `negative.DeclaredTooManyArguments.decorate` takes 2 parameters, but the "
        "contract declared by `negative.DeclaredTooManyArguments.badge` passes at most 1 argument to "
        "`hook_tracer_badge`: `(label:String)`. Fix: Remove `count` from `negative.DeclaredTooManyArguments.decorate`.",
    ),
    # A hook field of an abstract is named as it is written, not by the class that Haxe generates for the abstract
    # (negative._DeclaredInAbstract.ShopHooks_Impl_).
    "DeclaredInAbstract": (
        11,
        "paid",
        "WPHX7033: `Hook.action` callback `negative.DeclaredInAbstract.paid` takes 2 parameters, but the contract "
        "declared by `negative.ShopHooks.orderPaid` passes at most 1 argument to `woocommerce_payment_complete`: "
        "`(orderId:Int)`. Fix: Remove `total` from `negative.DeclaredInAbstract.paid`.",
    ),
    # A reference made with @:privateAccess instead of Hook.declareFilter gets
    # the same checks where it is registered.
    "DeclaredBypass": (
        9,
        "price",
        "WPHX7041: Argument `amount` of the `hook_tracer_price` contract has type `Float`, which the generated PHP "
        "cannot pass. Fix: Change `Float` to `String`, `Int`, `Bool` or `HookPost`.",
    ),
    "HooksNotArray": (
        9,
        "registrations",
        "WPHX7023: `hooks` is `registrations`, not an array literal. Fix: Write `hooks` as an array literal in the call, "
        "such as `hooks: [Hook.filter(CoreHooks.theTitle, Titles.decorate)]`.",
    ),
    "CallbackSecondaryClass": (
        7,
        "TitleHelper.decorate",
        "WPHX7029: `Hook.filter` callback `negative.TitleHelper.decorate` is in `TitleHelper`, which is not the main "
        "class of its module `negative.CallbackSecondaryClass`. Fix: Move the class `TitleHelper` into its own file, "
        "`TitleHelper.hx`.",
    ),
    "CallbackTypeParameter": (
        6,
        "decorate",
        "WPHX7030: `Hook.filter` callback `negative.CallbackTypeParameter.decorate` has the type parameters `<T>`. Fix: "
        "Remove the type parameters from `negative.CallbackTypeParameter.decorate`.",
    ),
    "CallbackUntypedParameter": (
        7,
        "decorate",
        "WPHX7040: `Hook.filter` callback `negative.CallbackUntypedParameter.decorate` parameter `title` has no "
        "written type. Fix: Write the parameter types and the return type of "
        "`negative.CallbackUntypedParameter.decorate`.",
    ),
    "CallbackVariable": (
        6,
        "decorate",
        "WPHX7026: `Hook.filter` callback `negative.CallbackVariable.decorate` is a variable, not a method. Fix: Declare "
        "the callback as a named `public static function` and pass its name.",
    ),
    "HookFieldNotHook": (
        8,
        "title",
        "WPHX7104: `Hook.filter` names its hook with `title`, of type `String`, not an `ActionHook` or `FilterHook` "
        "field. Fix: Replace `title` with a hook field, such as `CoreHooks.theContent` or a field that "
        "`Hook.declareFilter` initializes.",
    ),
    "DeclaredNameNotLiteral": (
        8,
        "NAME",
        "WPHX7008: `Hook.declareFilter` hook name is `NAME`, not a string literal. Fix: Write it as a string literal in "
        'quotes, such as `Hook.declareFilter("woocommerce_get_price_html")`.',
    ),
    "DeclaredNotFunction": (
        6,
        'Hook.declareFilter("hook_tracer_badge")',
        "WPHX7111: The `hook_tracer_badge` contract is `String`, not a function type. Fix: Write the contract as a "
        "function type, such as `(html:String) -> String`.",
    ),
    "DeclaredArgumentTwice": (
        6,
        'Hook.declareFilter("hook_tracer_badge")',
        "WPHX7113: The `hook_tracer_badge` contract has two arguments named `label`. Fix: Rename one of the two `label` "
        "arguments.",
    ),
    "DeclaredOptionalArgument": (
        6,
        'Hook.declareAction("woocommerce_payment_complete")',
        "WPHX7114: Argument `paid` of the `woocommerce_payment_complete` contract is optional, but a contract lists only "
        "the arguments that every call passes. Fix: Remove `paid` and the arguments after it from the contract.",
    ),
    "DeclaredFilterWithoutValue": (
        6,
        'Hook.declareFilter("hook_tracer_badge")',
        "WPHX7115: The `hook_tracer_badge` contract takes no arguments, but a filter passes its filtered value first. "
        "Fix: Add the filtered value as the first argument, such as `(value:String) -> String`.",
    ),
    "OutsidePlugin": (
        7,
        "Hook.action(Hooks.init, boot)",
        "WPHX7025: `Hook.action` is called outside the `hooks` of `WordPress.plugin`, so it registers nothing. Fix: Move "
        "this `Hook.action` call into the `hooks` array of `WordPress.plugin`.",
    ),
    "EntryNotRegistration": (8, "registrations", ONE_CALL.format("registrations")),
    "LambdaEntry": (6, "() -> Hook.filter(Hooks.theTitle, decorate)", ONE_CALL.format("() -> Hook.filter(Hooks.theTitle, decorate)")),
    "TernaryEntry": (
        6,
        "false ? Hook.filter(Hooks.theTitle, decorate) : null",
        ONE_CALL.format("false ? Hook.filter(Hooks.theTitle, decorate) : null"),
    ),
    # The block on one line, its line breaks and tabs written as \n and \t, cut after 60 characters.
    "BlockEntry": (8, "lines 8-11", ONE_CALL.format('{\\n\\ttrace("registering");\\n\\tHook.filter(Hooks.theTitle, de...')),
    # Exactly 60 characters, so not cut.
    "WrappedEntry": (
        6,
        "NegativeTitles.action(Hook.filter(Hooks.theTitle, decorate))",
        ONE_CALL.format("NegativeTitles.action(Hook.filter(Hooks.theTitle, decorate))"),
    ),
    "SuperglobalParameter": (
        6,
        "decorate",
        "WPHX7035: `Hook.filter` callback `negative.SuperglobalParameter.decorate` parameter `_GET` has the name of the "
        "PHP superglobal `$_GET`, which PHP does not allow as a parameter name. Fix: Rename `_GET`, such as to `get`.",
    ),
    "OutsideSourceRoot": (
        6,
        "StringTools.trim",
        "WPHX7061: `Hook.filter` callback `StringTools.trim` is declared outside the project's source root `src`. "
        "Fix: Use a function or class declared under `src` in place of `StringTools.trim`.",
    ),
    # REST routes: Rest.get(path, permission, handler). WordPress 5.5+ reports a
    # route without permission_callback; each {value} of the path template
    # reaches the handler parameter of the same name.
    "RouteMissingPermission": (
        7,
        'Rest.get("/todos/{id}", NegativeTodos.show)',
        "WPHX7202: `Rest.get` route `GET hook-tracer/v1/todos/{id}` declares no permission. Fix: Pass `Public` or "
        '`UserCan` as the second argument, such as `Rest.get("/todos/{id}", UserCan(EditPosts), NegativeTodos.show)`.',
    ),
    "RouteObjectForm": (
        9,
        "lines 9-13",
        "WPHX7201: `Rest.get` is given the object `{path, permission, handler}` in place of its arguments. Fix: Pass "
        'the path, the permission and the handler as three arguments, such as `Rest.get("/todos/{id}", Public, '
        'NegativeTodos.show)`.',
    ),
    # Only the editor package sends requests to the plugin's own routes.
    "RestCallInServerCode": (
        11,
        "Rest.call(NegativeTodos.show, {id: 1})",
        "WPHX7244: `Rest.call` is in code that runs on the server, where `negative.NegativeTodos.show` can be called "
        "without a request. Fix: Call `negative.NegativeTodos.show` itself, or move this code into the editor package.",
    ),
    "RouteParameterType": (
        7,
        "show",
        "WPHX7041: `Rest.get` handler `negative.RouteParameterType.show` parameter `id` has type `Float`, which a route "
        "path cannot carry. Fix: Change `Float` to `Int` or `String`.",
    ),
    # A template value without a handler parameter, and a handler parameter
    # without a template value, fail at the side that has the extra name.
    "RouteUnknownPathValue": (
        7,
        '"/todos/{id}/{slug}"',
        "WPHX7217: `Rest.get` path `/todos/{id}/{slug}` names `{slug}`, but `Rest.get` handler "
        "`negative.NegativeTodos.show` takes no parameter `slug`. Fix: Add the parameter `slug:String` to "
        "`negative.NegativeTodos.show`.",
    ),
    "RouteParameterNotInPath": (
        7,
        "show",
        "WPHX7218: `Rest.get` handler `negative.RouteParameterNotInPath.show` parameter `todoId` is not in the path "
        "`/todos`. Fix: Add `{todoId}` to the path, such as `/todos/{todoId}`, or remove the parameter.",
    ),
    "DuplicateRoute": (
        9,
        'Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show)',
        "WPHX7209: `Rest.get` route `GET hook-tracer/v1/todos/{id}` matches the same requests as "
        "`GET hook-tracer/v1/todos/{id}` above, and WordPress calls only the first. Fix: Remove this route, or give it "
        "a method or a path that the route above does not match.",
    ),
    # Two templates that differ only in the value's name match the same requests.
    "DuplicateRouteRenamed": (
        10,
        'Rest.get("/todos/{key}", Public, byKey)',
        "WPHX7209: `Rest.get` route `GET hook-tracer/v1/todos/{key}` matches the same requests as "
        "`GET hook-tracer/v1/todos/{id}` above, and WordPress calls only the first. Fix: Remove this route, or give it "
        "a method or a path that the route above does not match.",
    ),
    # Two patterns that WordPress keeps apart, but one name in the REST client, which must not depend on the order.
    "RouteNamedTwice": (
        10,
        'Rest.get("/todos/{id:[a-z-]+}", Public, bySlug)',
        "WPHX7243: `Rest.get` route `GET hook-tracer/v1/todos/{id:[a-z-]+}` has the same method and value names as "
        "`GET hook-tracer/v1/todos/{id:\\d+}` above, so the REST client would have one name, `GET /todos/{id}`, for both. "
        "Fix: Rename a value of `/todos/{id}` and its handler parameter in one of the two routes.",
    ),
    # The options of a route: its ability is written in place, with a name and two texts, and never open to agents without a permission.
    "AbilityOptionsNotObject": (
        8,
        "shared",
        "WPHX7012: `Rest.get` options are `shared`, not an object literal. Fix: Write the options as an object "
        'literal in the call, such as `{ability: {name: "...", label: "...", description: "..."}}`.',
    ),
    "AbilityNotObject": (
        8,
        "shared",
        "WPHX7012: `ability` is `shared`, not an object literal. Fix: Write the options as an object literal in "
        'the call, such as `ability: {name: "...", label: "...", description: "..."}`.',
    ),
    "AbilityRouteOption": (
        9,
        '{name: "find-todo"}',
        "WPHX7007: `Rest.get` has no option `abilty`. Fix: Rename `abilty` to `ability`, or remove it.",
    ),
    "AbilityUnknownOption": (
        14,
        "true",
        "WPHX7007: `ability` has no option `showInrest`. Fix: Rename `showInrest` to `showInRest`, or remove it.",
    ),
    "AbilityWithoutName": (
        9,
        '{label: "Find a todo", description: "Returns the todo with this id."}',
        "WPHX7261: `ability` has no `name`. Fix: Add `name`: a verb and a noun for what `GET "
        "hook-tracer/v1/todos/{id}` does, such as `find-recipe`; the plugin's slug is added in front.",
    ),
    "AbilityWithoutLabel": (
        9,
        '{name: "find-todo", description: "Returns the todo with this id."}',
        "WPHX7261: `ability` has no `label`. Fix: Add `label`: a short name for people for what `GET "
        "hook-tracer/v1/todos/{id}` does.",
    ),
    "AbilityWithoutDescription": (
        9,
        '{name: "find-todo", label: "Find a todo"}',
        "WPHX7261: `ability` has no `description`. Fix: Add `description`: one sentence that says what `GET "
        "hook-tracer/v1/todos/{id}` returns and when to call it.",
    ),
    "AbilityNameNotLiteral": (
        11,
        "written",
        "WPHX7008: `ability` `name` is `written`, not a string literal. Fix: Write it as a string literal in "
        'quotes, such as `name: "..."`.',
    ),
    "AbilityLabelInterpolated": (
        12,
        "'Find a ${kind}'",
        "WPHX7008: `ability` `label` is `'Find a ${kind}'`, not a string literal. Fix: Write it as a string "
        'literal in quotes, such as `label: "..."`.',
    ),
    "AbilityDescriptionNotLiteral": (
        13,
        '"Returns " + written',
        'WPHX7008: `ability` `description` is `"Returns " + written`, not a string literal. Fix: Write it as a '
        'string literal in quotes, such as `description: "..."`.',
    ),
    "AbilityTextInvalid": (
        12,
        '"100% done"',
        "WPHX7262: `ability` `label` `100% done` has `% d`, which translation tools read as a placeholder. Fix: "
        "Write `label` as one line of text without a space at either end, and a percent sign as a word, such as "
        "`100 percent done`.",
    ),
    "AbilityTextEmpty": (
        13,
        '""',
        "WPHX7262: `ability` `description` `` is empty. Fix: Write `description` as one line of text without a "
        "space at either end, and a percent sign as a word, such as `100 percent done`.",
    ),
    "AbilityNameInvalid": (
        11,
        '"hook-tracer/find"',
        "WPHX7263: `ability` `name` `hook-tracer/find` is not lowercase words joined by hyphens. Fix: Rename it "
        "to `find`; the plugin's slug is added in front.",
    ),
    "AbilityNameCapitals": (
        11,
        '"findTodo_byId"',
        "WPHX7263: `ability` `name` `findTodo_byId` is not lowercase words joined by hyphens. Fix: Rename it to "
        "`find-todo-by-id`; the plugin's slug is added in front.",
    ),
    "AbilityNameTwice": (
        18,
        '"find-todo"',
        "WPHX7264: The ability of `GET hook-tracer/v1/jobs/{id}` has the name `find-todo`, as the ability of "
        "`GET hook-tracer/v1/todos/{id}` above. Fix: Give one of the two abilities another `name`.",
    ),
    "PublicAbilityInRest": (
        14,
        "true",
        "WPHX7265: `GET hook-tracer/v1/todos/{id}` is `Public`, and its ability sets `showInRest`, which would "
        "let agents call it without a permission check. Fix: Remove `showInRest`, or give the route a permission "
        "such as `UserCan(Read)`, which also closes the route to visitors.",
    ),
    "PublicAbilityInMcp": (
        14,
        "true",
        "WPHX7265: `GET hook-tracer/v1/todos/{id}` is `Public`, and its ability sets `showInMcp`, which would "
        "let agents call it without a permission check. Fix: Remove `showInMcp`, or give the route a permission "
        "such as `UserCan(Read)`, which also closes the route to visitors.",
    ),
    "ReadAbilityDestructive": (
        14,
        "true",
        "WPHX7266: `GET hook-tracer/v1/todos/{id}` is a `GET` route, so its ability only reads, but it sets "
        "`destructive`. Fix: Remove `destructive`, or declare the route with a write call such as `Rest.delete`.",
    ),
    "AbilityFlagNotLiteral": (
        14,
        "open",
        "WPHX7267: `ability` `showInRest` is `open`, not the literal `true` or `false`. Fix: Write `showInRest: "
        "true` or `showInRest: false`.",
    ),
    "AbilityRegisterCollision": (
        9,
        "Register_Abilities",
        "WPHX7031: `negative.AbilityRegisterCollision.Register_Abilities` has the name of `register_abilities`, "
        "a method that the generated PHP declares for the plugin's abilities, and PHP method names ignore case. "
        "Fix: Rename `negative.AbilityRegisterCollision.Register_Abilities`, such as to `registerAbilities`.",
    ),
    "AbilityRunCollision": (
        9,
        "run_ability_find_todo",
        "WPHX7031: `negative.AbilityRunCollision.run_ability_find_todo` has the name of `run_ability_find_todo`, "
        "a method that the generated PHP declares for the plugin's abilities. Fix: Rename "
        "`negative.AbilityRunCollision.run_ability_find_todo`, such as to `runAbilityFindTodo`.",
    ),
    # WordPress calls the first route that matches: a later route that an
    # earlier template matches entirely never runs.
    # Write routes: a JSON body only in a parameter named body, after the path
    # values, of a record type with a JSON shape, and not on a GET route.
    "RouteBodyOnGet": (
        8,
        "find",
        "WPHX7222: `Rest.get` handler `negative.RouteBodyOnGet.find` takes `body`, but a `GET` request sends no JSON "
        "body. Fix: Declare the route with `Rest.post`, or another write call.",
    ),
    "RouteBodyNotRecord": (
        8,
        "add",
        "WPHX7223: `Rest.post` handler `negative.RouteBodyNotRecord.add` parameter `body` has type `String`, not a "
        "record. Fix: Change the type of `body` in `negative.RouteBodyNotRecord.add` to a record of the fields that "
        "the request sends, such as `{final value:String;}`.",
    ),
    "RouteRecordNotBody": (
        8,
        "add",
        "WPHX7224: `Rest.post` handler `negative.RouteRecordNotBody.add` parameter `note` has the record type "
        "`negative.NegativeNote` and is not in the path `/notes`; only the parameters named `body` and `query` take "
        "the JSON body and the query string. Fix: Rename `note` to `body`.",
    ),
    # A GET route has no body, so its one record parameter is the query.
    "RouteRecordNotQuery": (
        8,
        "find",
        "WPHX7224: `Rest.get` handler `negative.RouteRecordNotQuery.find` parameter `filter` has the record type "
        "`negative.NegativeNote` and is not in the path `/notes`; only the parameter named `query` takes the query "
        "string. Fix: Rename `filter` to `query`.",
    ),
    # Typed query values: a record of String, Int, Bool and enum abstract
    # fields in the parameter named query, after the path values and before
    # the body, on any route.
    "RouteQueryNotRecord": (
        8,
        "find",
        "WPHX7230: `Rest.get` handler `negative.RouteQueryNotRecord.find` parameter `query` has type `String`, not a "
        "record. Fix: Change the type of `query` in `negative.RouteQueryNotRecord.find` to a record of the values that "
        "the query string sends, such as `{final ?value:String;}`.",
    ),
    "RouteQueryEmptyRecord": (
        8,
        "find",
        "WPHX7229: `Rest.get` handler `negative.RouteQueryEmptyRecord.find` parameter `query` is a record without "
        "fields, so the request could send nothing in it. Fix: Remove `query`, or add a field to its record.",
    ),
    "RouteQueryFloat": (
        8,
        "find",
        "WPHX7231: `Rest.get` handler `negative.RouteQueryFloat.find` query field `min` has type `Float`, which "
        "WordPressHx does not read from a query string yet. Fix: Change `min` to a `String`, `Int`, `Bool` or enum "
        "abstract; for a list, take one `String` such as `?min=1,2` and split it in the handler.",
    ),
    "RouteQueryArray": (
        8,
        "find",
        "WPHX7231: `Rest.get` handler `negative.RouteQueryArray.find` query field `ids` has type `Array<Int>`, which "
        "WordPressHx does not read from a query string yet. Fix: Change `ids` to a `String`, `Int`, `Bool` or enum "
        "abstract; for a list, take one `String` such as `?ids=1,2` and split it in the handler.",
    ),
    "RouteQueryNullableField": (
        8,
        "find",
        "WPHX7039: `Rest.get` handler `negative.RouteQueryNullableField.find` query field `page` has type `Null<Int>`, "
        "which may be null; a query value that the request may leave out is written `?page:Int`. Fix: Change "
        "`Null<Int>` to `Int`.",
    ),
    # @:default is for query values: a body field that the request leaves out is missing, or null when it is optional.
    "RouteBodyDefault": (
        8,
        "add",
        "WPHX7239: `Rest.post` handler `negative.RouteBodyDefault.add` body field `pinned` has a `@:default`, but only a "
        "query field has one: a body field that the request leaves out is missing, or null when it is written `?pinned`. "
        "Fix: Remove the default of `pinned`.",
    ),
    # Metadata without the colon is not @:default, and would leave the field required.
    "RouteBodyDefaultNoColon": (
        8,
        "add",
        "WPHX7239: `Rest.post` handler `negative.RouteBodyDefaultNoColon.add` body field `pinned` has `@default(false)`, "
        "but only a query field has a default, written `@:default`: a body field that the request leaves out is missing, "
        "or null when it is written `?pinned`. Fix: Remove the default of `pinned`.",
    ),
    "RouteQueryDefaultNoColon": (
        8,
        "find",
        "WPHX7240: `Rest.get` handler `negative.RouteQueryDefaultNoColon.find` query field `page` has `@default(1)`, "
        "without the colon of `@:default`, which WordPressHx does not read, so the request would have to send `page`. "
        "Fix: Write `@:default(1)`.",
    ),
    # WordPress registers one schema per name for the path, the query string and the body.
    "RouteQueryFieldNamedLikePath": (
        8,
        "find",
        "WPHX7232: `Rest.get` handler `negative.RouteQueryFieldNamedLikePath.find` query field `id` has the name of the "
        "path value `{id}`, but WordPress checks a path value and a query value of one name against one schema. Fix: "
        "Rename the field `id` of the query record, such as to `idFilter`.",
    ),
    "RouteQueryFieldNamedLikeBody": (
        8,
        "add",
        "WPHX7233: `Rest.post` handler `negative.RouteQueryFieldNamedLikeBody.add` query field `dryRun` has the name of "
        "the body field `dryRun`, and WordPress checks a body field of that name against the query value's schema "
        "before the route runs. Fix: Rename the field `dryRun` of the query record or of the body record.",
    ),
    # WordPress reads _fields, _method, _wpnonce and the other names that start with _, and rest_route, itself.
    "RouteQueryReservedName": (
        8,
        "find",
        "WPHX7234: `Rest.get` handler `negative.RouteQueryReservedName.find` query field `_fields` has a name that "
        "WordPress reads from the query string itself, as it reads `rest_route` and every name that starts with `_`. "
        "Fix: Rename the field `_fields`, such as to `fields`.",
    ),
    "RouteQueryDefaultWrongType": (
        8,
        "find",
        "WPHX7235: `Rest.get` handler `negative.RouteQueryDefaultWrongType.find` query field `page` has the default "
        '`"1"`, which is not a decimal `Int` literal from -2147483648 to 2147483647. Fix: Write the default of `page` as '
        "one value of its type, such as `0`.",
    ),
    "RouteQueryDefaultTooLarge": (
        8,
        "find",
        "WPHX7235: `Rest.get` handler `negative.RouteQueryDefaultTooLarge.find` query field `page` has the default "
        "`2147483648`, which is not a decimal `Int` literal from -2147483648 to 2147483647. Fix: Write the default of "
        "`page` as one value of its type, such as `0`.",
    ),
    # A qualified constant must name the field's own abstract, by its name or its path.
    "RouteQueryDefaultQualified": (
        8,
        "find",
        "WPHX7235: `Rest.get` handler `negative.RouteQueryDefaultQualified.find` query field `tone` has the default "
        "`nowhere.Tone.Warm`, which is not the name of a constant of `negative.Tone`. Fix: Write the default of `tone` "
        "as one value of its type, such as `Warm`.",
    ),
    "RouteQueryDefaultNotConstant": (
        8,
        "find",
        "WPHX7235: `Rest.get` handler `negative.RouteQueryDefaultNotConstant.find` query field `tone` has the default "
        "`Hot`, which is not the name of a constant of `negative.Tone`. Fix: Write the default of `tone` as one value "
        "of its type, such as `Warm`.",
    ),
    "RouteQueryDefaultOptional": (
        8,
        "find",
        "WPHX7236: `Rest.get` handler `negative.RouteQueryDefaultOptional.find` query field `page` has a `@:default` "
        "and is optional, but the handler reads the default, never null, when the request leaves it out. Fix: Remove "
        "the `?` of `page`, or remove its `@:default` to read null.",
    ),
    "RouteQueryBeforePathValue": (
        8,
        "find",
        "WPHX7237: `Rest.get` handler `negative.RouteQueryBeforePathValue.find` takes `query` before the path value "
        "`id`, but the path values come first. Fix: Move `query` after `id`.",
    ),
    "RouteQueryAfterBody": (
        8,
        "add",
        "WPHX7237: `Rest.post` handler `negative.RouteQueryAfterBody.add` takes `query` after `body`, but the query "
        "values come before the body. Fix: Move `query` before `body`.",
    ),
    "RouteRecordBesideQuery": (
        8,
        "find",
        "WPHX7238: `Rest.get` handler `negative.RouteRecordBesideQuery.find` parameter `filter` has the record type "
        "`negative.Filter`, but the request has one query string, which `query` already takes. Fix: Move the fields "
        "of `filter` into the record of `query`.",
    ),
    "RouteQueryPathValue": (
        8,
        "find",
        "WPHX7228: `Rest.get` handler `negative.RouteQueryPathValue.find` parameter `filter` has the record type "
        "`negative.NegativeNote`, and the path `/notes/{query}` names `{query}`, so no parameter can take the name "
        "`query` that receives the query string. Fix: Rename the path value `{query}` and its parameter, such as to "
        "`{queryId}`.",
    ),
    "RouteQueryOptionalParameter": (
        8,
        "find",
        "WPHX7034: `Rest.get` handler `negative.RouteQueryOptionalParameter.find` parameter `query` is optional, but "
        "the generated PHP always passes the query values. Fix: Remove the `?` or the default value of `query`.",
    ),
    "RouteQueryNullable": (
        8,
        "find",
        "WPHX7039: `Rest.get` handler `negative.RouteQueryNullable.find` parameter `query` has type "
        "`Null<negative.NegativeNote>`, which may be null, but the generated PHP always passes the query values. Fix: "
        "Change `Null<negative.NegativeNote>` to `negative.NegativeNote`.",
    ),
    # Where that fix cannot be followed: the handler already takes body, or the path names {body}.
    "RouteRecordBesideBody": (
        12,
        "add",
        "WPHX7227: `Rest.post` handler `negative.RouteRecordBesideBody.add` parameter `tagging` has the record type "
        "`negative.Tagging`, but the request sends one JSON body, which `body` already takes. Fix: Move the fields of "
        "`tagging` into the record of `body`.",
    ),
    "RouteBodyPathValue": (
        8,
        "save",
        "WPHX7228: `Rest.put` handler `negative.RouteBodyPathValue.save` parameter `note` has the record type "
        "`negative.NegativeNote`, and the path `/notes/{body}` names `{body}`, so no parameter can take the name `body` "
        "that receives the JSON body. Fix: Rename the path value `{body}` and its parameter, such as to `{bodyId}`.",
    ),
    "RouteBodyBeforePathValue": (
        8,
        "save",
        "WPHX7225: `Rest.put` handler `negative.RouteBodyBeforePathValue.save` takes `body` before the path value "
        "`id`, but the path values come first. Fix: Move `body` after `id`.",
    ),
    "RouteBodyFloat": (
        13,
        "record",
        "WPHX7041: `Rest.post` handler `negative.RouteBodyFloat.record` body field `value` has type `Float`, which a "
        "JSON body cannot carry. Fix: Change `Float` to `String`, `Int`, `Bool`, an enum abstract over `String` or "
        "`Int`, a record or an `Array`.",
    ),
    # A PostDate goes out in an answer, not in with a request: the handler says whose clock a text is on.
    "RouteBodyPostDate": (
        13,
        "record",
        "WPHX7041: `Rest.post` handler `negative.RouteBodyPostDate.record` body field `day` has type `PostDate`, which a "
        "JSON body cannot carry. Fix: Change `PostDate` to `String`, `Int`, `Bool`, an enum abstract over `String` or "
        "`Int`, a record or an `Array`.",
    ),
    "RouteBodyNestedOptional": (
        12,
        "move",
        "WPHX7047: `Rest.patch` handler `negative.RouteBodyNestedOptional.move` body field `to` field `shelf` is "
        "optional, but only a field of `body` itself may be optional. Fix: Remove the `?` or `@:optional` of `shelf`.",
    ),
    "RouteBodyNullable": (
        8,
        "add",
        "WPHX7039: `Rest.post` handler `negative.RouteBodyNullable.add` parameter `body` has type "
        "`Null<negative.NegativeNote>`, which may be null, but the generated PHP always passes the decoded body. Fix: "
        "Change `Null<negative.NegativeNote>` to `negative.NegativeNote`.",
    ),
    "RouteBodyOptionalParameter": (
        8,
        "add",
        "WPHX7034: `Rest.post` handler `negative.RouteBodyOptionalParameter.add` parameter `body` is optional, but the "
        "generated PHP always passes the decoded body. Fix: Remove the `?` or the default value of `body`.",
    ),
    "RouteBodyEmptyRecord": (
        8,
        "ping",
        "WPHX7229: `Rest.post` handler `negative.RouteBodyEmptyRecord.ping` parameter `body` is a record without "
        "fields, so the request could send nothing in it. Fix: Remove `body`, or add a field to its record.",
    ),
    "RouteBodyRecursive": (
        13,
        "add",
        "WPHX7049: `Rest.post` handler `negative.RouteBodyRecursive.add` takes `negative.Outline`, which contains "
        "`negative.Outline` at body field `children` item. Fix: Use a flat `Array` whose items name their parent by "
        "ID, instead of nesting `negative.Outline` in itself.",
    ),
    # WordPress applies a path value's schema to a body field of the same name.
    "RouteBodyFieldNamedLikePath": (
        12,
        "rename",
        "WPHX7226: `Rest.put` handler `negative.RouteBodyFieldNamedLikePath.rename` body field `id` has the name of the "
        "path value `{id}`, and WordPress checks a body field of that name against the path value's schema before the "
        "route runs. Fix: Rename the field `id` of the body record.",
    ),
    # Routes hide each other only with the same method. WordPress keeps the
    # routes of one pattern in the place of the first, so a later route can
    # hide one declared between them.
    "RouteSameMethodTwice": (
        11,
        'Rest.post("/notes", UserCan(EditOthersPosts), add)',
        "WPHX7209: `Rest.post` route `POST hook-tracer/v1/notes` matches the same requests as "
        "`POST hook-tracer/v1/notes` above, and WordPress calls only the first. Fix: Remove this route, or give it "
        "a method or a path that the route above does not match.",
    ),
    # The third route joins the first route's pattern, so WordPress calls it, not the second.
    "RouteDuplicateJoined": (
        11,
        'Rest.post("/notes/{id}", UserCan(EditPosts), NegativeTodos.show)',
        "WPHX7209: `Rest.post` route `POST hook-tracer/v1/notes/{id}` matches the same requests as "
        "`POST hook-tracer/v1/notes/{key}` above, and WordPress keeps this route with `GET hook-tracer/v1/notes/{id}`, "
        "the first route of its path, so it calls this route and never the one above. Fix: Remove this route, or give "
        "it a method or a path that the route above does not match.",
    ),
    "RouteShadowedDelete": (
        11,
        'Rest.delete("/notes/latest", UserCan(EditPosts), latest)',
        "WPHX7210: `Rest.delete` route `DELETE hook-tracer/v1/notes/latest` is unreachable: "
        "`DELETE hook-tracer/v1/notes/{name}` above matches every request that it matches, and WordPress calls the "
        "first route that matches. Fix: Declare `DELETE hook-tracer/v1/notes/latest` before "
        "`DELETE hook-tracer/v1/notes/{name}`.",
    ),
    "RouteShadowedByPattern": (
        14,
        'Rest.post("/notes/{name}", UserCan(EditPosts), find)',
        "WPHX7210: `Rest.post` route `POST hook-tracer/v1/notes/{name}` makes `POST hook-tracer/v1/notes/latest` "
        "above unreachable: WordPress keeps it with `GET hook-tracer/v1/notes/{name}`, the first route of its path, "
        "and checks it before `POST hook-tracer/v1/notes/latest`, which it matches entirely. Fix: Declare "
        "`POST hook-tracer/v1/notes/latest` before `GET hook-tracer/v1/notes/{name}`.",
    ),
    "RouteEntryNotCall": (
        8,
        "NegativeTodos.show",
        "WPHX7024: `routes` entry `NegativeTodos.show` is not a call of `Rest.get`, `Rest.post`, `Rest.put`, "
        "`Rest.patch` or `Rest.delete`. Fix: Write the entry as one call, such as "
        '`Rest.get("/todos/{id}", UserCan(EditPosts), Todos.show)`.',
    ),
    "RouteShadowed": (
        10,
        'Rest.get("/todos/latest", Public, latest)',
        "WPHX7210: `Rest.get` route `GET hook-tracer/v1/todos/latest` is unreachable: `GET hook-tracer/v1/todos/{name}` "
        "above matches every request that it matches, and WordPress calls the first route that matches. Fix: Declare "
        "`GET hook-tracer/v1/todos/latest` before `GET hook-tracer/v1/todos/{name}`.",
    ),
    "RouteShadowedNumber": (
        10,
        'Rest.get("/todos/7", Public, seven)',
        "WPHX7210: `Rest.get` route `GET hook-tracer/v1/todos/7` is unreachable: `GET hook-tracer/v1/todos/{id}` above "
        "matches every request that it matches, and WordPress calls the first route that matches. Fix: Declare "
        "`GET hook-tracer/v1/todos/7` before `GET hook-tracer/v1/todos/{id}`.",
    ),
    "RouteUnencodableReturn": (
        7,
        "score",
        "WPHX7220: `Rest.get` handler `negative.RouteUnencodableReturn.score` returns `Float`, not a record or an "
        "`Array`. Fix: Change the return type of `negative.RouteUnencodableReturn.score` to a record, such as "
        "`{score:String}`.",
    ),
    # Only a loader's adapter checks a link; an answer holds it as the text that it is.
    "RouteReturnsUrl": (
        9,
        "home",
        "WPHX7041: `Rest.get` handler `negative.RouteReturnsUrl.home` response field `url` has type `ValidatedUrl`, which "
        "a route's answer cannot hold. Fix: Change `ValidatedUrl` to `String`, `Int`, `Bool`, an enum abstract over "
        "`String` or `Int`, a record or an `Array`.",
    ),
    # A response is a record or an Array, which WordPress sends as an object or an array.
    "RouteScalarReturn": (
        7,
        "name",
        "WPHX7220: `Rest.get` handler `negative.RouteScalarReturn.name` returns `String`, not a record or an `Array`. "
        "Fix: Change the return type of `negative.RouteScalarReturn.name` to a record, such as `{name:String}`.",
    ),
    "RouteNullableArray": (
        8,
        "all",
        "WPHX7039: `Rest.get` handler `negative.RouteNullableArray.all` returns `Null<Array<negative.NegativeTodo>>`, "
        "but only a record may be null, which answers 404. Fix: Change `Null<Array<negative.NegativeTodo>>` to "
        "`Array<negative.NegativeTodo>`.",
    ),
    "RouteNestedNullable": (
        7,
        "show",
        "WPHX7039: `Rest.get` handler `negative.RouteNestedNullable.show` response field `note` has type `Null<String>`, "
        "which may be null. Fix: Change `Null<String>` to `String`.",
    ),
    "RouteNestedEmptyRecord": (
        7,
        "show",
        "WPHX7046: `Rest.get` handler `negative.RouteNestedEmptyRecord.show` response field `meta` is a record without "
        "fields, which WordPress would send as `[]`, not as an object. Fix: Add a field to the record.",
    ),
    "RouteArrayItemType": (
        7,
        "scores",
        "WPHX7041: `Rest.get` handler `negative.RouteArrayItemType.scores` response item has type `Float`, which "
        "a route's answer cannot hold. Fix: Change `Float` to `String`, `Int`, `Bool`, an enum abstract over "
        "`String` or `Int`, a record or an `Array`.",
    ),
    "RouteBoolEnumAbstract": (
        13,
        "show",
        "WPHX7042: `Rest.get` handler `negative.RouteBoolEnumAbstract.show` response field `power` has type "
        "`negative.Switch`, an enum abstract over `Bool`. Fix: Change the underlying type of `negative.Switch` to "
        "`String` or `Int`.",
    ),
    # The adapter answers 500 for an enum abstract's value that is none of its
    # constants, so the build refuses a type that admits other values and
    # constants that it cannot read.
    "RouteEnumFromUnderlying": (
        13,
        "show",
        "WPHX7043: `Rest.get` handler `negative.RouteEnumFromUnderlying.show` response field `mood` has type "
        "`negative.Mood`, an enum abstract that converts `from String`, so it can hold a value that is none of its "
        "constants. Fix: Remove `from String` from `negative.Mood`.",
    ),
    "RouteEnumWithoutConstants": (
        10,
        "all",
        "WPHX7045: `Rest.get` handler `negative.RouteEnumWithoutConstants.all` response item has type "
        "`negative.Nothing`, an enum abstract without constants. Fix: Add a constant to `negative.Nothing`.",
    ),
    "RouteEnumComputedConstant": (
        13,
        "show",
        "WPHX7044: `Rest.get` handler `negative.RouteEnumComputedConstant.show` response field `tone` has type "
        "`negative.Tone`, whose constant `Bold` has a value that is not a literal. Fix: Write the value of "
        '`negative.Tone.Bold` as a literal, such as `final Bold = "bold";`.',
    ),
    # A typedef that contains itself would expand without end.
    "RouteRecursiveType": (
        13,
        "tree",
        "WPHX7049: `Rest.get` handler `negative.RouteRecursiveType.tree` answers `negative.Node`, which contains "
        "`negative.Node` at response field `children` item. Fix: Use a flat `Array` whose items name their parent "
        "by ID, instead of nesting `negative.Node` in itself.",
    ),
    # A generic typedef that holds itself with a longer parameter never repeats
    # a type; the depth limit stops it, and the message shows only the start
    # of the place, which repeats one step per level.
    "RouteGrowingType": (
        13,
        "grow",
        "WPHX7049: `Rest.get` handler `negative.RouteGrowingType.grow` answers, at response field `next` item field "
        "`next` item field `next` ..., typedefs nested more than 32 deep. Fix: Use a flat `Array` whose items name "
        "their parent by ID, instead of nesting `negative.Grow` in itself.",
    ),
    # Enum abstracts are admitted in responses only: path values and hook
    # arguments stay String, Int, and Bool.
    "RouteEnumParameter": (
        13,
        "show",
        "WPHX7041: `Rest.get` handler `negative.RouteEnumParameter.show` parameter `shade` has type `negative.Shade`, "
        "which a route path cannot carry. Fix: Change `negative.Shade` to `Int` or `String`.",
    ),
    "DeclaredEnumArgument": (
        12,
        'Hook.declareAction("hook_tracer_shade_changed")',
        "WPHX7041: Argument `shade` of the `hook_tracer_shade_changed` contract has type `negative.Shade`, which the "
        "generated PHP cannot pass. Fix: Change `negative.Shade` to `String`, `Int`, `Bool` or `HookPost`.",
    ),
    "RouteUnencodableField": (
        12,
        "score",
        "WPHX7041: `Rest.get` handler `negative.RouteUnencodableField.score` response field `value` has type "
        "`Float`, which a route's answer cannot hold. Fix: Change `Float` to `String`, `Int`, `Bool`, an enum "
        "abstract over `String` or `Int`, a record or an `Array`.",
    ),
    # Null<Record> answers 404 for null; a second Null has no meaning.
    "RouteNullableTwice": (
        9,
        "show",
        "WPHX7039: `Rest.get` handler `negative.RouteNullableTwice.show` returns `Null<negative.MaybeTodo>`, which is "
        "nullable twice. Fix: Change `Null<negative.MaybeTodo>` to `Null<negative.NegativeTodo>`.",
    ),
    "RouteOutsidePlugin": (
        7,
        'Rest.get("/todos/{id}", Public, NegativeTodos.show)',
        "WPHX7025: `Rest.get` is called outside the `routes` of `WordPress.plugin`, so it registers no route. Fix: Move "
        "this `Rest.get` call into the `routes` array of `WordPress.plugin`.",
    ),
    # PHP 7.4 does not accept a keyword as a part of a namespace name, nor `Self` or `Parent` as a whole one.
    "NamespaceReserved": (
        6,
        'WordPress.plugin({namespace: "Acme\\\\Echo\\\\Press"})',
        "WPHX7019: `namespace` `Acme\\Echo\\Press` has the part `Echo`, a word that PHP reserves. Fix: Set `namespace` to "
        "`Acme\\Echo_\\Press`.",
    ),
    "NamespaceWholeName": (
        6,
        'WordPress.plugin({namespace: "Parent"})',
        "WPHX7019: `namespace` `Parent` is a name that PHP does not accept for a whole namespace. Fix: Set `namespace` to "
        "`Parent_`.",
    ),
    "RouteInvalidNamespace": (
        7,
        '"Todo"',
        "WPHX7212: `restNamespace` `Todo` has the capital letter `T`. Fix: Set `restNamespace` to `todo/v1`.",
    ),
    "RouteVersionlessNamespace": (
        7,
        '"recipes/latest"',
        "WPHX7212: `restNamespace` `recipes/latest` ends with `latest`, not a version such as `v1`. Fix: Set "
        "`restNamespace` to `recipes/v1`.",
    ),
    "RouteCoreNamespace": (
        7,
        '"wp-site-health/v1"',
        "WPHX7213: `restNamespace` `wp-site-health/v1` is a namespace in which WordPress 7.0 registers its own routes. "
        "Fix: Set `restNamespace` to `hook-tracer/v1`.",
    ),
    # Compiled as the plugins wp and oembed (PROJECT_IDS): the default namespace,
    # which the author did not write, is checked where the routes are.
    "RouteDefaultNamespaceWp": (
        8,
        '[Rest.get("/todos/{id}", Public, NegativeTodos.show)]',
        "WPHX7010: The routes would use the REST namespace `wp/v1`, the plugin slug and `/v1`, where WordPress 7.0 "
        'registers its own routes. Fix: Add `restNamespace: "wp-plugin/v1"` to `WordPress.plugin`.',
    ),
    "RouteDefaultNamespaceOembed": (
        8,
        '[Rest.get("/todos/{id}", Public, NegativeTodos.show)]',
        "WPHX7010: The routes would use the REST namespace `oembed/v1`, the plugin slug and `/v1`, where WordPress 7.0 "
        'registers its own routes. Fix: Add `restNamespace: "oembed-plugin/v1"` to `WordPress.plugin`.',
    ),
    "RouteNamespaceWithoutRoutes": (
        7,
        '"todo/v1"',
        "WPHX7011: `WordPress.plugin` sets `restNamespace` to `todo/v1` but declares no routes. Fix: Remove `restNamespace`.",
    ),
    # Text outside braces is literal: a raw PCRE group or an optional value is refused.
    "RouteNamedGroupSyntax": (
        8,
        '"/todos/(?P<id>\\\\d+)"',
        "WPHX7204: `Rest.get` path `/todos/(?P<id>\\d+)` has `(` outside braces, where text is literal: letters, "
        "digits, `/`, `-`, `_`, `.` and `~`. " + PATH_FIX,
    ),
    "RouteOptionalGroup": (
        8,
        '"/todos/{id}?"',
        "WPHX7204: `Rest.get` path `/todos/{id}?` has `?` outside braces, where text is literal: letters, digits, `/`, "
        "`-`, `_`, `.` and `~`. " + PATH_FIX,
    ),
    "RoutePatternNamedGroup": (
        7,
        '"/todos/{id:(?P<digits>\\\\d+)}"',
        "WPHX7206: `Rest.get` path `/todos/{id:(?P<digits>\\d+)}` gives `{id}` a pattern with the named group "
        "`(?P<digits>`, but the value is itself the group. Fix: Write `(?P<digits>` as `(?:` in the pattern of `{id}`.",
    ),
    "RoutePatternUnbalanced": (
        8,
        '"/todos/{id:\\\\d+)(x}"',
        "WPHX7207: `Rest.get` path `/todos/{id:\\d+)(x}` gives `{id}` a pattern that closes a group that it did not "
        "open, which would end the value early. Fix: Balance the brackets in the pattern of `{id}`, escaping a literal "
        "one such as `\\)`.",
    ),
    # PCRE reads \c and the next character as one control character, so the
    # balance check above could not see where the value's group ends.
    "RoutePatternControlEscape": (
        8,
        '"/todos/{id:\\\\c(\\\\d+)(x\\\\c)}"',
        "WPHX7208: `Rest.get` path `/todos/{id:\\c(\\d+)(x\\c)}` gives `{id}` a pattern that uses `\\c`, which PCRE "
        "reads together with the next character as one control character. Fix: Rewrite the pattern in "
        "`/todos/{id:\\c(\\d+)(x\\c)}` with characters, escapes such as `\\xHH`, classes such as `[a-z-]`, `(?:...)` "
        "groups and quantifiers.",
    ),
    # The build compiles a route with a pattern of its own with PHP's
    # preg_match, as WordPress 7.0 matches it. The reason is PCRE2's, matched
    # by its shape (see pcre_refusal).
    "RoutePatternRangeOrder": (
        8,
        '"/tags/{name:[z-a]+}"',
        pcre_refusal(
            "/tags/{name:[z-a]+}",
            "^/hook-tracer/v1/tags/(?P<name>[z-a]+)$",
            r"range out of order in character class at offset \d+",
        ),
    ),
    "RoutePatternQuantifierOrder": (
        8,
        '"/tags/{name:x{2,1}}"',
        pcre_refusal(
            "/tags/{name:x{2,1}}",
            "^/hook-tracer/v1/tags/(?P<name>x{2,1})$",
            r"numbers out of order in \{\} quantifier at offset \d+",
        ),
    ),
    "RouteDuplicateValue": (
        7,
        '"/todos/{id}/{id}"',
        "WPHX7205: `Rest.get` path `/todos/{id}/{id}` names `{id}` twice. Fix: Rename one of the two `{id}` values.",
    ),
    "RouteUnbalancedPath": (7, '"/todos/{id"', "WPHX7204: `Rest.get` path `/todos/{id` leaves `{id` open. " + PATH_FIX),
    "RoutePathTrailingSlash": (
        7,
        '"/todos/{id}/"',
        "WPHX7204: `Rest.get` path `/todos/{id}/` ends with `/`, a slash that WordPress removes when it registers the "
        "route. " + PATH_FIX,
    ),
    "RouteReservedParameter": (
        7,
        "show",
        "WPHX7219: `Rest.get` handler `negative.RouteReservedParameter.show` parameter `request` has the name of "
        "`$request`, a variable that the generated PHP of the route already uses. Fix: Rename `request` and its path "
        "value, such as to `requestValue`.",
    ),
    # A capability is a Capability constant or Capability.custom with a literal name.
    "RouteCapabilityNotLiteral": (
        8,
        "capability",
        "WPHX7214: The capability of `UserCan` is `capability`, not a `Capability` constant or a `Capability.custom` "
        "call written in place. Fix: Write the permission and its capability in the route call, such as "
        "`UserCan(EditPosts)`.",
    ),
    "RouteCustomCapabilityNotLiteral": (
        8,
        "name",
        "WPHX7008: `Capability.custom` name is `name`, not a string literal. Fix: Write it as a string literal in "
        'quotes, such as `Capability.custom("manage_recipes")`.',
    ),
    # exist makes a route public; an object capability always fails without its object ID.
    "RouteCapabilityExist": (
        7,
        'Capability.custom("exist")',
        "WPHX7216: `Capability.custom` names `exist`, which every user has, so the route would be public. Fix: Change "
        "the permission to `Public`.",
    ),
    "RouteCapabilityObject": (
        9,
        'Capability.custom("edit_post")',
        "WPHX7216: `Capability.custom` names `edit_post`, which WordPress checks for one object, whose ID a route's "
        "permission check does not pass, so the check always fails. Fix: Change the permission to `UserCan` with a "
        "capability that needs no object, such as `UserCan(EditPosts)`.",
    ),
    # Without a user ID, map_meta_cap checks edit_users for edit_user; the message names it.
    "RouteCapabilityPrimitive": (
        9,
        'Capability.custom("edit_user")',
        "WPHX7216: `Capability.custom` names `edit_user`, which WordPress checks for one object; without an object ID "
        'it checks `edit_users`. Fix: Change the permission to `UserCan(Capability.custom("edit_users"))`.',
    ),
    # The wp_template post type's meta capability, which map_meta_cap reads as edit_post.
    "RouteCapabilityTemplate": (
        9,
        'Capability.custom("edit_template")',
        "WPHX7216: `Capability.custom` names `edit_template`, which WordPress checks for one object, whose ID a route's "
        "permission check does not pass, so the check always fails. Fix: Change the permission to `UserCan` with a "
        "capability that needs no object, such as `UserCan(EditPosts)`.",
    ),
    # A name that an author did not mean as a capability of the site: each is an error in every place that takes one.
    "RouteCapabilityMisspelt": (
        8,
        'Capability.custom("manage_option")',
        "WPHX7242: `Capability.custom` names `manage_option`, which is one letter or swap away from WordPress's `manage_options`. Fix: If you "
        "mean WordPress's, write `ManageOptions`; if it is a capability of your own, give it a more distinct name, such as "
        '`Capability.custom("hook_tracer_manage_option")`.',
    ),
    # A name that a plugin can really have: the message states no mistake, and says how to keep the plugin's own.
    "RouteCapabilityNear": (
        8,
        'Capability.custom("edit_hosts")',
        "WPHX7242: `Capability.custom` names `edit_hosts`, which is one letter or swap away from WordPress's `edit_posts`. Fix: If you "
        "mean WordPress's, write `EditPosts`; if it is a capability of your own, give it a more distinct name, such as "
        '`Capability.custom("hook_tracer_edit_hosts")`.',
    ),
    "RouteCapabilityRole": (
        8,
        'Capability.custom("editor")',
        "WPHX7241: `Capability.custom` names `editor`, which is a role, not a capability. Fix: Write `EditOthersPosts`.",
    ),
    "NoticeCapabilityMisspelt": (
        9,
        'Capability.custom("isntall_plugins")',
        "WPHX7242: `Capability.custom` names `isntall_plugins`, which is one letter or swap away from WordPress's `install_plugins`. Fix: If you "
        'mean WordPress\'s, write `Capability.custom("install_plugins")`; if it is a capability of your own, give it a more distinct name, such as '
        '`Capability.custom("hook_tracer_isntall_plugins")`.',
    ),
    "ContentAuthMisspelt": (
        8,
        'Capability.custom("edit_theme_optoins")',
        "WPHX7242: `Capability.custom` names `edit_theme_optoins`, which is one letter or swap away from WordPress's `edit_theme_options`. Fix: If you "
        "mean WordPress's, write `EditThemeOptions`; if it is a capability of your own, give it a more distinct name, such as "
        '`Capability.custom("hook_tracer_edit_theme_optoins")`.',
    ),
    "RouteMissingHandler": (
        7,
        'Rest.get("/todos/{id}", Public)',
        "WPHX7203: `Rest.get` route `GET hook-tracer/v1/todos/{id}` has no handler. Fix: Pass the public static method "
        'that serves the route as the third argument, such as `Rest.get("/todos/{id}", Public, Todos.show)`.',
    ),
    "RouteWithoutArguments": (
        6,
        "Rest.get()",
        "WPHX7062: `Rest.get` is called without arguments. Fix: Complete the call, such as "
        '`Rest.get("/todos/{id}", UserCan(EditPosts), Todos.show)`.',
    ),
    "RouteNullableScalar": (
        7,
        "show",
        "WPHX7220: `Rest.get` handler `negative.RouteNullableScalar.show` returns `Null<Int>`, not a record or an "
        "`Array`. Fix: Change the return type of `negative.RouteNullableScalar.show` to a record, such as "
        "`Null<{show:Int}>`.",
    ),
    "RouteCapabilityAlphabet": (
        8,
        'Capability.custom("Edit Posts")',
        "WPHX7215: `Capability.custom` names `Edit Posts`, which has the capital letter `E`. Fix: Rename the capability "
        "to `edit_posts`.",
    ),
    "RouteHandlerCollision": (
        8,
        "NegativeTodos.show",
        "WPHX7032: `negative.RouteHandlerCollision.show` and the REST handler `negative.NegativeTodos.show` would "
        "both become the method `show` of the generated PHP. Fix: Rename `negative.NegativeTodos.show`, such as "
        "to `showCallback`.",
    ),
    "RoutePermissionCollision": (
        7,
        "can_read",
        "WPHX7031: `negative.RoutePermissionCollision.can_read` has the name of `can_read`, the method that the "
        "generated PHP declares to check the capability `read`. Fix: Rename "
        "`negative.RoutePermissionCollision.can_read`, such as to `canRead`.",
    ),
    "RouteEmptyRecord": (
        7,
        "show",
        "WPHX7046: `Rest.get` handler `negative.RouteEmptyRecord.show` returns a record without fields, which WordPress "
        "would send as `[]`, not as an object. Fix: Add a field to the record.",
    ),
    "RouteOptionalField": (
        7,
        "show",
        "WPHX7047: `Rest.get` handler `negative.RouteOptionalField.show` response field `note` is optional, but the "
        "route always sends every field. Fix: Remove the `?` or `@:optional` of `note`.",
    ),
    "RouteFieldNotPlain": (
        8,
        "show",
        "WPHX7048: `Rest.get` handler `negative.RouteFieldNotPlain.show` response field `count` is a property or a "
        "method, not a plain field. Fix: Declare `count` as a plain `var` or `final` field.",
    ),
    # Server HXX: a hook callback in the markup package returns ServerMarkup,
    # which WordPress receives as the escaped string. A foreign PHP caller can
    # pass any string, so no callback may take ServerMarkup as a parameter.
    "MarkupParameter": (
        6,
        "fixture.markup.Badge.fromMarkup",
        "WPHX7038: `Hook.filter` callback `fixture.markup.Badge.fromMarkup` parameter `title` has type `ServerMarkup`, "
        "but any plugin can pass any string to a hook. Fix: Change `ServerMarkup` to `String`.",
    ),
    "MarkupContentParameter": (
        6,
        "fixture.markup.Badge.fromContent",
        "WPHX7041: `Hook.filter` callback `fixture.markup.Badge.fromContent` parameter `title` has type `RenderedContent`, which "
        "the generated PHP cannot pass. Fix: Change `RenderedContent` to `String`, `Int` or `Bool`.",
    ),
    "MarkupOutsidePackage": (
        7,
        "render",
        "WPHX7037: `Hook.filter` callback `negative.MarkupOutsidePackage.render` returns `ServerMarkup`, but is outside "
        "the markup package. Fix: Move `negative.MarkupOutsidePackage.render` into `fixture.markup`.",
    ),
    "MarkupPackageString": (
        6,
        "fixture.markup.Badge.plain",
        "WPHX7020: `Hook.filter` callback `fixture.markup.Badge.plain` is in the markup package `fixture.markup`, but "
        "returns `String`, not `ServerMarkup`. Fix: Move `fixture.markup.Badge.plain` out of `fixture.markup`.",
    ),
    "MarkupRouteHandler": (
        7,
        "fixture.markup.Badge.respond",
        "WPHX7020: `Rest.get` handler `fixture.markup.Badge.respond` is in the markup package `fixture.markup`, which "
        "only renders HTML. Fix: Move `fixture.markup.Badge.respond` out of `fixture.markup`.",
    ),
    "MarkupCrossLane": (
        10,
        "Badge.plain",
        "WPHX7701: `negative.MarkupCrossLane` uses `fixture.markup.Badge` of the markup package `fixture.markup`, "
        "which the plugin's other code cannot use. Fix: Use `fixture.markup.Badge` only in a `WordPress.plugin` "
        "registration, or move what this code needs out of `fixture.markup`.",
    ),
    # An inline markup function would copy its signature-only body into the
    # stock caller; the stock compile drops `inline` so the use is still found.
    "MarkupInlineCrossLane": (
        10,
        "Badge.label",
        "WPHX7701: `negative.MarkupInlineCrossLane` uses `fixture.markup.Badge` of the markup package "
        "`fixture.markup`, which the plugin's other code cannot use. Fix: Use `fixture.markup.Badge` only in a "
        "`WordPress.plugin` registration, or move what this code needs out of `fixture.markup`.",
    ),
    "MarkupSubclass": (
        5,
        "lines 5-7",
        "WPHX7701: `negative.MarkupSubclass` uses `fixture.markup.Base` of the markup package `fixture.markup`, "
        "which the plugin's other code cannot use. Fix: Use `fixture.markup.Base` only in a `WordPress.plugin` "
        "registration, or move what this code needs out of `fixture.markup`.",
    ),
    "MarkupInit": (
        9,
        "fixture.markup.Badge.plain",
        "WPHX7701: `negative.MarkupInit` uses `fixture.markup.Badge` of the markup package `fixture.markup`, "
        "which the plugin's other code cannot use. Fix: Use `fixture.markup.Badge` only in a `WordPress.plugin` "
        "registration, or move what this code needs out of `fixture.markup`.",
    ),
    "RouteNullableParameter": (
        7,
        "show",
        "WPHX7039: `Rest.get` handler `negative.RouteNullableParameter.show` parameter `id` has type `Null<Int>`, which "
        "may be null. Fix: Change `Null<Int>` to `Int`.",
    ),
    # A rewritten plan that turns a filter callback into an action plans a Void
    # result; the private compile compares it with the real method.
    "PrivateReturnChanged": (
        10,
        "lines 10-12",
        "WPHX7005: The plugin plan calls `negative.PrivateReturnChanged.decorate(title:String)` for a `Void` "
        "result, but the source declares `negative.PrivateReturnChanged.decorate` as `(title:String) -> String`" + PLANNED,
    ),
    # A settings class (WordPress.SettingsPage.of) is a final @:structInit class, alone in its
    # module, whose public final String or Bool fields with constant initializers are the
    # settings. Each problem is reported where it is written, mostly in the class itself
    # (NEGATIVE_PATHS).
    "SettingsAcronymField": (
        4,
        "public final showURL = false;",
        "WPHX7314: Settings field `AcronymSettings.showURL` has two capitals in a row, which would give it the option "
        "`hook_tracer_show_u_r_l`. Fix: Rename `showURL` to `showUrl`.",
    ),
    "SettingsBadOption": (
        4,
        "@:option",
        'WPHX7316: Settings field `BadOptionSettings.siteName` has `@:option("blogname")`, which does not start with the '
        'plugin\'s option prefix `hook_tracer_`. Fix: Name the option of `siteName` with `@:option("hook_tracer_blogname")`.',
    ),
    "SettingsComputedDefault": (
        4,
        "negative.NegativeSettings.defaultText()",
        "WPHX7058: The default of settings field `ComputedDefaultSettings.greeting` is `negative.NegativeSettings.defaultText()`, "
        'not a literal or an inline constant. Fix: Write the default of `greeting` as a literal, such as `""`.',
    ),
    "SettingsConstructor": (
        6,
        "lines 6-8",
        "WPHX7311: Settings class `negative.settings.ConstructorSettings` declares its own constructor, where `@:structInit` "
        "gives one that only sets the fields. Fix: Remove the constructor of `negative.settings.ConstructorSettings`.",
    ),
    "SettingsDigitField": (
        4,
        'public final line2 = "";',
        "WPHX7314: Settings field `DigitSettings.line2` has the digit `2`, and a settings field name has letters only. "
        "Fix: Rename `line2` to `lineTwo`.",
    ),
    "SettingsInEditor": (
        4,
        "lines 4-6",
        "WPHX7021: Settings class `negative.editor.EditorSettings` is in the editor package `negative.editor`, which runs in "
        "the browser. Fix: Move `negative.editor.EditorSettings` out of `negative.editor`.",
    ),
    "SettingsInMarkup": (
        4,
        "lines 4-6",
        "WPHX7020: Settings class `fixture.markup.MarkupSettings` is in the markup package `fixture.markup`, which the "
        "plugin's other code cannot use. Fix: Move `fixture.markup.MarkupSettings` out of `fixture.markup`.",
    ),
    "SettingsIntField": (
        4,
        "public final count = 3;",
        "WPHX7056: Settings field `CountSettings.count` has type `Int`, which a settings page has no input for. Fix: Give "
        "`count` the type `String` or `Bool`.",
    ),
    "SettingsInterface": (
        3,
        "lines 3-5",
        "WPHX7052: Settings class `negative.settings.InterfaceSettings` implements `negative.settings.Titled`. Fix: Remove "
        "`implements Titled` from `negative.settings.InterfaceSettings`.",
    ),
    # Options that WordPress itself uses (populate_options in WordPress 7.0's
    # wp-admin/includes/schema.php, and WP_Roles's <table prefix>user_roles).
    "SettingsCoreOption": (
        4,
        'public final onFront = "";',
        "WPHX7317: Settings field `FrontSettings.onFront` stores the option `page_on_front`, which WordPress itself uses, so "
        "saving the page would overwrite it. Fix: Store `onFront` in another option, such as with "
        '`@:option("page_on_front_setting")`.',
    ),
    "SettingsCoreOptionNamed": (
        4,
        "@:option",
        "WPHX7317: Settings field `RolesSettings.roles` stores the option `wp_user_roles`, which WordPress itself uses for the "
        "user roles of a site whose table prefix is `wp_`. Fix: Store `roles` in another option, such as with "
        '`@:option("wp_roles")`.',
    ),
    # update_option( 'ftp_credentials', ... ) in WordPress 7.0's
    # wp-admin/includes/file.php (request_filesystem_credentials), outside
    # populate_options: plugin ftp with the field credentials.
    "SettingsCoreOptionFtp": (
        4,
        'public final credentials = "";',
        "WPHX7317: Settings field `CredentialsSettings.credentials` stores the option `ftp_credentials`, which WordPress "
        "itself uses, so saving the page would overwrite it. Fix: Store `credentials` in another option, such as with "
        '`@:option("ftp_credentials_setting")`.',
    ),
    # A text default is printable ASCII: the plan receipt beside the plugin is
    # canonical printable-ASCII JSON.
    "SettingsDefaultLineBreak": (
        4,
        '"Hello\\nthere"',
        "WPHX7315: The default of settings field `BrokenDefaultSettings.greeting` has the character `\\n`, which "
        "WordPressHx does not write into a default yet. Fix: Replace `\\n` in the default of `greeting` with printable "
        "ASCII characters.",
    ),
    "SettingsDefaultNonAscii": (
        4,
        '"Caf\u00e9"',
        "WPHX7315: The default of settings field `AccentSettings.greeting` has the character `\u00e9`, which WordPressHx "
        "does not write into a default yet. Fix: Replace `\u00e9` in the default of `greeting` with printable ASCII "
        "characters.",
    ),
    # Names WordPress builds: <taxonomy>_children (wp-includes/taxonomy.php) and
    # widget_<id base> (wp-includes/class-wp-widget.php).
    "SettingsCoreOptionChildren": (
        4,
        'public final children = "";',
        "WPHX7317: Settings field `ChildrenSettings.children` stores the option `category_children`, which WordPress itself "
        "uses, so saving the page would overwrite it. Fix: Store `children` in another option, such as with "
        '`@:option("category_children_setting")`.',
    ),
    "SettingsCoreOptionWidget": (
        4,
        'public final title = "";',
        "WPHX7304: Settings field `WidgetTitleSettings.title` stores the option `widget_title`, and every option of the "
        "plugin `widget` starts with `widget_`, a start that WordPress keeps for its own options. Fix: Set `projectId` in "
        "`wordpress-hx.json` to `my-widget`.",
    ),
    "SettingsNative": (
        4,
        "lines 4-6",
        "WPHX7028: Settings class `negative.settings.NativeSettings` has `@:native`, which renames the PHP class that the "
        "generated PHP builds. Fix: Remove `@:native` from the declaration of `negative.settings.NativeSettings`.",
    ),
    "SettingsLongOption": (
        4,
        'public final ' + "a" * 185 + ' = "";',
        "WPHX7316: Settings field `LongSettings." + "a" * 47 + "...` stores the option `hook_tracer_" + "a" * 48 + "...`, "
        "which has 197 characters, more than the 191 that WordPress stores. Fix: Name the option of `" + "a" * 60 + "...` "
        'with `@:option("hook_tracer_' + "a" * 40 + '")`.',
    ),
    "SettingsMarkupLabel": (
        4,
        "@:label",
        "WPHX7308: The label `<b>Greeting</b>` of settings field `MarkupLabelSettings.greeting` has `<`, which WordPress "
        'would print as HTML. Fix: Write it as `"Greeting"`.',
    ),
    "SettingsMethod": (
        6,
        "lines 6-8",
        "WPHX7053: Settings class `negative.settings.MethodSettings` has the method `shouted`, and a settings class holds "
        "only its settings. Fix: Move `shouted` to another class.",
    ),
    "SettingsMissingDefault": (
        4,
        "public final greeting:String;",
        "WPHX7057: Settings field `MissingDefaultSettings.greeting` has no default. Fix: Write its default as the "
        'initializer, such as `public final greeting = "";`.',
    ),
    "SettingsMutableField": (
        4,
        'public var greeting = "Hello";',
        "WPHX7055: Settings field `MutableSettings.greeting` is not `final`. Fix: Declare it as `public final greeting`.",
    ),
    "SettingsNoFields": (
        3,
        "class EmptySettings {}",
        "WPHX7054: Settings class `negative.settings.EmptySettings` has no fields. Fix: Add a field to "
        '`negative.settings.EmptySettings`, such as `public final greeting = "";`.',
    ),
    "SettingsNoStructInit": (
        3,
        "lines 3-5",
        "WPHX7051: Settings class `negative.settings.PlainSettings` has no `@:structInit`, which gives it the constructor "
        "that builds the settings. Fix: Declare it as `@:structInit final class PlainSettings`.",
    ),
    "SettingsNotFinal": (
        3,
        "lines 3-5",
        "WPHX7051: Settings class `negative.settings.OpenSettings` is not `final`. Fix: Declare it as "
        "`@:structInit final class OpenSettings`.",
    ),
    "SettingsNullableField": (
        4,
        'public final note:Null<String> = "x";',
        "WPHX7056: Settings field `NullableSettings.note` has type `Null<String>`, which may be null. Fix: Give `note` the "
        "type `String`.",
    ),
    "SettingsOptionCollision": (
        5,
        "@:option",
        "WPHX7318: Settings fields `CollidingSettings.greeting` and `CollidingSettings.salutation` both store the option "
        "`hook_tracer_greeting`; WordPress keeps one value per option. Fix: Store `salutation` in another option, such as "
        'with `@:option("hook_tracer_salutation")`.',
    ),
    "SettingsOptionCollisionAcross": (
        5,
        'public final greeting = "";',
        "WPHX7318: Settings fields `GreetingSettings.greeting` and `EchoSettings.greeting` both store the option "
        "`hook_tracer_greeting`; WordPress keeps one value per option. Fix: Store `greeting` in another option, such as "
        'with `@:option("hook_tracer_echo_greeting")`.',
    ),
    "SettingsPrivateField": (
        4,
        'final secret = "x";',
        "WPHX7055: Settings field `PrivateFieldSettings.secret` is not `public`. Fix: Declare it as `public final secret`.",
    ),
    "SettingsSharedModule": (
        3,
        "lines 3-5",
        "WPHX7310: Settings class `negative.settings.SharedSettings` shares its module with `SharedNote`. Fix: Move "
        "`SharedNote` into its own file, `SharedNote.hx`.",
    ),
    "SettingsStaticMember": (
        4,
        "public static final LIMIT = 3;",
        "WPHX7053: Settings class `negative.settings.StaticSettings` has the static member `LIMIT`, and a settings class "
        "holds only its settings. Fix: Move `LIMIT` to another class.",
    ),
    "SettingsTypeParameter": (
        3,
        "lines 3-5",
        "WPHX7052: Settings class `negative.settings.GenericSettings` has the type parameters `<T>`. Fix: Remove `<T>` from "
        "`negative.settings.GenericSettings`.",
    ),
    "SettingsUnknownMetadata": (
        5,
        "@:lable",
        "WPHX7312: Settings field `LabelTypoSettings.greeting` has the metadata `@:lable`, which a setting does not take. "
        "Fix: Rename `@:lable` to `@:label`, or remove it.",
    ),
    "SettingsMetadataTwice": (
        4,
        "@:label",
        "WPHX7313: Settings field `TwiceLabelSettings.greeting` has `@:label` twice. Fix: Remove one of the two `@:label`.",
    ),
    # A settings page: listed once in WordPress.plugin, with a slug, title, options, and
    # sanitize methods WordPress accepts, and adapter names that do not collide.
    "SettingsAdapterCollision": (
        9,
        "Register_Settings",
        "WPHX7031: `negative.SettingsAdapterCollision.Register_Settings` has the name of `register_settings`, a "
        "method that the generated PHP declares for the plugin's settings, and PHP method names ignore case. Fix: "
        "Rename `negative.SettingsAdapterCollision.Register_Settings`, such as to `registerSettings`.",
    ),
    "SettingsCoreGroup": (
        9,
        "GreetingSettings",
        "WPHX7304: Settings class `negative.settings.GreetingSettings` gives the page slug `media`, a settings group of "
        "WordPress itself, so saving the page would also save that group. Fix: Set `projectId` in `wordpress-hx.json` to "
        "`media-plugin`.",
    ),
    "SettingsDuplicateTitle": (
        11,
        "negative.settings.AdvancedSettings",
        "WPHX7307: Settings pages `negative.settings.GreetingSettings` and `negative.settings.AdvancedSettings` both have "
        "the title `Hook Tracer`, so their Settings menu entries would look alike. Fix: Give "
        '`negative.settings.AdvancedSettings` another title, such as `title: "Advanced settings"`.',
    ),
    "SettingsEmptyStem": (
        11,
        "negative.settings.Settings",
        "WPHX7302: Settings class `negative.settings.Settings` is not the first settings page, so its page slug is the plugin "
        "slug and its name without `Settings`, which is empty. Fix: Rename `negative.settings.Settings` after what its page "
        "holds, such as `AdvancedSettings` for the page slug `hook-tracer-advanced`.",
    ),
    "SettingsListedTwice": (
        11,
        "GreetingSettings",
        "WPHX7301: Settings class `negative.settings.GreetingSettings` is listed twice in `settings`, and each settings "
        "class is one page. Fix: Remove this `SettingsPage.of(GreetingSettings)` entry.",
    ),
    "SettingsPageWithoutArguments": (
        6,
        "SettingsPage.of()",
        "WPHX7062: `SettingsPage.of` is called without arguments. Fix: Complete the call, such as "
        "`SettingsPage.of(CardSettings)`.",
    ),
    "SettingsMarkupTitle": (
        9,
        '"Greeting & more"',
        "WPHX7308: The page title `Greeting & more` has `&`, which WordPress would print as HTML. Fix: Write it as "
        '`"Greeting and more"`.',
    ),
    "SettingsNotAClass": (
        9,
        '"GreetingSettings"',
        'WPHX7050: `SettingsPage.of` is given `"GreetingSettings"`, not the name of a class. Fix: Pass the class by its '
        "name, such as `SettingsPage.of(GreetingSettings)`.",
    ),
    "SettingsOutsidePlugin": (
        8,
        "SettingsPage.of(GreetingSettings)",
        "WPHX7025: `SettingsPage.of` is called outside the `settings` of `WordPress.plugin`, so it adds no page. Fix: Move "
        "this `SettingsPage.of` call into the `settings` array of `WordPress.plugin`.",
    ),
    "SettingsRouteCollision": (
        9,
        "SettingsRouteCollision.render_hook_tracer",
        "WPHX7031: `negative.SettingsRouteCollision.render_hook_tracer` has the name of `render_hook_tracer`, a "
        "method that the generated PHP declares for the plugin's settings. Fix: Rename "
        "`negative.SettingsRouteCollision.render_hook_tracer`, such as to `renderHookTracer`.",
    ),
    "SettingsSanitizeArity": (
        10,
        "NegativeSettings.cleanWith",
        "WPHX7033: `GreetingSettings.greeting` sanitize callback `negative.NegativeSettings.cleanWith` takes 2 parameters, "
        "but WordPress passes only the submitted value. Fix: Remove `suffix` from `negative.NegativeSettings.cleanWith`.",
    ),
    "SettingsSanitizeNoValue": (
        10,
        "NegativeSettings.defaultText",
        "WPHX7321: `GreetingSettings.greeting` sanitize callback `negative.NegativeSettings.defaultText` takes no "
        "parameters, but WordPress passes it the submitted value. Fix: Add `value:String` as the parameter of "
        "`negative.NegativeSettings.defaultText`.",
    ),
    "SettingsSanitizeNotObject": (
        9,
        "NegativeSettings.cleanText",
        "WPHX7319: `sanitize` is `NegativeSettings.cleanText`, not an object literal. Fix: Write `sanitize` as an object "
        "literal, such as `sanitize: {greeting: NegativeSettings.cleanText}`.",
    ),
    "SettingsSanitizeMarkup": (
        10,
        "fixture.markup.Badge.plain",
        "WPHX7020: `GreetingSettings.greeting` sanitize callback `fixture.markup.Badge.plain` is in the markup package "
        "`fixture.markup`, which only renders HTML. Fix: Move `fixture.markup.Badge.plain` out of `fixture.markup`.",
    ),
    "SettingsSanitizeNullable": (
        10,
        "NegativeSettings.maybeText",
        "WPHX7039: `GreetingSettings.greeting` sanitize callback `negative.NegativeSettings.maybeText` parameter `value` has "
        "type `Null<String>`, which may be null. Fix: Change `Null<String>` to `String`.",
    ),
    "SettingsSanitizeReserved": (
        10,
        "NegativeSettings.__trim",
        "WPHX7031: `GreetingSettings.greeting` sanitize callback `negative.NegativeSettings.__trim` has a name "
        "that starts with `__`, which PHP keeps for its magic methods. Fix: Rename "
        "`negative.NegativeSettings.__trim`, such as to `trim`.",
    ),
    "SettingsSanitizeReturnType": (
        10,
        "NegativeSettings.isLong",
        "WPHX7322: `GreetingSettings.greeting` sanitize callback `negative.NegativeSettings.isLong` returns `Bool`, but "
        "`GreetingSettings.greeting` holds a `String`. Fix: Change the return type of `negative.NegativeSettings.isLong` "
        "to `String`.",
    ),
    "SettingsSanitizeType": (
        10,
        "NegativeSettings.cleanText",
        "WPHX7036: `GreetingSettings.shout` sanitize callback `negative.NegativeSettings.cleanText` parameter `value` has "
        "type `String`, but `GreetingSettings.shout` holds a `Bool`. Fix: Change the type of `value` to `Bool`.",
    ),
    "SettingsSanitizeUnknownField": (
        10,
        "NegativeSettings.cleanText",
        "WPHX7320: `sanitize` names `greting`, which is not a field of `GreetingSettings`. Fix: Rename `greting` to "
        "`greeting`, or remove it.",
    ),
    "SettingsSlugCollision": (
        12,
        "negative.other.AdvancedSettings",
        "WPHX7305: Settings classes `negative.settings.AdvancedSettings` and `negative.other.AdvancedSettings` both give the "
        "page slug `hook-tracer-advanced`, and WordPress keeps one page per slug. Fix: Rename "
        "`negative.other.AdvancedSettings`, such as to `OtherAdvancedSettings`.",
    ),
    # A later page's slug is the plugin slug, `-`, and its class name in lowercase words.
    "SettingsSlugCharacter": (
        11,
        "negative.settings.Extra_Settings",
        "WPHX7303: Settings class `negative.settings.Extra_Settings` gives the page slug `hook-tracer-extra_`, which has "
        "the character `_`. Fix: Rename `negative.settings.Extra_Settings` to `ExtraSettings`.",
    ),
    # Without a title, the page takes the plugin name, which may have a character that a title cannot.
    "SettingsTitleFromName": (
        10,
        "GreetingSettings",
        "WPHX7306: Settings class `negative.settings.GreetingSettings` has no `title`, and the plugin name `Tom & Jerry`, "
        "its title by default, has `&`, which WordPress would print as HTML. Fix: Give the page a title, such as "
        '`SettingsPage.of(GreetingSettings, {title: "Tom and Jerry"})`.',
    ),
    "SettingsUnknownOption": (
        9,
        "fixture.markup.GreetingIntro.render",
        "WPHX7007: `SettingsPage.of` has no option `intros`. Fix: Rename `intros` to `intro`, or remove it.",
    ),
    # Callbacks take settings classes by type, after the values WordPress passes; a misspelled
    # field is Haxe's own error where it is read.
    "SettingsFieldTypo": (
        14,
        "greting",
        "negative.settings.GreetingSettings has no field greting (Suggestion: greeting)",
    ),
    "SettingsParameterBeforeArgument": (
        9,
        "noteMenu",
        "WPHX7324: `Hook.action` callback `negative.SettingsParameterBeforeArgument.noteMenu` parameter `context` comes "
        "after the settings parameter `settings`, but the hook's own arguments come first. Fix: Move `context` before "
        "`settings`.",
    ),
    "SettingsParameterFiltered": (
        9,
        "decorate",
        "WPHX7117: `Hook.filter` callback `negative.SettingsParameterFiltered.decorate` takes the settings object "
        "`settings` first, but `the_title` passes the filtered value `title:String` first. Fix: Add `title:String` as "
        "the first parameter of `negative.SettingsParameterFiltered.decorate`.",
    ),
    "SettingsParameterNullable": (
        9,
        "decorate",
        "WPHX7039: `Hook.filter` callback `negative.SettingsParameterNullable.decorate` parameter `settings` has type "
        "`Null<negative.settings.GreetingSettings>`, which may be null. Fix: Change "
        "`Null<negative.settings.GreetingSettings>` to `negative.settings.GreetingSettings`.",
    ),
    "SettingsParameterOptional": (
        9,
        "decorate",
        "WPHX7034: `Hook.filter` callback `negative.SettingsParameterOptional.decorate` parameter `settings` is optional, "
        "but the generated PHP always passes the settings. Fix: Remove the `?` or the default value of `settings`.",
    ),
    "SettingsParameterTwice": (
        9,
        "decorate",
        "WPHX7326: `Hook.filter` callback `negative.SettingsParameterTwice.decorate` parameter `second` takes "
        "`negative.settings.GreetingSettings` a second time, after `first`. Fix: Remove `second` from "
        "`negative.SettingsParameterTwice.decorate`.",
    ),
    "SettingsParameterUnlisted": (
        10,
        "decorate",
        "WPHX7325: `Hook.filter` callback `negative.SettingsParameterUnlisted.decorate` parameter `settings` has type "
        "`negative.settings.AdvancedSettings`, which is not a settings class that `WordPress.plugin` lists. Fix: Change "
        "the type of `settings` to `negative.settings.GreetingSettings`.",
    ),
    # Blocks: names, the render function, and the dynamic block's attributes record.
    "BlocksDuplicateName": (
        17,
        "Note",
        "WPHX7404: Two blocks are named `hook-tracer/note`, and WordPress registers one block per name. Fix: Give "
        'this block another name, such as `name: "hook-tracer/note-2"`.',
    ),
    "BlocksSameDirectory": (
        18,
        '"other-plugin/note"',
        "WPHX7404: Blocks `hook-tracer/note` and `other-plugin/note` both end in `note`, which names the block's "
        'directory `blocks/note`. Fix: Give this block another name, such as `name: "other-plugin/note-2"`.',
    ),
    # my-card and mycard both get renderMyCard, and PHP method names ignore case.
    "BlocksRenderAdapterClash": (
        20,
        '"hook-tracer/mycard"',
        "WPHX7404: The dynamic blocks `hook-tracer/my-card` and `hook-tracer/mycard` would both be rendered by the "
        "method `renderMycard` of the generated PHP, which ignores letter case in method names. Fix: Give this "
        'block another name, such as `name: "hook-tracer/mycard-2"`.',
    ),
    # Loaders (load:): a function of the private runtime whose result a
    # render function or intro takes. A result never holds an abstract
    # other than an enum abstract, a RenderedContent and a ValidatedUrl, which
    # the generated adapter filters or checks: a loader's ServerMarkup,
    # KsesHtml or other String abstract would reach markup without the
    # checks markup trusts (the security rule of wordpresshx-khj.1.24).
    "LoaderOnStaticBlock": (
        18,
        "LoaderOnStaticBlock.posts",
        "WPHX7403: `Blocks.staticBlock` sets `load`, but a static block shows the HTML that its save view stored "
        "in the post, so the server reads no data for it. Fix: Remove `load`.",
    ),
    "LoaderInMarkup": (
        16,
        "NegativeViews.titles",
        "WPHX7020: `hook-tracer/card` loader `fixture.markup.NegativeViews.titles` is in the markup package "
        "`fixture.markup`, which cannot read WordPress. Fix: Move `fixture.markup.NegativeViews.titles` out of "
        "`fixture.markup`.",
    ),
    "LoaderBadParameter": (
        17,
        "LoaderBadParameter.posts",
        "WPHX7033: `hook-tracer/card` loader `negative.LoaderBadParameter.posts` parameter `title` has type "
        "`String`, but a block's loader takes only the attributes class `Card` and settings classes. Fix: Remove "
        "`title` from `negative.LoaderBadParameter.posts`.",
    ),
    "LoaderAttributesNotFirst": (
        18,
        "LoaderAttributesNotFirst.posts",
        "WPHX7324: `hook-tracer/card` loader `negative.LoaderAttributesNotFirst.posts` parameter `card` takes the "
        "attributes after the settings parameter `settings`, but the block passes the attributes first. Fix: Move "
        "`card` before `settings`.",
    ),
    "LoaderOptionalAttributes": (
        17,
        "LoaderOptionalAttributes.posts",
        "WPHX7034: `hook-tracer/card` loader `negative.LoaderOptionalAttributes.posts` parameter `card` is "
        "optional, but the block always passes its attributes. Fix: Remove the `?` or the default value of "
        "`card`.",
    ),
    "LoaderOptionalContext": (
        19,
        "LoaderOptionalContext.posts",
        "WPHX7034: `hook-tracer/card` loader `negative.LoaderOptionalContext.posts` parameter `context` is "
        "optional, but the block always passes its context. Fix: Remove the `?` or the default value of `context`.",
    ),
    "LoaderContextFirst": (
        19,
        "LoaderContextFirst.posts",
        "WPHX7033: `hook-tracer/card` loader `negative.LoaderContextFirst.posts` parameter `context` has type "
        "`negative.blocks.CardContext`, but a block's loader takes only the attributes class `Card`, its context "
        "`CardContext` immediately after the attributes, and settings classes. Fix: Remove `context` from "
        "`negative.LoaderContextFirst.posts`.",
    ),
    "LoaderReturnsVoid": (
        16,
        "LoaderReturnsVoid.nothing",
        "WPHX7502: `hook-tracer/card` loader `negative.LoaderReturnsVoid.nothing` returns `Void`, but markup "
        "takes what its loader returns. Fix: Change the return type of `negative.LoaderReturnsVoid.nothing` to a "
        "record, an `Array` of records or `Array<String>`, such as `Array<{title:String}>`.",
    ),
    "LoaderReturnsNull": (
        17,
        "LoaderReturnsNull.first",
        "WPHX7039: `hook-tracer/card` loader `negative.LoaderReturnsNull.first` returns `Null<Post>`, which may "
        "be null, but markup takes no `null`. Fix: Change `Null<Post>` to `Post`.",
    ),
    "LoaderReturnsScalar": (
        16,
        "LoaderReturnsScalar.title",
        "WPHX7502: `hook-tracer/card` loader `negative.LoaderReturnsScalar.title` returns `String`, one value "
        "rather than a record, an `Array` of records or an `Array<String>`. Fix: Change the return type of "
        "`negative.LoaderReturnsScalar.title` to a record, an `Array` of records or `Array<String>`, such as "
        "`Array<{title:String}>`.",
    ),
    "LoaderLambda": (
        17,
        "(card:Card) -> Posts.list(Post, {perPage: card.count})",
        "WPHX7026: `hook-tracer/card` loader is the anonymous function `(card:Card) -> Posts.list(Post, { perPage : "
        "card.count })`, which has no name that the generated PHP can call. Fix: Declare the callback as a named `public static "
        "function` and pass its name.",
    ),
    # The parameter that takes a loader's result is described as a parameter, with a fix for it.
    "RenderLoadedNullable": (
        18,
        "NegativeViews.loadedNullable",
        "WPHX7039: `hook-tracer/card` render function `fixture.markup.NegativeViews.loadedNullable` parameter "
        "`posts` has type `Null<Array<Post>>`, which may be null, but a loader's result is never null. Fix: "
        "Change `Null<Array<Post>>` to `Array<Post>`.",
    ),
    "RenderSecondLoaded": (
        18,
        "NegativeViews.loadedTwice",
        "WPHX7033: `hook-tracer/card` render function `fixture.markup.NegativeViews.loadedTwice` parameter "
        "`more`, after the block's attributes and the loader's result, has type `Array<Post>`, which is not a "
        "settings class. Fix: Remove `more` from `fixture.markup.NegativeViews.loadedTwice`.",
    ),
    "LoaderReturnsIntList": (
        16,
        "LoaderReturnsIntList.counts",
        "WPHX7502: `hook-tracer/card` loader `negative.LoaderReturnsIntList.counts` returns `Array<Int>`, "
        "an `Array` whose items are neither records nor `String` values. Fix: Change the return type of "
        "`negative.LoaderReturnsIntList.counts` to a record, an `Array` of records or `Array<String>`, such as "
        "`Array<{title:String}>`.",
    ),
    "LoaderReturnsNested": (
        16,
        "LoaderReturnsNested.authored",
        "WPHX7503: `hook-tracer/card` loader `negative.LoaderReturnsNested.authored` returns "
        "`Array<{title:String, author:{name:String}}>`, whose field `author` holds a record or an `Array`. Fix: "
        "Replace `author` with fields of type `String`, `Int`, `Bool` or an enum abstract over `String` or `Int`.",
    ),
    "LoaderReturnsFloat": (
        16,
        "LoaderReturnsFloat.ratios",
        "WPHX7041: `hook-tracer/card` loader `negative.LoaderReturnsFloat.ratios` item field `ratio` has type "
        "`Float`, which markup cannot take. Fix: Change `Float` to `String`, `Int`, `Bool` or an enum abstract "
        "over `String` or `Int`.",
    ),
    "LoaderReturnsMarkup": (
        17,
        "LoaderReturnsMarkup.badges",
        "WPHX7501: `hook-tracer/card` loader `negative.LoaderReturnsMarkup.badges` item field `badge` has type "
        "`ServerMarkup`, which markup would print without escaping it again. Fix: Change `ServerMarkup` to "
        "`String`.",
    ),
    "LoaderReturnsMarkupAlias": (
        17,
        "LoaderReturnsMarkupAlias.badge",
        "WPHX7501: `hook-tracer/card` loader `negative.LoaderReturnsMarkupAlias.badge` field `html` has type "
        "`ServerMarkup`, which markup would print without escaping it again. Fix: Change `ServerMarkup` to "
        "`String`.",
    ),
    "LoaderReturnsBlockContent": (
        17,
        "LoaderReturnsBlockContent.contents",
        "WPHX7501: `hook-tracer/card` loader `negative.LoaderReturnsBlockContent.contents` item field `content` has "
        "type `BlockContent`, which markup would print as HTML that WordPress rendered, without escaping it. Fix: "
        "Change `BlockContent` to `String`.",
    ),
    "LoaderReturnsTemplateTagHtml": (
        17,
        "LoaderReturnsTemplateTagHtml.entries",
        "WPHX7501: `hook-tracer/card` loader `negative.LoaderReturnsTemplateTagHtml.entries` item field `pagination` has "
        "type `TemplateTagHtml`, which markup would print as HTML that a WordPress template tag rendered, without escaping "
        "it. Fix: Change `TemplateTagHtml` to `String`.",
    ),
    "LoaderReturnsPostContent": (
        17,
        "LoaderReturnsPostContent.entries",
        "WPHX7501: `hook-tracer/card` loader `negative.LoaderReturnsPostContent.entries` item field `content` has "
        "type `PostContent`, which markup would print as a post's content that WordPress rendered, without escaping "
        "it. Fix: Change `PostContent` to `String`.",
    ),
    "LoaderReturnsKses": (
        18,
        "LoaderReturnsKses.content",
        "WPHX7501: `hook-tracer/card` loader `negative.LoaderReturnsKses.content` field `html` has type "
        "`KsesHtml<PostContentPolicy>`, which markup would trust as HTML for its KSES policy. Fix: Change "
        "`KsesHtml<PostContentPolicy>` to `String`.",
    ),
    "LoaderReturnsStringAbstract": (
        16,
        "LoaderReturnsStringAbstract.labels",
        "WPHX7501: `hook-tracer/card` loader `negative.LoaderReturnsStringAbstract.labels` item field `label` has "
        "type `negative.Label`, which markup would trust as `Label` without checking it. Fix: Change "
        "`negative.Label` to `String`.",
    ),
    "LoaderReturnsOpenEnum": (
        16,
        "LoaderReturnsOpenEnum.states",
        "WPHX7043: `hook-tracer/card` loader `negative.LoaderReturnsOpenEnum.states` item field `state` has type "
        "`negative.State`, an enum abstract that converts `from String`, so it can hold a value that is none of "
        "its constants. Fix: Remove `from String` from `negative.State`.",
    ),
    "RenderMissingLoaded": (
        18,
        "NegativeViews.card",
        "WPHX7408: `hook-tracer/card` render function `fixture.markup.NegativeViews.card` takes "
        "`(card:negative.blocks.Card)`, but the block passes it `Card` and then what "
        "`negative.RenderMissingLoaded.posts` returns. Fix: Change the parameters of "
        "`fixture.markup.NegativeViews.card` to start with `card:Card, data:Array<Post>`.",
    ),
    "RenderLoadedAfterSettings": (
        18,
        "NegativeViews.loadedAfterSettings",
        "WPHX7408: `hook-tracer/card` render function `fixture.markup.NegativeViews.loadedAfterSettings` takes "
        "`(card:negative.blocks.Card, settings:negative.settings.Advan...`, but the block passes it `Card` and "
        "then what `negative.RenderLoadedAfterSettings.posts` returns. Fix: Change the parameters of "
        "`fixture.markup.NegativeViews.loadedAfterSettings` to start with `card:Card, posts:Array<Post>`.",
    ),
    "RenderLoadedTypeDiffers": (
        18,
        "NegativeViews.loadedTitles",
        "WPHX7036: `hook-tracer/card` render function `fixture.markup.NegativeViews.loadedTitles` parameter "
        "`titles` has type `Array<String>`, but `negative.RenderLoadedTypeDiffers.posts` returns `Array<Post>`. "
        "Fix: Change the type of `titles` to `Array<Post>`.",
    ),
    "RenderLoadedContentAsText": (
        18,
        "NegativeViews.loadedTitles",
        "WPHX7036: `hook-tracer/card` render function `fixture.markup.NegativeViews.loadedTitles` parameter "
        "`titles` has type `Array<String>`, but `negative.RenderLoadedContentAsText.contents` returns "
        "`Array<RenderedContent>`. Fix: Change the type of `titles` to "
        "`Array<RenderedContent>`.",
    ),
    "RenderLoadedUrlAsText": (
        18,
        "NegativeViews.loadedTitles",
        "WPHX7036: `hook-tracer/card` render function `fixture.markup.NegativeViews.loadedTitles` parameter "
        "`titles` has type `Array<String>`, but `negative.RenderLoadedUrlAsText.links` returns "
        "`Array<ValidatedUrl>`. Fix: Change the type of `titles` to `Array<ValidatedUrl>`.",
    ),
    "RenderLoadedWithoutLoad": (
        16,
        "NegativeViews.loaded",
        "WPHX7033: `hook-tracer/card` render function `fixture.markup.NegativeViews.loaded` parameter `posts` has "
        "type `Array<Post>`, which is not a settings class, and the block has no `load` to pass it. Fix: Remove "
        "`posts` from `fixture.markup.NegativeViews.loaded`.",
    ),
    "LoaderHookClash": (
        14,
        "Card",
        "WPHX7031: `negative.LoaderHookClash.loadCard` has the name of `loadCard`, the method that the generated "
        "PHP declares to call the loader of the block `hook-tracer/card`. Fix: Rename "
        "`negative.LoaderHookClash.loadCard`, such as to `loadCardCallback`.",
    ),
    "IntroLoadWithoutIntro": (
        9,
        "IntroLoadWithoutIntro.titles",
        "WPHX7309: `SettingsPage.of` sets `load` but no `intro`, and only an intro takes what `load` returns. Fix: Remove "
        "`load`.",
    ),
    "IntroLoaderOtherClass": (
        11,
        "IntroLoaderOtherClass.titles",
        "WPHX7036: `SettingsPage.of` loader `negative.IntroLoaderOtherClass.titles` parameter `settings` has type "
        "`fixture.settings.AdvancedSettings`, but the page passes its settings class "
        "`fixture.settings.GreetingSettings`. Fix: Change the type of `settings` to `GreetingSettings`.",
    ),
    "IntroLoadedMissing": (
        10,
        "fixture.markup.GreetingIntro.render",
        "WPHX7323: `SettingsPage.of` intro `fixture.markup.GreetingIntro.render` takes "
        "`(settings:fixture.settings.GreetingSettings)`, but the page passes it `GreetingSettings` and then what "
        "`negative.IntroLoadedMissing.titles` returns. Fix: Change the parameters of `fixture.markup.GreetingIntro.render` "
        "to `(settings:GreetingSettings, data:Array<String>)`.",
    ),
    "BlocksRenderHookClash": (
        13,
        "Card",
        "WPHX7031: `negative.BlocksRenderHookClash.renderCard` has the name of `renderCard`, the method that the "
        "generated PHP declares to render the block `hook-tracer/card`. Fix: Rename "
        "`negative.BlocksRenderHookClash.renderCard`, such as to `renderCardCallback`.",
    ),
    "BlocksRenderNotMarkup": (
        15,
        "BlocksRenderNotMarkup.show",
        "WPHX7037: `hook-tracer/card` render function `negative.BlocksRenderNotMarkup.show` is outside the markup "
        "package `fixture.markup`, whose markup escapes every value it prints. Fix: Move "
        "`negative.BlocksRenderNotMarkup.show` into `fixture.markup`.",
    ),
    "BlocksRenderFirstParameter": (
        16,
        "NegativeViews.titled",
        "WPHX7408: `hook-tracer/card` render function `fixture.markup.NegativeViews.titled` takes "
        "`(title:String)`, not the block's attributes class `Card` first. Fix: Change the parameters of "
        "`fixture.markup.NegativeViews.titled` to start with `card:Card`.",
    ),
    "BlocksRenderResult": (
        16,
        "NegativeViews.plain",
        "WPHX7059: `hook-tracer/card` render function `fixture.markup.NegativeViews.plain` returns `String`, but "
        "WordPress prints what a render function returns as HTML as it is. Fix: Change the return type of "
        "`fixture.markup.NegativeViews.plain` to `ServerMarkup`.",
    ),
    # Block context: declared with `context`, taken by render right after the attributes, of
    # String, Int and Bool fields, only by a dynamic block, and never as usesContext by hand.
    "BlocksContextUndeclared": (
        16,
        "NegativeViews.contextual",
        "WPHX7411: `hook-tracer/card` render function `fixture.markup.NegativeViews.contextual` takes `context:CardContext`, "
        "but the block declares no context class. Fix: Add `context: CardContext` to the options of `Blocks.dynamicBlock`.",
    ),
    "BlocksContextNotTaken": (
        18,
        "NegativeViews.card",
        "WPHX7408: `hook-tracer/card` render function `fixture.markup.NegativeViews.card` takes "
        "`(card:negative.blocks.Card)`, but the block passes it `Card` and then its context `CardContext`. Fix: "
        "Change the parameters of `fixture.markup.NegativeViews.card` to start with `card:Card, context:CardContext`.",
    ),
    "BlocksContextFieldType": (
        6,
        "public final ratio = 0.5;",
        "WPHX7056: Context field `FloatContext.ratio` has type `Float`, which the server cannot check in what "
        "WordPress gives the block. Fix: Give `ratio` the type `String`, `Int` or `Bool`.",
    ),
    "BlocksContextStatic": (
        15,
        "CardContext",
        "WPHX7403: `Blocks.staticBlock` sets `context`, but a static block shows the HTML that its save view stored "
        "in the post, so no render function receives a context. Fix: Remove `context`.",
    ),
    "BlocksUsesContextWritten": (
        15,
        '["postId"]',
        "WPHX7413: `Blocks.dynamicBlock` sets `usesContext`, which wphx writes from the block's context class. Fix: "
        "Replace it with `context: <a class whose fields are the context names>`, such as `context: CardContext`.",
    ),
    # The inner content: always passed, after the context and before the loader's result.
    "BlocksContentOptional": (
        16,
        "NegativeViews.optionalContent",
        "WPHX7034: `hook-tracer/card` render function `fixture.markup.NegativeViews.optionalContent` parameter "
        "`content` is optional, but the block always passes its inner content, which is empty when it has none. "
        "Fix: Remove the `?` or the default value of `content`.",
    ),
    "BlocksContentAfterLoaded": (
        18,
        "NegativeViews.contentAfterLoaded",
        "WPHX7408: `hook-tracer/card` render function `fixture.markup.NegativeViews.contentAfterLoaded` takes "
        "`(card:negative.blocks.Card, posts:Array<Post>, content:Block...`, with the inner content `content` after "
        "other values. Fix: Change the parameters of `fixture.markup.NegativeViews.contentAfterLoaded` to start with "
        "`card:Card, content:BlockContent`.",
    ),
    # A block's stylesheet: a literal path of a .css file (this compile names no asset roots).
    "BlocksStyleNotCss": (
        15,
        '"assets/card.scss"',
        "WPHX7410: `hook-tracer/card` `style` is `assets/card.scss`, which is not a relative path of a `.css` file. "
        'Fix: Set `style` to the path of the block\'s stylesheet from the project root, such as `"assets/card.css"`.',
    ),
    "BlocksStyleFileReference": (
        15,
        '"file:./style.css"',
        "WPHX7410: `hook-tracer/card` `style` is `file:./style.css`, a `block.json` file reference; write the path from "
        "the project root, not `file:`. Fix: Set `style` to the path of the block's stylesheet from the project root, "
        'such as `"assets/card.css"`.',
    ),
    # These two run with the project's asset roots; test/project-api/assets/card.css exists.
    "BlocksStyleMissing": (
        15,
        '"assets/missing.css"',
        "WPHX7410: `hook-tracer/card` `style` is `assets/missing.css`, which is not a file. "
        'Fix: Set `style` to the path of the block\'s stylesheet from the project root, such as `"assets/card.css"`.',
    ),
    "BlocksStyleCase": (
        15,
        '"assets/Card.css"',
        "WPHX7064: `hook-tracer/card` `style` is `assets/Card.css`, which is named `assets/card.css` on disk; wphx "
        'requires the exact letter case, as Linux does. Fix: Write `"assets/card.css"`.',
    ),
    # The PHP of other plugins that externs name. The last two run with the project's asset roots, as wphx compiles a project.
    "ExternPhpNotList": (
        8,
        '"stubs/old-shop.php"',
        'WPHX7023: `externPhp` is `"stubs/old-shop.php"`, not an array literal. Fix: Write `externPhp` as an array '
        'literal in the call, such as `externPhp: ["../old-shop/old-shop.php"]`.'
    ),
    "ExternPhpNotLiteral": (
        10,
        'ExternPhpNotLiteral.FILE',
        'WPHX7008: An entry of `externPhp` is `ExternPhpNotLiteral.FILE`, not a string literal. Fix: Write it as a '
        'string literal in quotes, such as `"../old-shop/old-shop.php"`.'
    ),
    "ExternPhpAbsolute": (
        8,
        '"/srv/old-shop/old-shop.php"',
        'WPHX7068: `externPhp` names `/srv/old-shop/old-shop.php`, which is not a path of a `.php` file from the project '
        'root. Fix: Write the path from the project root to a PHP file that declares the functions or classes '
        'that your externs name, such as `"../old-shop/old-shop.php"`.'
    ),
    "ExternPhpParentInside": (
        8,
        '"stubs/../../old-shop.php"',
        'WPHX7068: `externPhp` names `stubs/../../old-shop.php`, which is not a path of a `.php` file from the project '
        'root. Fix: Write the path from the project root to a PHP file that declares the functions or classes '
        'that your externs name, such as `"../old-shop/old-shop.php"`.'
    ),
    "ExternPhpMissing": (
        8,
        '"../missing-shop/old-shop.php"',
        'WPHX7068: `externPhp` names `../missing-shop/old-shop.php`, which is not a file. '
        'Fix: Write the path from the project root to a PHP file that declares the functions or classes '
        'that your externs name, such as `"../old-shop/old-shop.php"`.'
    ),
    "ExternPhpCase": (
        8,
        '"../project-api/assets/Old-Shop.php"',
        'WPHX7064: `externPhp` names `../project-api/assets/Old-Shop.php`, which is named `../project-api/assets/old-shop.php` '
        'on disk; wphx requires the exact letter case, as Linux does. Fix: Write `"../project-api/assets/old-shop.php"`.'
    ),
    # WordPress gives postId, postType and queryId with their own types and only under their own names.
    "BlocksContextCoreType": (
        5,
        'public final postId = "";',
        "WPHX7056: Context field `CoreTypeContext.postId` has type `String`, but WordPress gives `postId` as an `Int`. "
        "Fix: Give `postId` the type `Int`.",
    ),
    "BlocksContextCoreName": (
        5,
        "public final postID = 0;",
        "WPHX7412: Context field `CoreNameContext.postID` is not WordPress's context value `postId`, which WordPress gives "
        "under that name only. Fix: Rename `postID` to `postId`.",
    ),
    "BlocksStyleNotLiteral": (
        17,
        "STYLE",
        "WPHX7008: `hook-tracer/card` `style` is `STYLE`, not a string literal. Fix: Write it as a string literal in "
        'quotes, such as `"assets/card.css"`.',
    ),
    # The view script runs in the browser.
    "BlocksViewScriptInMarkup": (
        15,
        "NegativeViews.card",
        "WPHX7602: `hook-tracer/card` view script function `fixture.markup.NegativeViews.card` is outside the editor "
        "package `fixture.editor`, which holds the plugin's browser code. Fix: Move `fixture.markup.NegativeViews.card` "
        "into `fixture.editor`.",
    ),
    "BlocksStaticWithRender": (
        17,
        "NegativeViews.card",
        "WPHX7403: `Blocks.staticBlock` sets `render`, but a static block shows the HTML that its save view "
        "stored in the post. Fix: Remove `render`.",
    ),
    "BlocksDynamicWithSave": (
        16,
        "NoteViews.save",
        "WPHX7403: `Blocks.dynamicBlock` sets `save`, but WordPress renders a dynamic block on every page view, "
        "so it saves no HTML. Fix: Remove `save`.",
    ),
    "BlocksMissingRender": (
        11,
        '{title: "Card", category: Widgets, edit: NoteViews.edit}',
        "WPHX7060: `Blocks.dynamicBlock` sets no `render`, the markup function that writes the block's HTML. Fix: "
        "Add `render` to the options, such as `render: CardViews.render`.",
    ),
    "BlocksDeprecatedOutside": (
        11,
        'Blocks.deprecated(Card, {version: "1.0.0", save: NoteViews.save})',
        "WPHX7402: `Blocks.deprecated` is called outside the `deprecations` of a `Blocks.staticBlock`, so it describes no "
        "block. Fix: Move this `Blocks.deprecated` call into the `deprecations` array of the `Blocks.staticBlock` whose "
        "earlier saved form it describes.",
    ),
    # The options are optional in the macro's signature only; the fix keeps the attributes class as written.
    "BlocksDynamicWithoutOptions": (
        9,
        "Blocks.dynamicBlock(Card)",
        "WPHX7063: `Blocks.dynamicBlock` is called without options. Fix: Pass the options as an object literal, such as "
        '`Blocks.dynamicBlock(Card, {title: "Card", category: Widgets, edit: CardViews.edit, render: CardViews.render})`.',
    ),
    "BlocksStaticWithoutOptions": (
        9,
        "Blocks.staticBlock(Note)",
        "WPHX7063: `Blocks.staticBlock` is called without options. Fix: Pass the options as an object literal, such as "
        '`Blocks.staticBlock(Note, {title: "Note", category: Text, edit: NoteViews.edit, save: NoteViews.save})`.',
    ),
    # An attributes class written as `null` names no class to show in the fix.
    "BlocksAttributesNullWithoutOptions": (
        8,
        "Blocks.staticBlock(null)",
        "WPHX7063: `Blocks.staticBlock` is called without options. Fix: Pass the options as an object literal, such as "
        '`Blocks.staticBlock(Card, {title: "Card", category: Text, edit: CardViews.edit, save: CardViews.save})`.',
    ),
    # Options written as `null` are written, and not an object literal, as before the options could be left out.
    "BlocksOptionsNull": (
        9,
        "null",
        "WPHX7012: `Blocks.dynamicBlock` options are `null`, not an object literal. Fix: Write the options as an object "
        'literal in the call, such as `{title: "Card", category: Widgets, edit: CardViews.edit, render: CardViews.render}`.',
    ),
    "BlocksWithoutArguments": (
        8,
        "Blocks.dynamicBlock()",
        "WPHX7062: `Blocks.dynamicBlock` is called without arguments. Fix: Complete the call, such as "
        '`Blocks.dynamicBlock(Card, {title: "Card", category: Widgets, edit: CardViews.edit, render: CardViews.render})`.',
    ),
    # Both compiles check the deprecations' arguments, which only the editor compile reads otherwise; the fix names the
    # earlier attributes class as written, or, without one, the block's own.
    "BlocksDeprecationWithoutOptions": (
        17,
        "Blocks.deprecated(Card)",
        "WPHX7063: `Blocks.deprecated` is called without options. Fix: Pass the options as an object literal, such as "
        '`Blocks.deprecated(Card, {version: "1.0.0", save: CardViews.save, migrate: CardViews.migrate})`.',
    ),
    "BlocksDeprecationOptionsNull": (
        17,
        "null",
        "WPHX7012: `Blocks.deprecated` options are `null`, not an object literal. Fix: Write the options as an object "
        'literal in the call, such as `{version: "1.0.0", save: CardViews.save, migrate: CardViews.migrate}`.',
    ),
    "BlocksDeprecationWithoutArguments": (
        16,
        "Blocks.deprecated()",
        "WPHX7062: `Blocks.deprecated` is called without arguments. Fix: Complete the call, such as "
        '`Blocks.deprecated(OldNote, {version: "1.0.0", save: OldNoteViews.save, migrate: OldNoteViews.migrate})`.',
    ),
    # Outside the deprecations, where the call is, not its arguments, is the mistake.
    "BlocksDeprecatedOutsideWithoutOptions": (
        10,
        "Blocks.deprecated(Card)",
        "WPHX7402: `Blocks.deprecated` is called outside the `deprecations` of a `Blocks.staticBlock`, so it describes no "
        "block. Fix: Move this `Blocks.deprecated` call into the `deprecations` array of the `Blocks.staticBlock` whose "
        "earlier saved form it describes.",
    ),
    # Editor entries (Editor.sidebar, Editor.store, Editor.onLoad) in the
    # server compile, which sees the editor package fixture.editor as stubs.
    "EditorEntryNotCall": (
        10,
        "Board.watch",
        "WPHX7024: `editor` entry `Board.watch` is not an `Editor.sidebar`, `Editor.metaPanel`, `Editor.store` or "
        "`Editor.onLoad` call. Fix: Write the entry as one call, such as `Editor.sidebar(Readiness.render, {title: "
        '"Readiness"})`.',
    ),
    "EditorNotArray": (
        10,
        "Board.entries",
        "WPHX7023: `editor` is `Board.entries`, not an array literal. Fix: Write `editor` as an array literal in "
        'the call, such as `editor: [Editor.sidebar(Readiness.render, {title: "Readiness"})]`.',
    ),
    "EditorOutsidePlugin": (
        9,
        "Editor.onLoad(Board.watch)",
        "WPHX7025: `Editor.onLoad` is called outside the `editor` of `WordPress.plugin`, so it adds nothing to "
        "the editor. Fix: Move this `Editor.onLoad` call into the `editor` array of `WordPress.plugin`.",
    ),
    "EditorMemberOutsideEditor": (
        10,
        "NegativeTitles.decorate",
        "WPHX7602: `Editor.onLoad` function `negative.NegativeTitles.decorate` is outside the editor package "
        "`fixture.editor`, whose code runs in the browser. Fix: Move `negative.NegativeTitles.decorate` into "
        "`fixture.editor`.",
    ),
    "EditorSidebarViewNotMember": (
        10,
        "() -> null",
        "WPHX7026: `Editor.sidebar` view is the anonymous function `() -> null`, which has no name that the "
        "editor script can register. Fix: Declare the callback as a named `public static function` and pass its "
        "name.",
    ),
    "EditorStoreTwice": (
        10,
        "Board.store",
        "WPHX7605: `Editor.store` names `fixture.editor.Board.store` twice, and WordPress's data registry "
        "registers a store once. Fix: Remove this `Editor.store(Board.store)` entry.",
    ),
    "EditorOnLoadTwice": (
        10,
        "Board.watch",
        "WPHX7605: `Editor.onLoad` names `fixture.editor.Board.watch` twice, so the editor script would call it "
        "twice. Fix: Remove this `Editor.onLoad(Board.watch)` entry.",
    ),
    "EditorSidebarDuplicateName": (
        12,
        "Readiness.compact",
        "WPHX7604: Two sidebars are named `hook-tracer-readiness`, and WordPress registers one editor plugin per "
        'name. Fix: Give this sidebar another name, such as `name: "hook-tracer-readiness-2"`.',
    ),
    "EditorSidebarNoTitle": (
        10,
        '{postTypes: ["post"]}',
        "WPHX7060: `Editor.sidebar` sets no `title`, the text that heads the sidebar and names it in the editor's "
        'Options menu. Fix: Add `title` to the options, such as `title: "Readiness"`.',
    ),
    "EditorSidebarWithoutOptions": (
        9,
        "Editor.sidebar(Readiness.render)",
        "WPHX7063: `Editor.sidebar` is called without options. Fix: Pass the options as an object literal, such as "
        '`Editor.sidebar(Readiness.render, {title: "Readiness"})`.',
    ),
    "EditorSidebarOptionsNull": (
        9,
        "null",
        "WPHX7012: `Editor.sidebar` options are `null`, not an object literal. Fix: Write the options as an object "
        'literal in the call, such as `{title: "Readiness"}`.',
    ),
    "EditorSidebarWithoutArguments": (
        8,
        "Editor.sidebar()",
        "WPHX7062: `Editor.sidebar` is called without arguments. Fix: Complete the call, such as "
        '`Editor.sidebar(Readiness.render, {title: "Readiness"})`.',
    ),
    "EditorStoreWithoutArguments": (
        7,
        "Editor.store()",
        "WPHX7062: `Editor.store` is called without arguments. Fix: Complete the call, such as "
        "`Editor.store(TodoStore.store)`.",
    ),
    "EditorOnLoadWithoutArguments": (
        7,
        "Editor.onLoad()",
        "WPHX7062: `Editor.onLoad` is called without arguments. Fix: Complete the call, such as "
        "`Editor.onLoad(TodoStore.watch)`.",
    ),
    "EditorSidebarTitleNotLiteral": (
        10,
        "Board.title",
        "WPHX7008: `Editor.sidebar` `title` is `Board.title`, not a string literal, so the editor script cannot "
        'translate it. Fix: Write it as a string literal in quotes, such as `title: "Readiness"`.',
    ),
    "EditorSidebarTitleSpaces": (
        10,
        '"Readiness "',
        'WPHX7606: `Editor.sidebar` title `Readiness ` has a space at one end. Fix: Write it as `"Readiness"`.',
    ),
    "EditorSidebarUnknownOption": (
        10,
        '"yes"',
        "WPHX7007: `Editor.sidebar` has no option `icon`. Fix: Rename `icon` to `title`, `postTypes` or `name`, "
        "or remove it.",
    ),
    "EditorSidebarNameOneWord": (
        10,
        '"readiness"',
        "WPHX7603: `Editor.sidebar` name `readiness` is one word. Fix: Name the sidebar with `name: "
        '"hook-tracer-readiness"`.',
    ),
    "EditorSidebarNameNotLiteral": (
        10,
        "Board.title",
        "WPHX7008: `Editor.sidebar` `name` is `Board.title`, not a string literal. Fix: Write it as a string "
        'literal in quotes, such as `name: "hook-tracer-readiness"`.',
    ),
    "EditorSidebarDerivedNameInvalid": (
        10,
        "Readiness.render",
        "WPHX7603: `Editor.sidebar` would name the sidebar `2fa-tools-readiness` from the plugin slug `2fa-tools` "
        "and the class `Readiness`, and that name does not start with a lowercase letter. Fix: Name the sidebar "
        'with `name: "my-2fa-tools-readiness"`.',
    ),
    "EditorSidebarPostTypesEmpty": (
        10,
        "[]",
        "WPHX7608: `Editor.sidebar` `postTypes` lists no post type. Fix: Remove `postTypes`.",
    ),
    "EditorSidebarPostTypeInvalid": (
        11,
        '"Page"',
        "WPHX7609: `Editor.sidebar` post type `Page` has the character `P`. Fix: Rename the post type to `page`.",
    ),
    "EditorSidebarPostTypeTwice": (
        11,
        '"post"',
        "WPHX7610: `Editor.sidebar` `postTypes` lists `post` twice. Fix: Remove one of the two `post` entries.",
    ),
    "BlocksEntryNotCall": (
        9,
        "banner",
        "WPHX7024: `blocks` entry `banner` is not a `Blocks.dynamicBlock` or `Blocks.staticBlock` call. Fix: "
        'Write the entry as one call, such as `Blocks.staticBlock(Note, {title: "Note", category: Text, edit: '
        "NoteViews.edit, save: NoteViews.save})`.",
    ),
    "BlocksOptionsNotObject": (
        10,
        "options",
        "WPHX7012: `Blocks.staticBlock` options are `options`, not an object literal. Fix: Write the options as "
        'an object literal in the call, such as `{title: "Note", category: Text, edit: NoteViews.edit, save: '
        "NoteViews.save}`.",
    ),
    # Compiled as the project 2fa-tools (PROJECT_IDS).
    "BlocksDerivedNameInvalid": (
        11,
        "Note",
        "WPHX7405: `Blocks.staticBlock` would name the block `2fa-tools/note` from the plugin slug `2fa-tools` "
        "and the class `Note`, and that name has the part `2fa-tools`, which does not start with a lowercase "
        'letter. Fix: Name the block with `name: "my-2fa-tools/note"`.',
    ),
    # An underscore stays in the derived name; the suggestion turns it into a hyphen.
    "BlocksDerivedNameUnderscore": (
        11,
        "My_Card",
        "WPHX7405: `Blocks.staticBlock` would name the block `hook-tracer/my_-card` from the plugin slug "
        "`hook-tracer` and the class `My_Card`, and that name has the character `_`. Fix: Name the block with "
        '`name: "hook-tracer/my-card"`.',
    ),
    "BlocksNameCore": (
        12,
        '"core/note"',
        "WPHX7406: `Blocks.staticBlock` name `core/note` is in the namespace `core`, which belongs to WordPress's "
        'own blocks. Fix: Name the block with `name: "hook-tracer/note"`.',
    ),
    # Compiled as the project core (PROJECT_IDS).
    "BlocksDerivedNameCore": (
        11,
        "Note",
        "WPHX7406: `Blocks.staticBlock` would name the block `core/note` from the plugin slug `core` and the "
        "class `Note`, but the namespace `core` belongs to WordPress's own blocks. Fix: Name the block with "
        '`name: "core-blocks/note"`.',
    ),
    "BlocksNameInvalid": (
        12,
        '"hook-tracer/Note"',
        "WPHX7405: `Blocks.staticBlock` name `hook-tracer/Note` has the character `N`. Fix: Name the block with "
        '`name: "hook-tracer/note"`.',
    ),
    "BlocksAttributesMarkupField": (
        7,
        "public final html:ServerMarkup;",
        "WPHX7056: Attribute `MarkupFieldCard.html` has type `ServerMarkup`, which the server cannot check in "
        "what a post stores. Fix: Give `html` the type `String`, `Int`, `Bool` or an enum abstract over `String`.",
    ),
    "BlocksAttributesAliasField": (
        9,
        "public final html:Html;",
        "WPHX7056: Attribute `AliasFieldCard.html` has type `negative.blocks.Html`, which the server cannot check "
        "in what a post stores. Fix: Give `html` the type `String`, `Int`, `Bool` or an enum abstract over `String`.",
    ),
    "BlocksAttributesAbstractField": (
        7,
        "public final headline:Headline;",
        "WPHX7056: Attribute `AbstractFieldCard.headline` has type `negative.blocks.Headline`, which the server "
        "cannot check in what a post stores. Fix: Give `headline` the type `String`, `Int`, `Bool` or an enum abstract over `String`.",
    ),
    "BlocksAttributesPrivateField": (
        7,
        'final secret = "";',
        "WPHX7055: Attribute `PrivateFieldCard.secret` is not `public`. Fix: Declare it as `public final secret`.",
    ),
    "BlocksAttributesNoDefault": (
        5,
        "public final title:String;",
        "WPHX7057: Attribute `NoDefaultCard.title` has no default. Fix: Write its default as the initializer, "
        'such as `public final title = "";`.',
    ),
    "BlocksAttributesMethod": (
        7,
        "lines 7-9",
        "WPHX7053: Attributes class `negative.blocks.MethodCard` has the method `shout`, and in the editor the "
        "attributes are a plain object without methods. Fix: Move `shout` to another class.",
    ),
    "BlocksAttributesEnumField": (
        10,
        "public final tone = Tone.Info;",
        "WPHX7056: Attribute `EnumFieldCard.tone` has type `negative.blocks.Tone`, a Haxe `enum`, whose values are objects that a "
        "post cannot store. Fix: Give `tone` the type `Tone`, declared as `enum abstract Tone(String) {final Info = \"info\"; final Warning = \"warn\";}`.",
    ),
    "BlocksAttributesNotStructInit": (
        4,
        "lines 4-6",
        "WPHX7051: Attributes class `negative.blocks.PlainCard` has no `@:structInit`, which gives it the "
        "constructor that builds the attributes. Fix: Declare it as `@:structInit final class PlainCard`.",
    ),
    "BlocksAttributesStaticMember": (
        5,
        "public static final LIMIT = 3;",
        "WPHX7053: Attributes class `negative.blocks.StaticCard` has the static member `LIMIT`, and an attributes "
        "class holds only the attributes. Fix: Move `LIMIT` to another class.",
    ),
    "BlocksAttributesMutable": (
        5,
        'public var title = "";',
        "WPHX7055: Attribute `MutableCard.title` is not `final`. Fix: Declare it as `public final title`.",
    ),
    # The render adapter stores each attribute in a PHP variable of its name
    # (PluginBlockRenderAdapter): assigning $GLOBALS does not compile, and
    # assigning $block_attributes would make every later attribute its default.
    "BlocksAttributesSuperglobal": (
        6,
        'public final GLOBALS = "";',
        "WPHX7035: Attribute `SuperglobalCard.GLOBALS` has the name of the PHP superglobal `$GLOBALS`, and the "
        "generated PHP stores each attribute in a variable of its name. Fix: Rename `GLOBALS`, such as to "
        "`globals`.",
    ),
    "BlocksAttributesAdapterVariable": (
        6,
        'public final block_attributes = "";',
        "WPHX7407: Attribute `ShadowCard.block_attributes` has the name of the variable `$block_attributes` that "
        "the generated PHP of the render function uses itself. Fix: Rename `block_attributes`, such as to "
        "`blockAttributes`.",
    ),
    # The editor package is stubs in the server compiles (WordPress.stubPackage).
    "BlocksDynamicAttributesInEditor": (
        12,
        "FAQItem",
        "WPHX7021: Attributes class `fixture.editor.FAQItem` of `Blocks.dynamicBlock` is in the editor package "
        "`fixture.editor`, which runs in the browser. Fix: Move `fixture.editor.FAQItem` out of `fixture.editor`.",
    ),
    "BlocksAttributesInMarkup": (
        11,
        "Badge",
        "WPHX7020: Attributes class `fixture.markup.Badge` of `Blocks.staticBlock` is in the markup package "
        "`fixture.markup`, which the browser code cannot use. Fix: Move `fixture.markup.Badge` out of "
        "`fixture.markup`.",
    ),
    # A member that the stub scan saw: the call types against the stub, and the check after typing refuses it.
    "BlocksStubUse": (
        11,
        "Helpers.label",
        "WPHX7601: `negative.BlocksStubUse` uses `fixture.editor.Helpers` of the editor package `fixture.editor`, "
        "whose code runs in the browser. Fix: Move `fixture.editor.Helpers` out of `fixture.editor`, next to the "
        "entry point class.",
    ),
    # A stub named only as a type, with no call: a catch, a field type, a type parameter, an enum argument.
    "BlocksStubCatch": (
        13,
        "lines 13-15",
        "WPHX7601: `negative.BlocksStubCatch` uses `fixture.editor.Helpers` of the editor package "
        "`fixture.editor`, whose code runs in the browser. Fix: Move `fixture.editor.Helpers` out of "
        "`fixture.editor`, next to the entry point class.",
    ),
    "BlocksStubFieldType": (
        10,
        "public static var current:Null<Helpers> = null;",
        "WPHX7601: `negative.BlocksStubFieldType` uses `fixture.editor.Helpers` of the editor package "
        "`fixture.editor`, whose code runs in the browser. Fix: Move `fixture.editor.Helpers` out of "
        "`fixture.editor`, next to the entry point class.",
    ),
    "BlocksStubTypeParameter": (
        10,
        "public static final all:Array<Helpers> = [];",
        "WPHX7601: `negative.BlocksStubTypeParameter` uses `fixture.editor.Helpers` of the editor package "
        "`fixture.editor`, whose code runs in the browser. Fix: Move `fixture.editor.Helpers` out of "
        "`fixture.editor`, next to the entry point class.",
    ),
    "BlocksStubEnumArgument": (
        12,
        "Shown(helpers:Helpers);",
        "WPHX7601: `negative.StubState` uses `fixture.editor.Helpers` of the editor package `fixture.editor`, "
        "whose code runs in the browser. Fix: Move `fixture.editor.Helpers` out of `fixture.editor`, next to the "
        "entry point class.",
    ),
    # A member that the stub scan missed (`static` and `function` on two lines): Haxe's own error, still positioned.
    "BlocksStubMissedMember": (11, "split", "Class<fixture.editor.Helpers> has no field split"),
    "BlocksHookEditorCallback": (
        9,
        "Helpers.label",
        "WPHX7021: `Hook.filter` callback `fixture.editor.Helpers.label` is in the editor package `fixture.editor`, "
        "which runs in the browser. Fix: Move `fixture.editor.Helpers.label` out of `fixture.editor`.",
    ),
    "SettingsInEditorStub": (
        9,
        "FAQItem",
        "WPHX7021: Settings class `fixture.editor.FAQItem` is in the editor package `fixture.editor`, which runs in the "
        "browser. Fix: Move `fixture.editor.FAQItem` out of `fixture.editor`.",
    ),
    "SettingsRenderUnlisted": (
        18,
        "NegativeViews.unlisted",
        "WPHX7325: `hook-tracer/card` render function `fixture.markup.NegativeViews.unlisted` parameter `settings` has type "
        "`negative.settings.AdvancedSettings`, which is not a settings class that `WordPress.plugin` lists. Fix: Change "
        "the type of `settings` to `negative.settings.GreetingSettings`.",
    ),
    "SettingsResponseField": (
        9,
        "SettingsResponseField.show",
        "WPHX7221: `Rest.get` handler `negative.SettingsResponseField.show` response field `settings` is the settings "
        "class `negative.settings.GreetingSettings`, which the route would send to anyone it answers. Fix: Replace "
        "`settings` with fields that hold only the settings the route needs.",
    ),
    # A settings page intro is server HXX that the page prints without escaping it again: a
    # markup-package function that returns exactly ServerMarkup and takes its page's class.
    "SettingsIntroNone": (
        9,
        "fixture.markup.GreetingIntro.none",
        "WPHX7323: `SettingsPage.of` intro `fixture.markup.GreetingIntro.none` takes `()`, but the page passes it "
        "`GreetingSettings`. Fix: Change the parameters of `fixture.markup.GreetingIntro.none` to "
        "`(settings:GreetingSettings)`.",
    ),
    "SettingsIntroNullable": (
        9,
        "fixture.markup.GreetingIntro.maybe",
        "WPHX7059: `SettingsPage.of` intro `fixture.markup.GreetingIntro.maybe` returns `Null<ServerMarkup>`, but "
        "the page prints the intro as HTML as it is. Fix: Change the return type of "
        "`fixture.markup.GreetingIntro.maybe` to `ServerMarkup`.",
    ),
    "SettingsIntroOptional": (
        10,
        "fixture.markup.GreetingIntro.optional",
        "WPHX7323: `SettingsPage.of` intro `fixture.markup.GreetingIntro.optional` takes "
        "`(?settings:Null<fixture.settings.GreetingSettings>)`, but the page passes it `GreetingSettings`. Fix: Change the "
        "parameters of `fixture.markup.GreetingIntro.optional` to `(settings:GreetingSettings)`.",
    ),
    "SettingsIntroOtherClass": (
        10,
        "fixture.markup.GreetingIntro.advanced",
        "WPHX7323: `SettingsPage.of` intro `fixture.markup.GreetingIntro.advanced` takes "
        "`(settings:fixture.settings.AdvancedSettings)`, but the page passes it `GreetingSettings`. Fix: Change the "
        "parameters of `fixture.markup.GreetingIntro.advanced` to `(settings:GreetingSettings)`.",
    ),
    "SettingsIntroOutsidePackage": (
        10,
        "render",
        "WPHX7037: `SettingsPage.of` intro `negative.SettingsIntroOutsidePackage.render` is outside the markup package "
        "`fixture.markup`, whose markup escapes every value it prints. Fix: Move "
        "`negative.SettingsIntroOutsidePackage.render` into `fixture.markup`.",
    ),
    "SettingsIntroReturnType": (
        9,
        "fixture.markup.GreetingIntro.plain",
        "WPHX7059: `SettingsPage.of` intro `fixture.markup.GreetingIntro.plain` returns `String`, but the page prints the "
        "intro as HTML as it is. Fix: Change the return type of `fixture.markup.GreetingIntro.plain` to `ServerMarkup`.",
    ),
    # The private stock compile checks the planned methods by name and type
    # (WordPress.checkPrivateCallbacks), so a rewritten plan cannot turn a WordPress argument
    # into a settings object or name another settings class. Compiled with the planned
    # signature (FIXTURE_DEFINES).
    "PrivateArgumentRenamed": (
        10,
        "lines 10-12",
        "WPHX7005: The plugin plan calls "
        "`negative.PrivateArgumentRenamed.noteMenu(context:negative.settings.GreetingSettings)`, but the source "
        "declares `negative.PrivateArgumentRenamed.noteMenu` as `(context:String) -> Void`" + PLANNED,
    ),
    # The private compile also types the plugin declaration and compares its
    # settings with the plan's (FIXTURE_DEFINES: the planned text, written by
    # hand in test/project-api/planned/).
    "PlannedSanitizeDropped": (
        14,
        "NegativeSettings.cleanText",
        "WPHX7005: The plugin plan has no sanitize method for `GreetingSettings.greeting`, but the source "
        "declares `negative.NegativeSettings.cleanText`" + PLANNED,
    ),
    "PlannedDefaultChanged": (
        5,
        'public final greeting = "Hello";',
        'WPHX7005: The plugin plan has the default of `GreetingSettings.greeting` as `"Howdy"`, but the class '
        'declares `"Hello"`' + PLANNED,
    ),
    # A rewritten plan that changes a route's answer fails in the private compile, at the handler.
    "PrivateResponseChanged": (
        9,
        "lines 9-11",
        "WPHX7005: The plugin plan checks that `negative.PrivateResponseChanged.all` answers `Array<String>`, but "
        "`negative.PrivateResponseChanged.all` returns `Array<{id:Int,title:String}>`" + PLANNED,
    ),
    # The markup side of a rewritten plan: the reflaxe.php compile checks the parameter
    # that takes the loader's result against wordpress-hx-markup-loaded ...
    "MarkupLoadedNarrowed": (
        26,
        "lines 26-28",
        "WPHX7005: The plugin plan passes `fixture.markup.NegativeViews.loaded` its parameter `posts` with the "
        'field `status` as `String in ["publish"]`, but the markup package declares `String in '
        '["publish","future","draft","pending","private"]`' + PLANNED,
    ),
    # ... and a plan without the loader no longer passes the posts the render function takes.
    "MarkupLoaderDropped": (
        26,
        "lines 26-28",
        "WPHX7005: The plugin plan renders the block `hook-tracer/card` with "
        "`fixture.markup.NegativeViews.loaded(card:negative.blocks.Card):ServerMarkup`, but the markup package "
        "declares `fixture.markup.NegativeViews.loaded` as `(card:negative.blocks.Card, posts:Array<Post>) -> "
        "ServerMarkup`" + PLANNED,
    ),
    # Generated PHP calls every callback by name, so none may be inline. The stock
    # compile removes inline from markup functions (WordPress.markupSignatures) but
    # marks them, so a markup hook callback, render function or intro is refused
    # at its registration with the same message as a loader ...
    "MarkupInlineHookCallback": (
        9,
        "InlineViews.title",
        "WPHX7028: `Hook.filter` callback `fixture.markup.InlineViews.title` is `inline`, so the generated PHP cannot "
        "call it by its name. Fix: Remove `inline` from the declaration of `fixture.markup.InlineViews.title`.",
    ),
    "MarkupInlineRender": (
        16,
        "InlineViews.card",
        "WPHX7028: `hook-tracer/card` render function `fixture.markup.InlineViews.card` is `inline`, so the generated "
        "PHP cannot call it by its name. Fix: Remove `inline` from the declaration of `fixture.markup.InlineViews.card`.",
    ),
    "MarkupInlineIntro": (
        10,
        "InlineViews.intro",
        "WPHX7028: `SettingsPage.of` intro `fixture.markup.InlineViews.intro` is `inline`, so the generated PHP cannot "
        "call it by its name. Fix: Remove `inline` from the declaration of `fixture.markup.InlineViews.intro`.",
    ),
    "LoaderInline": (
        17,
        "LoaderInline.posts",
        "WPHX7028: `hook-tracer/card` loader `negative.LoaderInline.posts` is `inline`, so the generated PHP cannot call "
        "it by its name. Fix: Remove `inline` from the declaration of `negative.LoaderInline.posts`.",
    ),
    # ... and the reflaxe.php compile, which keeps inline, says the same at the function.
    "MarkupInlinePlanned": (
        13,
        "lines 13-15",
        "WPHX7028: Markup function `fixture.markup.InlineViews.card` is `inline`, so the generated PHP cannot "
        "call it by its name. Fix: Remove `inline` from the declaration of `fixture.markup.InlineViews.card`.",
    ),
    # A loader's planned result is checked the same way (wordpress-hx-private-loader-results).
    "PrivateLoaderResultChanged": (
        9,
        "lines 9-11",
        "WPHX7005: The plugin plan checks that the loader `negative.PrivateLoaderResultChanged.newest` returns "
        "`Array<String>`, but `negative.PrivateLoaderResultChanged.newest` returns `Array<{id:Int,title:String}>`" + PLANNED,
    ),
    # The planned constants of an enum abstract are part of the answer.
    "PrivateResponseEnumChanged": (
        15,
        "lines 15-17",
        "WPHX7005: The plugin plan checks that `negative.PrivateResponseEnumChanged.shades` answers `Array<String "
        'in ["light"]>`, but `negative.PrivateResponseEnumChanged.shades` returns `Array<String in '
        '["light","dark"]>`' + PLANNED,
    ),
    # The plan check compiles the configured entry point (FIXTURE_DEFINES), which
    # must hold the declaration.
    "EntryPointElsewhere": (
        8,
        "lines 8-10",
        "WPHX7004: `WordPress.plugin` is in `negative.EntryPointElsewhere`, but `entryPoint` in `wordpress-hx.json` is "
        "`negative.Site`. Fix: Move this `WordPress.plugin` call into `negative.Site`.",
    ),
    "PlannedNoPlugin": (
        7,
        "lines 7-9",
        "WPHX7014: The entry point `negative.PlannedNoPlugin` declares no `WordPress.plugin`. Fix: Declare the plugin in "
        "`negative.PlannedNoPlugin`, such as `public static final definition = WordPress.plugin();`.",
    ),
    "PrivateSettingsClass": (
        11,
        "lines 11-13",
        "WPHX7005: The plugin plan calls "
        "`negative.PrivateSettingsClass.note(settings:negative.settings.AdvancedSettings)`, but the source "
        "declares `negative.PrivateSettingsClass.note` as `(settings:negative.settings.GreetingSettings) -> Void`" + PLANNED,
    ),
    # Lifecycle callbacks. WordPress 7.0 activate_plugin() fires do_action( "activate_{$plugin}", $network_wide )
    # and deactivate_plugins() do_action( "deactivate_{$plugin}", $network_deactivating ), both bool;
    # uninstall_plugin() includes uninstall.php, which calls the uninstall callback with nothing.
    "LifecycleWrongArgument": (
        6,
        "activate",
        "WPHX7036: `onActivate` callback `negative.LifecycleWrongArgument.activate` parameter `siteId` has type `Int`, "
        "but `activate_hook-tracer/hook-tracer.php` passes `networkWide:Bool` at position 1. Fix: Change the type of "
        "`siteId` to `Bool`.",
    ),
    "LifecycleTooManyArguments": (
        6,
        "deactivate",
        "WPHX7033: `onDeactivate` callback `negative.LifecycleTooManyArguments.deactivate` takes 2 parameters, but "
        "WordPress passes at most 1 argument to `deactivate_hook-tracer/hook-tracer.php`: `(networkDeactivating:Bool)`. "
        "Fix: Remove `again` from `negative.LifecycleTooManyArguments.deactivate`.",
    ),
    "LifecycleReturnsValue": (
        6,
        "activate",
        "WPHX7022: `onActivate` callback `negative.LifecycleReturnsValue.activate` returns `Bool`, which WordPress ignores. "
        "Fix: Change the return type of `negative.LifecycleReturnsValue.activate` to `Void`.",
    ),
    "LifecycleUninstallArgument": (
        6,
        "cleanup",
        "WPHX7803: `onUninstall` callback `negative.LifecycleUninstallArgument.cleanup` takes 1 parameter, but "
        "`uninstall.php` passes none. Fix: Remove the parameters of `negative.LifecycleUninstallArgument.cleanup`.",
    ),
    "LifecycleMarkupPackage": (
        6,
        "fixture.markup.GreetingIntro.render",
        "WPHX7020: `onUninstall` callback `fixture.markup.GreetingIntro.render` is in the markup package `fixture.markup`, "
        "which only renders HTML. Fix: Move `fixture.markup.GreetingIntro.render` out of `fixture.markup`.",
    ),
    "LifecycleEditorPackage": (
        6,
        "negative.editor.EditorCleanup.cleanup",
        "WPHX7021: `onUninstall` callback `negative.editor.EditorCleanup.cleanup` is in the editor package "
        "`negative.editor`, which runs in the browser. Fix: Move `negative.editor.EditorCleanup.cleanup` out of "
        "`negative.editor`.",
    ),
    "LifecycleAdapterCollision": (
        8,
        "decorate",
        "WPHX7032: `negative.NegativeTitles.decorate` and the lifecycle callback "
        "`negative.LifecycleAdapterCollision.decorate` would both become the method `decorate` of the generated "
        "PHP. Fix: Rename `negative.LifecycleAdapterCollision.decorate`, such as to `decorateCallback`.",
    ),
    "KeepDataWithoutSettings": (
        6,
        "true",
        "WPHX7802: `keepDataOnUninstall` is `true`, but the plugin declares no settings to keep. "
        "Fix: Remove `keepDataOnUninstall`.",
    ),
    "KeepDataNotLiteral": (
        9,
        "KEEP",
        "WPHX7801: `keepDataOnUninstall` is `KEEP`, not the literal `true` or `false`. "
        "Fix: Write `keepDataOnUninstall: true` or `keepDataOnUninstall: false`.",
    ),
    # Translatable text (wordpresshx.I18n): tr and trn refuse what translators
    # or WordPress's extractors cannot use, at the call.
    "TrNotLiteral": (
        11,
        "title",
        "WPHX7008: `tr` text is `title`, not a string literal, so translators and WordPress's extractors cannot read it. "
        "Fix: Write it as a string literal in quotes, such as `tr('Open $title')`.",
    ),
    "TrPrintfConversion": (
        11,
        '"Open %s"',
        TR_CONVERSION.format("%s"),
    ),
    "TrFloatValue": (
        12,
        "'Ratio $ratio'",
        "WPHX7862: `tr` value `$ratio` is a `Float`, whose digits translators cannot see. Fix: Format `ratio` as a "
        "`String` first, such as `final text = Std.string(Math.round(ratio * 100) / 100);`, and write `$text`.",
    ),
    "TrComputedValue": (
        12,
        "'Total ${count + 1}'",
        "WPHX7857: `tr` text holds `${count + 1}`, which is not a name or a field read. Fix: Assign `count + 1` to a "
        "local first, such as `final value = count + 1;`, and write `$value` in the text.",
    ),
    "TrOnlyValues": (
        11,
        "'$title'",
        "WPHX7860: `tr` text `$title` holds only values and no words to translate. Fix: Print the value without `tr`.",
    ),
    "TrBoolValue": (
        12,
        "'Long: $long'",
        "WPHX7863: `tr` value `$long` has type `Bool`, not `String` or `Int`. Fix: Convert `long` to a `String` or an "
        "`Int` in a local first, and write that local in the text.",
    ),
    "TrContextNotLiteral": (
        11,
        "title",
        'WPHX7008: `tr` `context` is `title`, not a string literal. Fix: Write it as a string literal in quotes, such as '
        '`context: "verb"`.',
    ),
    # domain is far from both options, so the fix lists them instead of guessing one.
    "TrUnknownOption": (
        11,
        '"other"',
        "WPHX7007: `tr` has no option `domain`. Fix: Rename `domain` to `context` or `comment`, or remove it.",
    ),
    "TrControlCharacter": (
        11,
        '"Line\\nbreak"',
        "WPHX7858: `tr` text contains the control character `\\n`. Fix: Remove `\\n` from the text; translate each line "
        "as its own text.",
    ),
    "TrTooManyValues": (
        15,
        "'$a and $b and $c and $d and $title'",
        "WPHX7852: `tr` text holds 5 values, and `tr` takes at most 4. Fix: Split the text into two texts.",
    ),
    "TrnCountNotInt": (
        11,
        "title",
        "WPHX7853: `trn` count `title` is a `String`, not an `Int`. Fix: Pass an `Int` as the count, such as `items.length`.",
    ),
    "TrPrintfFlags": (
        11,
        '"Total %5s"',
        TR_CONVERSION.format("%5s"),
    ),
    "TrPrintfLeftAlign": (
        11,
        '"Code %-3d"',
        TR_CONVERSION.format("%-3d"),
    ),
    "TrPrintfPrecision": (
        11,
        '"Price %.2f"',
        TR_CONVERSION.format("%.2f"),
    ),
    # A null value prints as "null" on the Haxe interpreter but as nothing in PHP.
    "TrNullableValue": (
        12,
        "'Hi $name'",
        "WPHX7861: `tr` value `$name` has type `Null<String>`, so it may be null. Fix: Read the value into a local with "
        'a default first, such as `final name = name ?? "";`, and write that local in the text.',
    ),
    # A count written over several lines is quoted on one line, its line breaks escaped and cut after 60
    # characters, so the report stays one line and wphx can read its code and fix back.
    "TrnCountMultiLine": (
        10,
        "lines 10-13",
        re.compile(
            r"WPHX7853: `trn` count `switch title \{\\n[^`]{44}\.\.\.` is a `String`, not an `Int`\. "
            r"Fix: Pass an `Int` as the count, such as `items\.length`\."
        ),
    ),
    "TrnNullableCount": (
        12,
        "count",
        "WPHX7854: `trn` count `count` has type `Null<Int>`, so it may be null. Fix: Pass `count ?? 0` as the count.",
    ),
    "TrCommentEndsComment": (
        11,
        '"a */ b"',
        "WPHX7856: `tr` `comment` contains `*/`, which would end the PHP comment it is printed in. Fix: Remove `*/` "
        "from the comment.",
    ),
    # WordPress 7.0 _load_textdomain_just_in_time() reports translations loaded
    # before after_setup_theme: a field initializer (static, instance, or a
    # function written in one) and __init__ can run when the class loads.
    "TrStaticInitializer": (7, 'tr(" (recipe)")', TR_INITIALIZER.format("the initializer of `TrStaticInitializer.suffix`")),
    "TrInstanceInitializer": (7, 'tr(" (recipe)")', TR_INITIALIZER.format("the initializer of `TrInstanceInitializer.suffix`")),
    "TrClosureInInitializer": (7, 'tr(" (recipe)")', TR_INITIALIZER.format("the initializer of `TrClosureInInitializer.labelled`")),
    "TrInit": (12, 'tr(" (recipe)")', TR_INITIALIZER.format("`__init__` of `TrInit`")),
    # A post type (WordPress.PostTypes.of) from a post type class, whose fields are its
    # post meta. The post type name is the option prefix and the class name in snake case
    # unless `name` gives one; WordPress refuses names over 20 characters (register_post_type)
    # and uses its own post types, taxonomies and query variables (class-wp.php). The URL
    # slug is the class name in kebab case unless `urlSlug` gives one; a type hidden from visitors
    # has none. Errors in a class are reported in its file.
    "ContentClassName": (
        4,
        "class FAQItem {}",
        "WPHX7951: Post type class `negative.content.FAQItem` has two capitals in a row in its name, and a post type class's name "
        "gives its post type name and URL slug. Fix: Rename `negative.content.FAQItem`, such as to `FaqItem`.",
    ),
    "ContentNameTooLong": (
        8,
        "RecipeIngredient",
        "WPHX7952: Post type class `negative.content.RecipeIngredient` gives the post type name `hook_tracer_recipe_ingredient`, "
        "which has 29 characters; WordPress allows 20. Fix: Add `name: \"ht_recipe_ingredient\"` to the post type, a name of at "
        "most 20 characters that starts with a prefix of your own.",
    ),
    "ContentInvalidName": (
        8,
        '"Task-Type"',
        'WPHX7953: `PostTypes.of` `name` is `Task-Type`, which starts with `T`, not a lowercase letter. Fix: Set `name` to `"ht_task"`.',
    ),
    "ContentReservedName": (
        8,
        '"page"',
        'WPHX7954: `PostTypes.of` `name` is `page`, a post type of WordPress itself. Fix: Set `name` to `"ht_task"`.',
    ),
    "ContentCommentHook": (
        8,
        '"comment"',
        'WPHX7954: Post type class `negative.content.Task` uses the name `comment`, which would reuse the WordPress REST hook `rest_after_insert_comment`. '
        'Fix: Set `name` to `"ht_task"`.',
    ),
    "ContentPasswordHook": (
        8,
        "Password",
        "WPHX7954: Post type class `negative.content.Password` uses the name `application_password`, which would "
        'reuse the WordPress REST hook `rest_after_insert_application_password`. Fix: Set `name` to `"a_password"`.',
    ),
    "ContentListedTwice": (
        8,
        "Task",
        "WPHX7955: Post type class `negative.content.Task` is listed twice in `postTypes`, and each post type class is one post "
        "type. Fix: Remove the second `PostTypes.of(Task)`.",
    ),
    "ContentNameTwice": (
        8,
        '"ht_job"',
        "WPHX7956: Post types `negative.content.Task` and `negative.content.Job` both have the name `ht_job`, and WordPress keeps "
        'one post type per name. Fix: Give `negative.content.Job` another name, such as `name: "ht_job_2"`.',
    ),
    "ContentSlugReserved": (
        8,
        "Embed",
        "WPHX7957: Post type class `negative.content.Embed` gives the URL slug `embed`, a query variable of WordPress itself. Fix: "
        'Give `negative.content.Embed` another URL slug, such as `urlSlug: "hook-tracer-embed"`.',
    ),
    "ContentSlugTwice": (
        10,
        "negative.content.other.Task",
        "WPHX7957: `negative.content.Task` and `negative.content.other.Task` both have the URL slug `task`, and WordPress serves one "
        'of them at a URL. Fix: Give `negative.content.other.Task` another URL slug, such as `urlSlug: "hook-tracer-task"`.',
    ),
    "ContentUrlSlugNotLiteral": (
        9,
        '"front-" + "desk"',
        'WPHX7008: `PostTypes.of` `urlSlug` is `"front-" + "desk"`, not a string literal. Fix: Write it as a string literal in '
        'quotes, such as `urlSlug: "hook-tracer-task"`.',
    ),
    "ContentUrlSlugInvalid": (
        9,
        '"Front Desk"',
        "WPHX7934: `PostTypes.of` `urlSlug` is `Front Desk`, which has `F`, and a URL slug has lowercase letters, digits and `-` only. "
        'Fix: Set `urlSlug` to `"front-desk"`.',
    ),
    "ContentUrlSlugNumber": (
        9,
        '"2026"',
        "WPHX7934: `PostTypes.of` `urlSlug` is `2026`, which has no letter, and WordPress uses numbers in URLs for dates and pages. "
        'Fix: Set `urlSlug` to `"hook-tracer-task"`.',
    ),
    "ContentUrlSlugReserved": (
        9,
        '"feed"',
        "WPHX7957: `PostTypes.of` `urlSlug` is `feed`, a query variable of WordPress itself. Fix: Give `negative.content.Task` another "
        'URL slug, such as `urlSlug: "hook-tracer-task"`.',
    ),
    "ContentUrlSlugTwice": (
        9,
        '"task"',
        "WPHX7957: `negative.content.Task` and `negative.content.Job` both have the URL slug `task`, and WordPress serves one of them "
        'at a URL. Fix: Give `negative.content.Job` another URL slug, such as `urlSlug: "hook-tracer-job"`.',
    ),
    "ContentUrlSlugHidden": (
        9,
        '"front-desk-tasks"',
        "WPHX7931: `PostTypes.of` sets `urlSlug` and `hiddenFromVisitors`, but a hidden post type has no pages, so it has no URL. Fix: "
        "Remove `urlSlug`. Only if every visitor may read these posts, remove `hiddenFromVisitors` instead.",
    ),
    "ContentSupportsNotList": (
        8,
        "Title",
        "WPHX7958: `PostTypes.of` `supports` is `Title`, not an array literal. Fix: Write `supports` as an array literal, such as "
        "`supports: [Title, Editor]`.",
    ),
    "ContentSupportTwice": (8, "Title", "WPHX7959: `PostTypes.of` `supports` lists `Title` twice. Fix: Remove the second `Title`."),
    "ContentSupportUnknown": (
        8,
        "Thumbnails",
        "WPHX7972: `PostTypes.of` `supports` names `Thumbnails`, which is not a `PostTypeSupport` constant. Fix: Rename "
        "`Thumbnails` to `Thumbnail`.",
    ),
    "ContentSupportNotConstant": (
        8,
        '"editor"',
        "WPHX7958: `PostTypes.of` `supports` entry `\"editor\"` is not a `PostTypeSupport` constant written in place. Fix: Write "
        "`supports` as an array literal, such as `supports: [Title, Editor]`.",
    ),
    "ContentFlagNotLiteral": (
        8,
        '"yes"',
        'WPHX7960: `PostTypes.of` `hasArchive` is `"yes"`, not the literal `true` or `false`. Fix: Write `hasArchive: true` or '
        "`hasArchive: false`.",
    ),
    "ContentHiddenArchive": (
        9,
        "true",
        "WPHX7931: `PostTypes.of` sets `hasArchive` and `hiddenFromVisitors`, but an archive is a page that lists the posts to "
        "visitors. Fix: Remove `hasArchive`. Only if every visitor may read these posts, remove "
        "`hiddenFromVisitors` instead.",
    ),
    "ContentHiddenComments": (
        9,
        "Comments",
        "WPHX7931: `PostTypes.of` `supports` lists `Comments`, but the post type is `hiddenFromVisitors`, and the site shows the "
        "comments on any published post. Fix: Remove `Comments`. Only if every visitor may read these posts, remove "
        "`hiddenFromVisitors` instead.",
    ),
    "ContentHiddenLink": (
        16,
        "task.link",
        "WPHX7932: `link` is read from a post of `negative.content.Task`, which is `hiddenFromVisitors`, so the post has no page "
        "and its URL opens nothing for a visitor. Fix: Remove `link`. Only if every visitor may read these posts, remove "
        "`hiddenFromVisitors` instead.",
    ),
    "ContentMenuIcon": (
        8,
        '"dashicons-list-view"',
        'WPHX7961: `PostTypes.of` `menuIcon` is `dashicons-list-view`, which starts with `dashicons-`. Fix: Set `menuIcon` to `"list-view"`.',
    ),
    "ContentUnknownMetadata": (
        5,
        "@:option",
        "WPHX7962: Post meta field `OptionTask.due` has the metadata `@:option`, which a post meta field does not take. Fix: "
        "Rename `@:option` to `@:label` or `@:key`, or remove it.",
    ),
    "ContentInvalidKey": (
        5,
        "@:key",
        'WPHX7963: Post meta field `DashKeyTask.due` has `@:key("due-date")`, which has `-`, a character that a meta key here does '
        'not take. Fix: Name the key of `due` with `@:key("due_date")`.',
    ),
    "ContentCoreKey": (
        5,
        "@:key",
        "WPHX7964: Post meta field `ThumbnailTask.image` stores the meta key `_thumbnail_id`, which WordPress itself uses. Fix: "
        'Store `image` under another key, such as with `@:key("_hook_tracer_image")`.',
    ),
    "ContentKeyTwice": (
        6,
        "@:key",
        "WPHX7965: Post meta fields `TwiceKeyTask.due` and `TwiceKeyTask.deadline` both store the meta key `due`; WordPress keeps "
        'one value per key and post. Fix: Store `deadline` under another key, such as with `@:key("_hook_tracer_deadline")`.',
    ),
    "ContentFieldType": (
        5,
        "public final ratio = 0.5;",
        "WPHX7056: Post meta field `RatioTask.ratio` has type `Float`, which post meta cannot hold here. Fix: Give `ratio` the "
        "type `String`, `Int`, `Bool` or an enum abstract over `String`.",
    ),
    # The sanitize method of a closed set takes and gives its constants, not text.
    "ContentSetSanitizeText": (
        8,
        "Shelves.clean",
        "WPHX7036: `ShelfTask.shelf` sanitize callback `negative.content.Shelves.clean` parameter `value` has type `String`, but "
        "`ShelfTask.shelf` holds a `negative.content.Shelf`. Fix: Change the type of `value` to `negative.content.Shelf`.",
    ),
    "ContentSetSanitizeResult": (
        8,
        "Shelves.shorten",
        "WPHX7322: `ShelfTask.shelf` sanitize callback `negative.content.Shelves.shorten` returns `String`, but "
        "`ShelfTask.shelf` holds a `negative.content.Shelf`. Fix: Change the return type of `negative.content.Shelves.shorten` to "
        "`negative.content.Shelf`.",
    ),
    # Who may write a meta value: `auth` adds a capability to edit_post on the post.
    "ContentAuthNotObject": (
        8,
        "ManageOptions",
        "WPHX7966: `auth` is `ManageOptions`, not an object literal. Fix: Write `auth` as an object literal, such as "
        "`auth: {due: ManageOptions}`.",
    ),
    "ContentAuthUnknownField": (
        8,
        "ManageOptions",
        "WPHX7967: `auth` names `estimat`, which is not a field of `Task`. Fix: Rename `estimat` to `estimate`, or remove it.",
    ),
    "ContentAuthNotInPlace": (
        8,
        "Tasks.reviewers",
        "WPHX7968: The `auth` capability of `Task.estimate` is `Tasks.reviewers`, not a `Capability` constant or a "
        "`Capability.custom` call written in place. Fix: Write the capability in `auth`, such as `auth: {estimate: ManageOptions}`.",
    ),
    "ContentAuthRefused": (
        8,
        'Capability.custom("edit_post")',
        "WPHX7969: The `auth` capability of `Task.estimate` is `edit_post`, which WordPress checks for one post, and the check "
        "here does not name the post. Fix: Give `estimate` a capability that some users have and that WordPress checks without "
        "naming an item, such as `ManageOptions`, or remove it from `auth`.",
    ),
    "ContentMetaOptionWithoutFields": (
        8,
        "{due: Tasks.cleanDue}",
        "WPHX7970: `PostTypes.of` sets `sanitize`, but the post type class `negative.content.Job` has no fields, so the post type "
        "has no meta. Fix: Remove `sanitize`.",
    ),
    "ContentSanitizeType": (
        8,
        "Tasks.cleanDue",
        "WPHX7036: `Task.estimate` sanitize callback `negative.content.Tasks.cleanDue` parameter `value` has type `String`, but "
        "`Task.estimate` holds an `Int`. Fix: Change the type of `value` to `Int`.",
    ),
    "ContentAdapterName": (
        8,
        "Tasks.register_post_types",
        "WPHX7031: `negative.content.Tasks.register_post_types` has the name of `register_post_types`, a method that the "
        "generated PHP declares for the plugin's post types and taxonomies. Fix: Rename `negative.content.Tasks.register_post_types`, such as "
        "to `registerPostTypes`.",
    ),
    # A post type with a field in auth gets the filter of its REST updates, whose name is taken too.
    "ContentFilterName": (
        8,
        "Tasks.meta_rest_unchanged_hook_tracer_task",
        "WPHX7031: `negative.content.Tasks.meta_rest_unchanged_hook_tracer_task` has the name of "
        "`meta_rest_unchanged_hook_tracer_task`, a method that the generated PHP declares for the plugin's post types and taxonomies. "
        "Fix: Rename `negative.content.Tasks.meta_rest_unchanged_hook_tracer_task`, such as to `metaRestUnchangedHookTracerTask`.",
    ),
    "ContentOutsideList": (
        8,
        "PostTypes.of(Task)",
        "WPHX7025: `PostTypes.of` is called outside the `postTypes` of `WordPress.plugin`, so it adds no post type. Fix: Move "
        "this `PostTypes.of` call into the `postTypes` array of `WordPress.plugin`.",
    ),
    "ContentNotAClass": (
        8,
        '"Task"',
        'WPHX7050: `PostTypes.of` is given `"Task"`, not the name of a class. Fix: Pass the class by its name, such as '
        "`PostTypes.of(Task)`.",
    ),
    "ContentWithoutArguments": (
        8,
        "PostTypes.of()",
        "WPHX7062: `PostTypes.of` is called without arguments. Fix: Complete the call, such as `PostTypes.of(Task)`.",
    ),
    # A taxonomy (WordPress.Taxonomies.of) from an empty taxonomy class: its name is the option
    # prefix and the class in snake case unless `name` gives one, at most 32 characters
    # (register_taxonomy in WordPress 7.0), and not a name of WordPress itself or of a post type
    # of the plugin, whose query variable it would share.
    "TaxonomyNameTooLong": (
        9,
        "SeasonalIngredientCategory",
        "WPHX7973: Taxonomy class `negative.content.SeasonalIngredientCategory` gives the taxonomy name "
        "`hook_tracer_seasonal_ingredient_category`, which has 40 characters; WordPress allows 32. Fix: Add "
        '`name: "ht_seasonal_ingredient_category"` to the taxonomy, a name of at most 32 characters that starts with a prefix '
        "of your own.",
    ),
    "TaxonomyInvalidName": (
        9,
        '"Topic-Name"',
        'WPHX7974: `Taxonomies.of` `name` is `Topic-Name`, which starts with `T`, not a lowercase letter. Fix: Set `name` to `"ht_topic"`.',
    ),
    "TaxonomyReservedName": (
        9,
        '"category"',
        'WPHX7954: `Taxonomies.of` `name` is `category`, a taxonomy of WordPress itself. Fix: Set `name` to `"ht_topic"`.',
    ),
    "TaxonomyListedTwice": (
        11,
        "Topic",
        "WPHX7975: Taxonomy class `negative.content.Topic` is listed twice in `taxonomies`, and each taxonomy class is one "
        "taxonomy. Fix: Remove the second `Taxonomies.of(Topic)`.",
    ),
    "TaxonomyUserHook": (
        9,
        '"user"',
        'WPHX7954: Taxonomy class `negative.content.Topic` uses the name `user`, which would reuse the WordPress REST hook `rest_after_insert_user`. '
        'Fix: Set `name` to `"ht_topic"`.',
    ),
    "TaxonomyNameTwice": (
        10,
        '"ht_job"',
        "WPHX7976: Taxonomy class `negative.content.Topic` has the name `ht_job` of the post type `negative.content.Job`, and "
        'WordPress gives each its query variable of that name. Fix: Give `negative.content.Topic` another name, such as `name: "ht_topic"`.',
    ),
    "TaxonomyFields": (
        5,
        'public final color = "";',
        "WPHX7977: Taxonomy class `negative.content.FieldTopic` has the field `color`, which would be term meta, and term meta is "
        "not supported yet. Fix: Remove the fields of `negative.content.FieldTopic`.",
    ),
    "TaxonomyWithoutPostTypes": (
        9,
        "Topic",
        "WPHX7978: Taxonomy class `negative.content.Topic` sets no `postTypes`, the post types whose posts its terms belong to. "
        "Fix: Add the post types, such as `postTypes: [Post]`.",
    ),
    "TaxonomyPostTypesNotList": (
        9,
        "Post",
        "WPHX7979: `Taxonomies.of` `postTypes` is `Post`, not an array literal. Fix: Write `postTypes` as an array literal, such as "
        "`postTypes: [Post]`.",
    ),
    # A post type is named by its class or as `Post` or `Page` (CorePostType), never by a string.
    "TaxonomyUnknownPostType": (
        9,
        "Job",
        "WPHX7980: `Taxonomies.of` `postTypes` entry `Job` names the class `negative.content.Job`, which `postTypes` of "
        "`WordPress.plugin` does not declare as a post type. Fix: Add `PostTypes.of(Job)` to `postTypes`, or name `Post` or `Page`.",
    ),
    "TaxonomyPostTypeForm": (
        9,
        '"post"',
        "WPHX7981: `Taxonomies.of` `postTypes` entry `\"post\"` names core's post type by string. Fix: Replace it with `Post`.",
    ),
    # A string names a post type: core's gets its CorePostType value in the fix, and any other the
    # plugin's first post type class, since a taxonomy attaches only to those.
    "TaxonomyPostTypeStringCore": (
        10,
        '"post"',
        "WPHX7981: `Taxonomies.of` `postTypes` entry `\"post\"` names core's post type by string. Fix: Replace it with `Post`.",
    ),
    "TaxonomyPostTypeString": (
        10,
        '"hook_tracer_task"',
        "WPHX7981: `Taxonomies.of` `postTypes` entry `\"hook_tracer_task\"` names a post type by string; a taxonomy attaches only to "
        "the plugin's post types, `Post` or `Page`. Fix: Replace it with a post type class, such as `Task`.",
    ),
    "TaxonomyPostTypeTwice": (
        9,
        "Post",
        "WPHX7982: `Taxonomies.of` `postTypes` names the post type `post` twice. Fix: Remove the second `Post`.",
    ),
    "TaxonomySlugTaken": (
        11,
        "negative.content.other.Task",
        "WPHX7957: `negative.content.Task` and `negative.content.other.Task` both have the URL slug `task`, and WordPress serves one "
        'of them at a URL. Fix: Give `negative.content.other.Task` another URL slug, such as `urlSlug: "hook-tracer-task"`.',
    ),
    "TaxonomyUrlSlugInvalid": (
        10,
        '"topics-"',
        "WPHX7934: `Taxonomies.of` `urlSlug` is `topics-`, which has a `-` that does not join two words. Fix: Set `urlSlug` to "
        '`"topics"`.',
    ),
    "TaxonomyUrlSlugTaken": (
        10,
        '"team-work"',
        "WPHX7957: `negative.content.Task` and `negative.content.Topic` both have the URL slug `team-work`, and WordPress serves one of "
        'them at a URL. Fix: Give `negative.content.Topic` another URL slug, such as `urlSlug: "hook-tracer-topic"`.',
    ),
    "TaxonomyUrlSlugHidden": (
        10,
        '"front-desk-topics"',
        "WPHX7931: `Taxonomies.of` sets `urlSlug`, but every post type of the taxonomy is `hiddenFromVisitors`, so its terms have no "
        "pages. Fix: Remove `urlSlug`. Only if every visitor may read these posts, remove `hiddenFromVisitors` instead.",
    ),
    # The rules of a post type class apply: its URL slug (`author`, which WordPress reads as a query
    # variable), its class name, and its display text.
    "TaxonomyReservedSlug": (
        9,
        "Author",
        "WPHX7957: Taxonomy class `negative.content.Author` gives the URL slug `author`, a query variable of WordPress itself. Fix: "
        'Give `negative.content.Author` another URL slug, such as `urlSlug: "hook-tracer-author"`.',
    ),
    "TaxonomyNameOfAnother": (
        11,
        '"ht_topic"',
        "WPHX7976: Taxonomies `negative.content.Topic` and `negative.content.Label` both have the name `ht_topic`, and WordPress keeps "
        'one taxonomy per name. Fix: Give `negative.content.Label` another name, such as `name: "ht_label"`.',
    ),
    "TaxonomySlugOfAnother": (
        11,
        "negative.content.other.Topic",
        "WPHX7957: `negative.content.Topic` and `negative.content.other.Topic` both have the URL slug `topic`, and WordPress serves one "
        'of them at a URL. Fix: Give `negative.content.other.Topic` another URL slug, such as `urlSlug: "hook-tracer-topic"`.',
    ),
    "TaxonomyClassName": (
        4,
        "class HTTPTopic {}",
        "WPHX7951: Taxonomy class `negative.content.HTTPTopic` has two capitals in a row in its name, and a taxonomy class's name "
        "gives its taxonomy name and URL slug. Fix: Rename `negative.content.HTTPTopic`, such as to `HttpTopic`.",
    ),
    "TaxonomyDisplayText": (
        9,
        '" Topic"',
        'WPHX7308: `Taxonomies.of` `singular` ` Topic` starts with a space. Fix: Write it as `"Topic"`.',
    ),
    # PostTypes.saved(postType) is the action save_post_<name>, whose callbacks take the post ID
    # (WordPress 7.0 wp_insert_post: do_action( "save_post_{$post->post_type}", $post_id, $post, $update )).
    "SavedUnknownType": (
        9,
        "Job",
        "WPHX7980: `PostTypes.saved` post type `Job` names the class `negative.content.Job`, which `postTypes` of "
        "`WordPress.plugin` does not declare as a post type. Fix: Add `PostTypes.of(Job)` to `postTypes`, or name `Post` or `Page`.",
    ),
    "SavedWrongCallback": (
        9,
        "Tasks.cleanDue",
        "WPHX7036: `Hook.action` callback `negative.content.Tasks.cleanDue` parameter `value` has type `String`, but "
        "`save_post_post` passes `postId:Int` at position 1. Fix: Change the type of `value` to `Int`.",
    ),
    "SavedAsFilter": (
        9,
        "PostTypes.saved(Post)",
        "WPHX7101: `Hook.filter` registers `save_post_post`, which is an action. Fix: Replace `Hook.filter` with `Hook.action`.",
    ),
    # PostTypes.saved also passes save_post_<type>'s update flag, after the WP_Post that no callback takes
    # (wp_insert_post: do_action( "save_post_{$post->post_type}", $post_ID, $post, $update )).
    "SavedUpdateType": (
        10,
        "Tasks.onSaveText",
        "WPHX7036: `Hook.action` callback `negative.content.Tasks.onSaveText` parameter `update` has type `String`, but "
        "`save_post_hook_tracer_task` passes `update:Bool` at position 3. Fix: Change the type of `update` to `Bool`.",
    ),
    "SavedTooMany": (
        10,
        "Tasks.onSaveMore",
        "WPHX7033: `Hook.action` callback `negative.content.Tasks.onSaveMore` takes 3 parameters, but a callback of "
        "`PostTypes.saved(Task)` takes at most 2 parameters: `(postId:Int, update:Bool)`. "
        "Fix: Remove `extra` from `negative.content.Tasks.onSaveMore`.",
    ),
    # PostTypes.restSaved is rest_after_insert_<type> (WP_REST_Posts_Controller: do_action(
    # "rest_after_insert_{$this->post_type}", $post, $request, true )), an action of the plugin's post types, `Post` or `Page`.
    "RestSavedAsFilter": (
        10,
        "PostTypes.restSaved(Task)",
        "WPHX7101: `Hook.filter` registers `rest_after_insert_hook_tracer_task`, which is an action. Fix: Replace `Hook.filter` "
        "with `Hook.action`.",
    ),
    "RestSavedHidden": (
        10,
        "PostTypes.restSaved(Task)",
        "WPHX7933: `PostTypes.restSaved` names the post type `hook_tracer_task`, which is `hiddenFromVisitors` and so not in the "
        "REST API: no REST request saves its posts. Fix: Write `PostTypes.afterSave(Task)`, which runs after every save. "
        "If the callback takes `creating`, rename it to `update` and reverse its test: `update` is false for a new post.",
    ),
    "RestSavedOutsideHook": (
        10,
        "PostTypes.restSaved(Post)",
        "WPHX7025: `PostTypes.restSaved` names a hook only as the hook of a `Hook.action` call. Fix: Move this "
        "`PostTypes.restSaved` call into the `hooks` array of `WordPress.plugin`.",
    ),
    "RestSavedUnknownType": (
        10,
        "Job",
        "WPHX7980: `PostTypes.restSaved` post type `Job` names the class `negative.content.Job`, which `postTypes` of "
        "`WordPress.plugin` does not declare as a post type. Fix: Add `PostTypes.of(Job)` to `postTypes`, or name `Post` or `Page`.",
    ),
    # One adapter serves each callback: save_post_<type> passes the post ID first, rest_after_insert_<type>
    # a WP_Post, whose ID the adapter reads.
    "SavedArgumentsDiffer": (
        12,
        "Tasks.onSave",
        "WPHX7122: `negative.content.Tasks.onSave` is registered on `PostTypes.saved(Task)` and `PostTypes.restSaved(Task)`, "
        "which pass the post in different forms (an ID, a `WP_Post`). Fix: Register a second method on "
        "`PostTypes.restSaved(Task)`, such as `Tasks.onSaveAfterRest(postId:Int)`, that calls `Tasks.onSave(postId)`.",
    ),
    # The second method passes the flag inverted: saved's update is true for an update, restSaved's creating for a create.
    "SavedFlagArgumentsDiffer": (
        12,
        "Tasks.onSaveFlag",
        "WPHX7122: `negative.content.Tasks.onSaveFlag` is registered on `PostTypes.saved(Task)` and `PostTypes.restSaved(Task)`, "
        "which pass the post in different forms (an ID, a `WP_Post`). Fix: Register a second method on "
        "`PostTypes.restSaved(Task)`, such as `Tasks.onSaveFlagAfterRest(postId:Int, creating:Bool)`, that calls "
        "`Tasks.onSaveFlag(postId, !creating)`.",
    ),
    # The flags mean the opposite of each other, so the other action's flag name is refused.
    "SavedCreatingName": (
        10,
        "Tasks.onSaveCreating",
        "WPHX7123: `Hook.action` callback `negative.content.Tasks.onSaveCreating` parameter `creating` has the name of the flag of "
        "`PostTypes.restSaved`, but `PostTypes.saved(Task)` passes `update`, true for an update. Fix: Rename `creating` to `update`: "
        "`PostTypes.saved` passes true for an update.",
    ),
    "RestSavedUpdateName": (
        10,
        "Tasks.onRestSaveUpdate",
        "WPHX7123: `Hook.action` callback `negative.content.Tasks.onRestSaveUpdate` parameter `update` has the name of the flag of "
        "`PostTypes.saved` and `PostTypes.afterSave`, but `PostTypes.restSaved(Task)` passes `creating`, true for a create. Fix: "
        "Rename `update` to `creating`: `PostTypes.restSaved` passes true for a create.",
    ),
    # PostTypes.afterSave is wp_after_insert_post (wp_after_insert_post(): do_action( 'wp_after_insert_post', $post_id,
    # $post, $update, $post_before )), which WordPress fires for every post type: an action of the plugin's post
    # types, `Post` or `Page`, whose callback takes the post ID and the update flag, the WP_Post between them
    # going to the adapter alone.
    "AfterSaveUnknownType": (
        10,
        "Job",
        "WPHX7980: `PostTypes.afterSave` post type `Job` names the class `negative.content.Job`, which `postTypes` of "
        "`WordPress.plugin` does not declare as a post type. Fix: Add `PostTypes.of(Job)` to `postTypes`, or name `Post` or `Page`.",
    ),
    "AfterSaveCreatingName": (
        10,
        "Tasks.onSaveCreating",
        "WPHX7123: `Hook.action` callback `negative.content.Tasks.onSaveCreating` parameter `creating` has the name of the flag of "
        "`PostTypes.restSaved`, but `PostTypes.afterSave(Task)` passes `update`, true for an update. Fix: Rename `creating` to "
        "`update`: `PostTypes.afterSave` passes true for an update.",
    ),
    "AfterSaveUpdateType": (
        10,
        "Tasks.onSaveText",
        "WPHX7036: `Hook.action` callback `negative.content.Tasks.onSaveText` parameter `update` has type `String`, but "
        "`wp_after_insert_post` passes `update:Bool` at position 3. Fix: Change the type of `update` to `Bool`.",
    ),
    "AfterSaveTooMany": (
        10,
        "Tasks.onSaveMore",
        "WPHX7033: `Hook.action` callback `negative.content.Tasks.onSaveMore` takes 3 parameters, but a callback of "
        "`PostTypes.afterSave(Task)` takes at most 2 parameters: `(postId:Int, update:Bool)`. "
        "Fix: Remove `extra` from `negative.content.Tasks.onSaveMore`.",
    ),
    "AfterSaveAsFilter": (
        10,
        "PostTypes.afterSave(Task)",
        "WPHX7101: `Hook.filter` registers `wp_after_insert_post`, which is an action. Fix: Replace `Hook.filter` with `Hook.action`.",
    ),
    "AfterSaveOutsideHook": (
        10,
        "PostTypes.afterSave(Post)",
        "WPHX7025: `PostTypes.afterSave` names a hook only as the hook of a `Hook.action` call. Fix: Move this "
        "`PostTypes.afterSave` call into the `hooks` array of `WordPress.plugin`.",
    ),
    # One adapter serves each callback, and the one of PostTypes.afterSave checks the post's type: a method on
    # PostTypes.saved, on PostTypes.restSaved or on a second post type's afterSave needs a second method.
    # The flags of saved and afterSave mean the same; the fix inverts only restSaved's.
    "AfterSaveArgumentsDiffer": (
        12,
        "Tasks.onSaveFlag",
        "WPHX7122: `negative.content.Tasks.onSaveFlag` is registered on `PostTypes.saved(Task)` and `PostTypes.afterSave(Task)`; "
        "the generated plugin calls each method in one way, and on `PostTypes.afterSave` it runs the method only for "
        "posts of one type. Fix: Register a second method on `PostTypes.afterSave(Task)`, such as "
        "`Tasks.onSaveFlagAfterSave(postId:Int, update:Bool)`, that calls `Tasks.onSaveFlag(postId, update)`.",
    ),
    "AfterSaveRestArgumentsDiffer": (
        12,
        "Tasks.onSaveFlag",
        "WPHX7122: `negative.content.Tasks.onSaveFlag` is registered on `PostTypes.restSaved(Task)` and "
        "`PostTypes.afterSave(Task)`, which pass the post in different forms (a `WP_Post`, an ID). Fix: Register a second "
        "method on `PostTypes.afterSave(Task)`, such as `Tasks.onSaveFlagAfterSave(postId:Int, update:Bool)`, that calls "
        "`Tasks.onSaveFlag(postId, !update)`.",
    ),
    # Both registrations name wp_after_insert_post at one priority, where WordPress keeps one entry per callback; the
    # report is the one for two post types, with a second method named after the second type.
    "AfterSaveTwoTypes": (
        12,
        "Tasks.onAfterSave",
        "WPHX7122: `negative.content.Tasks.onAfterSave` is registered on `PostTypes.afterSave(Task)` and "
        "`PostTypes.afterSave(Post)`; the generated plugin calls each method in one way, and on `PostTypes.afterSave` it "
        "runs the method only for posts of one type. Fix: Register a second method on `PostTypes.afterSave(Post)`, such "
        "as `Tasks.onAfterSaveForPost(postId:Int, update:Bool)`, that calls `Tasks.onAfterSave(postId, update)`.",
    ),
    # The same post type twice at one priority is the one entry WordPress keeps.
    "AfterSaveTwice": (
        12,
        "Hook.action(PostTypes.afterSave(Task), Tasks.onAfterSave)",
        "WPHX7102: `negative.content.Tasks.onAfterSave` is already registered on `wp_after_insert_post` at priority `10`; WordPress "
        "keeps one entry per callback and priority. Fix: Remove this registration of `negative.content.Tasks.onAfterSave`.",
    ),
    # wp_after_insert_post for every post type (CoreHooks) and for one: the second needs its own method.
    "AfterSaveCoreHooks": (
        13,
        "Tasks.onSave",
        "WPHX7122: `negative.content.Tasks.onSave` is registered on `CoreHooks.wpAfterInsertPost` and `PostTypes.afterSave(Task)`; "
        "the generated plugin calls each method in one way, and on `PostTypes.afterSave` it runs the method only for "
        "posts of one type. Fix: Register a second method on `PostTypes.afterSave(Task)`, such as "
        "`Tasks.onSaveAfterSave(postId:Int)`, that calls `Tasks.onSave(postId)`.",
    ),
    # Activation passes only the network-wide flag, and uninstall.php nothing: the adapter that waits for the post
    # would never run the method.
    "AfterSaveLifecycle": (
        11,
        "Tasks.rebuild",
        "WPHX7122: `negative.content.Tasks.rebuild` is the `onActivate` callback and registered on `PostTypes.afterSave(Task)`; the "
        "generated plugin calls each method in one way, and on `PostTypes.afterSave` it runs the method only with the "
        "post that `wp_after_insert_post` passes. Fix: Register a second method on `PostTypes.afterSave(Task)`, such as "
        "`Tasks.rebuildAfterSave()`, that calls `Tasks.rebuild()`.",
    ),
    # A method on the saved action after the REST saved action gets a second method named after `saved`.
    "RestSavedThenSaved": (
        12,
        "Tasks.onSave",
        "WPHX7122: `negative.content.Tasks.onSave` is registered on `PostTypes.restSaved(Task)` and `PostTypes.saved(Task)`, which "
        "pass the post in different forms (a `WP_Post`, an ID). Fix: Register a second method on `PostTypes.saved(Task)`, such as "
        "`Tasks.onSaveSaved(postId:Int)`, that calls `Tasks.onSave(postId)`.",
    ),
    # Posts.find, Posts.list and Terms.forPost (TypedReadMacros) name a post type and a taxonomy by class.
    # A read typed before WordPress.plugin is checked after typing, one typed after it at once; both
    # give the same report at the reference.
    "ReadUnknownType": (
        10,
        "Job",
        "WPHX7980: `Posts.find` post type `Job` names the class `negative.content.Job`, which `postTypes` of `WordPress.plugin` does "
        "not declare as a post type. Fix: Add `PostTypes.of(Job)` to `postTypes`, or name `Post` or `Page`.",
    ),
    # Typed before the declaration, a class that no post type class could be is refused as undeclared, not
    # for its field.
    "ReadUnknownFloatClass": (
        10,
        "RatioTask",
        "WPHX7980: `Posts.find` post type `RatioTask` names the class `negative.content.RatioTask`, which `postTypes` of "
        "`WordPress.plugin` does not declare as a post type. Fix: Add `PostTypes.of(RatioTask)` to `postTypes`, or name `Post` or `Page`.",
    ),
    # A declared class with a field post meta cannot hold, read before the declaration: the declaration's
    # own error, at the field.
    "ReadDeclaredFloatClass": (
        5,
        "public final ratio = 0.5;",
        "WPHX7056: Post meta field `RatioTask.ratio` has type `Float`, which post meta cannot hold here. Fix: Give `ratio` the "
        "type `String`, `Int`, `Bool` or an enum abstract over `String`.",
    ),
    "ReadUnknownTypeAfter": (
        12,
        "Job",
        "WPHX7980: `Posts.find` post type `Job` names the class `negative.content.Job`, which `postTypes` of `WordPress.plugin` does "
        "not declare as a post type. Fix: Add `PostTypes.of(Job)` to `postTypes`, or name `Post` or `Page`.",
    ),
    "ReadStringType": (
        12,
        '"task"',
        'WPHX7981: `Posts.list` post type `"task"` names a post type by string. Fix: Replace it with a post type class of the plugin, '
        "`Post` or `Page`.",
    ),
    "ReadCoreString": (
        12,
        '"page"',
        'WPHX7981: `Posts.find` post type `"page"` names core\'s post type by string. Fix: Replace it with `Page`.',
    ),
    # A meta filter takes one field of the post type class, with a value of the field's type.
    "ReadMetaUnknown": (
        12,
        '""',
        "WPHX7984: `Posts.list` `meta` names `dew`, which the post type class `negative.content.Task` does not have. Fix: Rename `dew` "
        "to `due` or `estimate`, or remove it.",
    ),
    "ReadMetaTwo": (
        12,
        "2",
        "WPHX7985: `Posts.list` `meta` names 2 fields, `due` and `estimate`, and a query filters by one. Fix: Keep one field in `meta`, "
        'such as `meta: {due: ""}`.',
    ),
    "ReadMetaType": (12, '"2"', "String should be Null<Int>"),
    "ReadMetaOnPost": (
        12,
        '{due: ""}',
        "WPHX7986: `Posts.list` of `Post` sets `meta`, but `Post` has no post meta. Fix: Remove `meta`.",
    ),
    "ReadMetaNotObject": (
        13,
        "filter",
        "WPHX7987: `Posts.list` `meta` is `filter`, not an object literal. Fix: Write `meta` as an object literal, such as "
        '`meta: {due: ""}`.',
    ),
    # A term filter names a taxonomy class that is declared and attached to the post type that is read.
    "ReadTermForm": (
        15,
        '"topic"',
        'WPHX7990: `Posts.list` `term` taxonomy `"topic"` names a taxonomy by string. Fix: Replace it with a taxonomy class of the '
        "plugin.",
    ),
    "ReadTermFields": (
        15,
        "{taxonomy: Topic}",
        'WPHX7992: `Posts.list` `term` has no `slug`. Fix: Add `slug` to `term`, such as `term: {taxonomy: Topic, slug: "news"}`.',
    ),
    "ReadTermExtraField": (
        15,
        '{taxonomy: Topic, slug: "x", parent: 1}',
        "WPHX7987: `Posts.list` `term` has `taxonomy`, `slug`, `parent`, not `taxonomy` and `slug`. Fix: Write `term` as an object "
        'literal, such as `term: {taxonomy: Topic, slug: "news"}`.',
    ),
    "ReadTermUnknown": (
        15,
        "Label",
        "WPHX7988: `Posts.list` `term` taxonomy `Label` names the class `negative.content.Label`, which `taxonomies` of "
        "`WordPress.plugin` does not declare as a taxonomy. Fix: Add `Taxonomies.of(Label, {postTypes: [Task]})` to `taxonomies`.",
    ),
    "ReadTermUnattached": (
        15,
        "Topic",
        "WPHX7989: `Posts.list` `term` taxonomy `Topic` is attached to `Post`, not to `Task`, which `Posts.list` reads. "
        "Fix: Add `Task` to the `postTypes` of `Taxonomies.of(Topic)`.",
    ),
    "ReadTermUnattachedBefore": (
        10,
        "Topic",
        "WPHX7989: `Posts.list` `term` taxonomy `Topic` is attached to `Post`, not to `Task`, which `Posts.list` reads. "
        "Fix: Add `Task` to the `postTypes` of `Taxonomies.of(Topic)`.",
    ),
    # A `Post` record is a post or a page.
    "TermsUnattachedRecord": (
        16,
        "Topic",
        "WPHX7989: `Terms.forPost` taxonomy `Topic` is attached to `Task`, not to `Post` or `Page`, which `Terms.forPost` reads. "
        "Fix: Add `Post` to the `postTypes` of `Taxonomies.of(Topic)`.",
    ),
    # The record as Haxe prints an expression and a type.
    "TermsNotPost": (
        15,
        "{id: 3}",
        "WPHX7991: `Terms.forPost` post `{ id : 3 }` has the type `{id:Int}`, not `PostOf<T>` or `Post`. Fix: Pass a post that "
        "`Posts.find` or `Posts.list` returned, a `PostOf<T>` or a `Post`.",
    ),
    "ReadUnknownOption": (
        12,
        "5",
        "WPHX7007: `Posts.list` has no option `perpage`. Fix: Rename `perpage` to `perPage`, or remove it.",
    ),
    "ReadOptionsNotObject": (
        13,
        "options",
        "WPHX7012: `Posts.list` options are `options`, not an object literal. Fix: Write the options as an object literal in the call, "
        "such as `Posts.list(Task, {perPage: 20})`.",
    ),
    "ReadStatusType": (12, '"draft"', "String should be Null<wordpresshx.api.PostStatus>"),
    "FindWithoutId": (
        12,
        "Posts.find(Task)",
        "WPHX7062: `Posts.find` is called without an id. Fix: Complete the call, such as `Posts.find(Task, id)`.",
    ),
    "SavedOutsideHook": (
        10,
        "PostTypes.saved(Post)",
        "WPHX7025: `PostTypes.saved` names a hook only as the hook of a `Hook.action` call. Fix: Move this `PostTypes.saved` call "
        "into the `hooks` array of `WordPress.plugin`.",
    ),
    # Two spellings of one post type are one saved action, so the second callback is accepted; the
    # third does not take the post ID.
    "SavedTwoSpellings": (
        13,
        "Tasks.cleanDue",
        "WPHX7036: `Hook.action` callback `negative.content.Tasks.cleanDue` parameter `value` has type `String`, but "
        "`save_post_hook_tracer_task` passes `postId:Int` at position 1. Fix: Change the type of `value` to `Int`.",
    ),
    # A sidebar's postTypes take a name in quotes, as before, or a post type reference.
    # Editor.metaPanel: a post type class of `postTypes`, with fields and the block editor, once, with an optional literal title.
    "MetaPanelWithoutArguments": (
        9,
        "Editor.metaPanel()",
        "WPHX7062: `Editor.metaPanel` is called without arguments. Fix: Complete the call, such as "
        '`Editor.metaPanel(Task)`.',
    ),
    "MetaPanelNullOptions": (
        9,
        "null",
        "WPHX7012: `Editor.metaPanel` options are `null`, not an object literal. Fix: Write the options as an object "
        'literal in the call, such as `{title: "Task details"}`.',
    ),
    "MetaPanelWithoutMeta": (
        10,
        "Job",
        "WPHX7612: `Editor.metaPanel` names the post type `hook_tracer_job`, whose class `Job` has no fields, so it has no "
        "meta to edit. Fix: Add a field to `Job`, or remove this `Editor.metaPanel` entry.",
    ),
    "MetaPanelHidden": (
        10,
        "Task",
        "WPHX7623: `Editor.metaPanel` names the post type `hook_tracer_task`, which is `hiddenFromVisitors`, so WordPress opens its "
        "posts in the classic editor, which shows no panels. Fix: Remove this `Editor.metaPanel` entry. Only if every visitor may read these posts, remove "
        "`hiddenFromVisitors` instead.",
    ),
    "EditorSidebarHidden": (
        11,
        "Task",
        "WPHX7623: `Editor.sidebar` names the post type `hook_tracer_task`, which is `hiddenFromVisitors`, so WordPress opens its "
        "posts in the classic editor, which shows no sidebars. Fix: Remove `Task` from the `postTypes` of this "
        "`Editor.sidebar`. Only if every visitor may read these posts, remove "
        "`hiddenFromVisitors` instead.",
    ),
    "MetaPanelWithoutEditor": (
        10,
        "Task",
        "WPHX7613: `Editor.metaPanel` names the post type `hook_tracer_task`, whose `supports` leaves out `Editor`, so "
        "WordPress opens its posts in the classic editor, which shows no panels. Fix: Add `Editor` to the `supports` of "
        "`PostTypes.of(Task)`.",
    ),
    "MetaPanelCorePostType": (
        10,
        "Post",
        "WPHX7614: `Editor.metaPanel` names core's post type `post`, whose meta the plugin does not declare. Fix: Name a "
        "post type class of the plugin, such as `Task`.",
    ),
    "MetaPanelUnknownPostType": (
        10,
        "Job",
        "WPHX7980: `Editor.metaPanel` post type `Job` names the class `negative.content.Job`, which `postTypes` of "
        "`WordPress.plugin` does not declare as a post type. Fix: Add `PostTypes.of(Job)` to `postTypes`, or name a post "
        "type class of `postTypes`, such as `Task`.",
    ),
    "MetaPanelTwice": (
        12,
        "Task",
        "WPHX7615: `Editor.metaPanel` names the post type `hook_tracer_task` twice, and its editor shows one panel for "
        "it. Fix: Remove this `Editor.metaPanel(Task)` entry.",
    ),
    "MetaPanelTitleNotLiteral": (
        11,
        "title",
        "WPHX7008: `Editor.metaPanel` `title` is `title`, not a string literal, so the editor script cannot translate "
        'it. Fix: Write it as a string literal in quotes, such as `title: "Task details"`.',
    ),
    # A sidebar's option, which a panel does not take; renaming it to `title` would not fix it.
    "MetaPanelPostTypesOption": (
        10,
        "[Task]",
        "WPHX7617: `Editor.metaPanel` sets `postTypes`, which only a sidebar takes. Fix: Remove `postTypes`: a meta panel "
        "shows only in its own post type's editor.",
    ),
    # A misspelt title still gets a suggestion when the title is optional.
    "MetaPanelUnknownOption": (
        10,
        '"Task details"',
        "WPHX7007: `Editor.metaPanel` has no option `titel`. Fix: Rename `titel` to `title`, or remove it.",
    ),
    "MetaPanelOtherOption": (
        10,
        '"Task"',
        "WPHX7617: `Editor.metaPanel` has no option `label`. Fix: Remove `label`: a meta panel's options are `title` and "
        "`controls`.",
    ),
    "MetaPanelEmptyTitle": (
        9,
        '""',
        'WPHX7606: `Editor.metaPanel` title `` is empty. Fix: Write it as `"Task details"`.',
    ),
    # The sidebar listed first: the panel finds its name taken, and the error points at the sidebar's name.
    "MetaPanelSidebarNameFirst": (
        12,
        '"hook-tracer-task-meta"',
        "WPHX7616: The sidebar `hook-tracer-task-meta` has the editor plugin name of the meta panel of "
        '`negative.content.Task`. Fix: Give the sidebar another name, such as `name: "hook-tracer-task-meta-sidebar"`.',
    ),
    "MetaPanelPostTypeString": (
        10,
        '"hook_tracer_task"',
        'WPHX7981: `Editor.metaPanel` post type `"hook_tracer_task"` names a post type by string; a meta panel takes a '
        "post type class of the plugin. Fix: Replace it with `Task`.",
    ),
    "MetaPanelSidebarName": (
        13,
        '"hook-tracer-task-meta"',
        "WPHX7616: The sidebar `hook-tracer-task-meta` has the editor plugin name of the meta panel of "
        "`negative.content.Task`. Fix: "
        'Give the sidebar another name, such as `name: "hook-tracer-task-meta-sidebar"`.',
    ),
    # Editor.metaPanel controls: each key a field of the class, once, each value `Hidden` or a member of the editor
    # package, and at least one field shown. The server compile sees fixture.editor as stubs, so the type of a control
    # is the editor compile's check (test-editor-entry.py).
    "MetaPanelControlsUnknownField": (
        12,
        "TaskControls.due",
        "WPHX7967: `Editor.metaPanel` `controls` names `dew`, which is not a field of `Task`. Fix: Rename `dew` to "
        "`due` or `estimate`, or remove it.",
    ),
    "MetaPanelControlsTwice": (
        12,
        "TaskControls.due",
        "WPHX7006: `Editor.metaPanel` `controls` sets `due` twice. Fix: Remove one of the two `due` fields.",
    ),
    "MetaPanelControlsAllHidden": (
        11,
        "{due: Hidden, estimate: Hidden}",
        "WPHX7619: `Editor.metaPanel` `controls` hides every field of `Task`, so the panel would show nothing. Fix: "
        "Remove this `Editor.metaPanel(Task)` entry.",
    ),
    "MetaPanelControlsNotObject": (
        10,
        "[Hidden]",
        "WPHX7620: `Editor.metaPanel` `controls` is `[Hidden]`, not an object literal. Fix: Write `controls` as an "
        "object literal, such as `controls: {due: Hidden}`.",
    ),
    # The example of a class with one field is a control: hiding the field would be WPHX7619.
    "MetaPanelControlsNotObjectOneField": (
        10,
        "Hidden",
        "WPHX7620: `Editor.metaPanel` `controls` is `Hidden`, not an object literal. Fix: Write `controls` as an "
        "object literal, such as `controls: {text: MemoControls.text}`.",
    ),
    # A misspelt `controls`: renamed, although `title` is set.
    "MetaPanelControlsOption": (
        10,
        "{due: Hidden}",
        "WPHX7007: `Editor.metaPanel` has no option `control`. Fix: Rename `control` to `controls`, or remove it.",
    ),
    "MetaPanelControlOutside": (
        11,
        "NegativeTitles.decorate",
        "WPHX7602: `Editor.metaPanel` control `negative.NegativeTitles.decorate` is outside the editor package "
        "`fixture.editor`, which holds the plugin's browser code. Fix: Move `negative.NegativeTitles.decorate` into "
        "`fixture.editor`.",
    ),
    "EditorSidebarUnknownPostType": (
        10,
        "Job",
        "WPHX7980: `Editor.sidebar` `postTypes` entry `Job` names the class `negative.content.Job`, which `postTypes` of "
        "`WordPress.plugin` does not declare as a post type. Fix: Add `PostTypes.of(Job)` to `postTypes`, or name `Post` or `Page`.",
    ),
    # The editor compile reads a sidebar's post types as written, without typing (an alias of the
    # class would give it another name), so the server compile refuses what it would read otherwise.
    "EditorSidebarPostTypeAlias": (
        11,
        "Chore",
        "WPHX7983: `Editor.sidebar` `postTypes` entry `Chore` is another name for the class `Task`. The editor script is compiled "
        "separately and matches class names as you write them, so it does not find `Chore`. Fix: Replace `Chore` with `Task`.",
    ),
    "EditorSidebarPostTypeAliasBoth": (
        11,
        "Chore",
        "WPHX7983: `Editor.sidebar` `postTypes` entry `Chore` is another name for the class `Task`. The editor script is compiled "
        "separately and matches class names as you write them, so it reads `Chore` as the post type `hook_tracer_chore`. Fix: "
        "Replace `Chore` here and in `PostTypes.of` with `Task`.",
    ),
    "EditorSidebarPostTypeAliasInDeclaration": (
        12,
        "Task",
        "WPHX7983: `Editor.sidebar` `postTypes` entry `Task` names the class `Task`, which `PostTypes.of` writes by another name. The "
        "editor script is compiled separately and matches class names as you write them, so it does not find `Task`. Fix: Replace "
        "the other name in `PostTypes.of` with `Task`.",
    ),
    # Parentheses around `PostTypes.of` and a reference do not change how either compile reads them:
    # `(Task)` is accepted, and the error is at the undeclared `Job`.
    "EditorSidebarPostTypeParenthesized": (
        11,
        "Job",
        "WPHX7980: `Editor.sidebar` `postTypes` entry `Job` names the class `negative.content.Job`, which `postTypes` of "
        "`WordPress.plugin` does not declare as a post type. Fix: Add `PostTypes.of(Job)` to `postTypes`, or name `Post` or `Page`.",
    ),
    # Core's post type through an inline constant: the server compile types it, the editor script cannot.
    "EditorSidebarCoreConstant": (
        12,
        "PAGES",
        "WPHX7981: `Editor.sidebar` `postTypes` entry `PAGES` names core's post type `page` by an expression that the editor script "
        "cannot read. Fix: Replace it with `Page`.",
    ),
    "EditorSidebarPostTypeForm": (
        10,
        "42",
        "WPHX7981: `Editor.sidebar` `postTypes` entry `42` is not a post type class of the plugin, `Post` or `Page`. Fix: Replace "
        "it with `Post` or `Page`.",
    ),
    # PHP method names ignore case, and the generated methods are named after the fields.
    "ContentFieldCase": (
        6,
        'public final duedate = "";',
        "WPHX7971: Post meta fields `CaseTask.dueDate` and `CaseTask.duedate` differ only in letter case, and the generated PHP "
        "names a method after each, which PHP does not tell apart. Fix: Rename `duedate` or `dueDate` so that the names differ "
        "by more than letter case.",
    ),
    # A post type without a REST base of its own is served at /wp/v2/<name>, where core serves media.
    "ContentRestName": (
        8,
        '"media"',
        "WPHX7954: `PostTypes.of` `name` is `media`, the start of the REST route `/wp/v2/media` of WordPress itself, where the "
        'post type\'s REST route would be. Fix: Set `name` to `"ht_task"`.',
    ),
    "ContentNullableField": (
        5,
        "public final count:Null<Int> = 0;",
        "WPHX7056: Post meta field `NullTask.count` has type `Null<Int>`, which may be null. Fix: Give `count` the type `Int`.",
    ),
    "ContentAuthEveryone": (
        8,
        'Capability.custom("exist")',
        "WPHX7969: The `auth` capability of `Task.estimate` is `exist`, which every user has, so it adds nothing to being allowed "
        "to edit the post. Fix: Give `estimate` a capability that some users have and that WordPress checks without naming an "
        "item, such as `ManageOptions`, or remove it from `auth`.",
    ),
    # WP_Rewrite's root feed rules match (feed|rdf|rss|rss2|atom)/?$; an archive at /rss/ would take the site's feed.
    "ContentSlugFeed": (
        8,
        "Rss",
        "WPHX7957: Post type class `negative.content.Rss` gives the URL slug `rss`, the start of URLs that WordPress itself "
        'serves. Fix: Give `negative.content.Rss` another URL slug, such as `urlSlug: "hook-tracer-rss"`.',
    ),
    # Admin notices (AdminNotice.of): a message function that returns text outside the markup package
    # and ServerMarkup in it, written as a function; the options type, dismissible, capability and screens.
    "NoticeWithoutArguments": (
        8,
        "AdminNotice.of()",
        "WPHX7062: `AdminNotice.of` is called without arguments. Fix: Complete the call, such as "
        "`AdminNotice.of(Sync.missingKey, {type: Warning})`.",
    ),
    # A string, which could hold raw HTML, is never a message.
    "NoticeMessageString": (
        8,
        '"<strong>Saved</strong>"',
        'WPHX7026: `AdminNotice.of` message function `"<strong>Saved</strong>"` is not the name of a static method. Fix: '
        "Declare the callback as a named `public static function` and pass its name.",
    ),
    # Nor is a String from the markup package, which would print as HTML.
    "NoticeMarkupString": (
        10,
        "fixture.markup.SyncNotice.plain",
        "WPHX7059: `AdminNotice.of` message function `fixture.markup.SyncNotice.plain` is in the markup package "
        "`fixture.markup` but returns `String`, and the notice prints its message as HTML as it is. Fix: Change the return "
        "type of `fixture.markup.SyncNotice.plain` to `ServerMarkup`.",
    ),
    "NoticeTextInt": (
        8,
        "pending",
        "WPHX7352: `AdminNotice.of` message function `negative.NoticeTextInt.pending` returns `Int`, but a message function "
        "outside the markup package returns text. Fix: Change the return type of `negative.NoticeTextInt.pending` to "
        "`String`, or move it into `fixture.markup` and return `ServerMarkup`.",
    ),
    "NoticeNullableText": (
        8,
        "pending",
        "WPHX7352: `AdminNotice.of` message function `negative.NoticeNullableText.pending` returns `Null<String>`, but a "
        "message function outside the markup package returns text. Fix: Change the return type of "
        "`negative.NoticeNullableText.pending` to `String`, or move it into `fixture.markup` and return `ServerMarkup`.",
    ),
    "NoticeParameterValue": (
        8,
        "forPost",
        "WPHX7033: `AdminNotice.of` message function `negative.NoticeParameterValue.forPost` takes `postId:Int`, but the "
        "notice passes its message function only settings objects. Fix: Remove `postId` from "
        "`negative.NoticeParameterValue.forPost`.",
    ),
    "NoticeSettingsNotListed": (
        9,
        "fixture.notices.Sync.missingKey",
        "WPHX7325: `AdminNotice.of` message function `fixture.notices.Sync.missingKey` parameter `settings` has type "
        "`fixture.notices.SyncSettings`, which is not a settings class that `WordPress.plugin` lists. Fix: Change the type "
        "of `settings` to a settings class that `WordPress.plugin` lists in `settings`.",
    ),
    "NoticeUnknownType": (
        9,
        "Critical",
        "WPHX7353: `AdminNotice.of` `type` names `Critical`, which is not a `NoticeType` constant. Fix: Rename `Critical` "
        "to `Success`, `Info`, `Warning` or `Error`.",
    ),
    "NoticeTypeString": (
        9,
        '"error"',
        'WPHX7354: `AdminNotice.of` `type` `"error"` is not a `NoticeType` constant written in the call. Fix: Write the '
        "type as a constant in the call, such as `type: Error`.",
    ),
    "NoticeDismissibleNotLiteral": (
        11,
        "DISMISSIBLE",
        "WPHX7355: `AdminNotice.of` `dismissible` is `DISMISSIBLE`, not the literal `true` or `false`. Fix: Write "
        "`dismissible: true` or `dismissible: false`.",
    ),
    "NoticeCapabilityRefused": (
        9,
        'Capability.custom("exist")',
        "WPHX7357: `AdminNotice.of` `capability` is `exist`, which every user has. Fix: Give the notice a capability that "
        "some users have and that is not about one post or user, such as `capability: ManageOptions`, or remove "
        "`capability` to show it to every user.",
    ),
    "NoticeCapabilityObject": (
        9,
        'Capability.custom("edit_post")',
        "WPHX7357: `AdminNotice.of` `capability` is `edit_post`, which is about one post, and a notice names no post. Fix: "
        "Give the notice a capability that some users have and that is not about one post or user, such as "
        "`capability: ManageOptions`, or remove `capability` to show it to every user.",
    ),
    "NoticeScreensNotList": (
        9,
        "Dashboard",
        "WPHX7358: `AdminNotice.of` `screens` is `Dashboard`, not an array literal. Fix: Write `screens` as an array "
        "literal, such as `screens: [Dashboard]`.",
    ),
    "NoticeScreensEmpty": (
        9,
        "[]",
        "WPHX7361: `AdminNotice.of` `screens` is empty, so the notice would show on no screen. Fix: Name a screen, such as "
        "`screens: [Dashboard]`, or remove `screens` to show the notice on every admin screen.",
    ),
    "NoticeScreenString": (
        9,
        '"dashboard"',
        'WPHX7359: `AdminNotice.of` screen `"dashboard"` names a screen by string. Fix: Replace `"dashboard"` with '
        "`Dashboard`.",
    ),
    "NoticeScreenNotSettings": (
        9,
        "Sync",
        "WPHX7364: `AdminNotice.of` screen `Sync` names the class `fixture.notices.Sync`, which `settings` of "
        "`WordPress.plugin` does not list as a settings class. Fix: Add `SettingsPage.of(Sync)` to `settings`.",
    ),
    "NoticeScreenTwice": (
        11,
        "SyncSettings",
        "WPHX7360: `AdminNotice.of` `screens` names `SyncSettings` twice. Fix: Remove the second `SyncSettings`.",
    ),
    "NoticeListedTwice": (
        11,
        "Sync.welcome",
        "WPHX7351: The message function `fixture.notices.Sync.welcome` is listed twice in `notices`, and each message "
        "function is one notice. Fix: Remove the second `AdminNotice.of(Sync.welcome)`, and add its screens to the first "
        "one's `screens`.",
    ),
    "NoticeNameTwice": (
        10,
        "quotaExceeded",
        "WPHX7363: The message functions `fixture.notices.Sync.quota_exceeded` and `negative.NoticeNameTwice.quotaExceeded` "
        "both give their admin notices the HTML id `hook-tracer-quota-exceeded`. Fix: Rename "
        "`negative.NoticeNameTwice.quotaExceeded`, such as to `noticeNameTwiceQuotaExceeded`.",
    ),
    # A settings class named like a screen of WordPress, written by its name alone.
    "NoticeScreenAmbiguous": (
        11,
        "Dashboard",
        "WPHX7365: `AdminNotice.of` screen `Dashboard` names both WordPress's screen and the settings class "
        "`negative.notices.Dashboard`. Fix: Replace `Dashboard` with `wordpresshx.AdminScreen.Dashboard` or "
        "`negative.notices.Dashboard`.",
    ),
    "NoticeCapabilityVariable": (
        11,
        "CAPABILITY",
        "WPHX7356: `AdminNotice.of` `capability` is `CAPABILITY`, not a `Capability` constant or a `Capability.custom` "
        "call written in the call. Fix: Write the capability in the call, such as `capability: ManageOptions`.",
    ),
    "NoticeNameless": (
        8,
        "_",
        "WPHX7362: The message function `negative.NoticeNameless._` has no letter or digit in its name, which gives the admin "
        "notice its HTML id. Fix: Rename `negative.NoticeNameless._`, such as to `noticeNamelessNotice`.",
    ),
    "NoticeOutsideList": (
        8,
        "AdminNotice.of(Sync.welcome)",
        "WPHX7025: `AdminNotice.of` is called outside the `notices` of `WordPress.plugin`, so it adds no notice. Fix: Move "
        "this `AdminNotice.of` call into the `notices` array of `WordPress.plugin`.",
    ),
    "NoticeUnknownOption": (
        9,
        "Warning",
        "WPHX7007: `AdminNotice.of` has no option `tpye`. Fix: Rename `tpye` to `type`, or remove it.",
    ),
    "NoticeMethodNameTaken": (
        9,
        "notice_welcome",
        "WPHX7031: `negative.NoticeMethodNameTaken.notice_welcome` has the name of `notice_welcome`, the method that the "
        "generated PHP declares to show the admin notice of `fixture.notices.Sync.welcome`. Fix: Rename "
        "`negative.NoticeMethodNameTaken.notice_welcome`, such as to `noticeWelcome`.",
    ),
    # A rewritten plan that names a markup function returning String as a notice's message: the
    # reflaxe.php compile of the markup package checks it (here the stock compile, which sees the same signature).
    "MarkupNoticePlanned": (
        17,
        "lines 17-19",
        "WPHX7005: The plugin plan shows the admin notice whose message is "
        "`fixture.markup.SyncNotice.plain(settings:fixture.notices.SyncSettings):ServerMarkup`, but the markup package "
        "declares `fixture.markup.SyncNotice.plain` as `(settings:fixture.notices.SyncSettings) -> String`" + PLANNED,
    ),
    # A typed admin link outside the markup package, which the stock compile types in full. (The compile of the
    # markup package checks its own calls: check_admin_urls.)
    "AdminUrlOutsideMarkup": (
        10,
        "SettingsPage.url(SyncSettings)",
        "WPHX7703: `SettingsPage.url` is called in `negative.AdminUrlOutsideMarkup`, outside the markup package "
        "`fixture.markup`, and only markup in that package writes the link it gives into HTML. Fix: Move this "
        "`SettingsPage.url` call into a function of `fixture.markup`.",
    ),
}

NEGATIVE_HELPERS = {"NegativeTitles", "NegativeTodo", "NegativeTodos", "NegativeSettings", "NegativeNote"}

# Negative fixtures compiled under another project identity (the default is hook-tracer).
PROJECT_IDS = {
    "ContentPasswordHook": "application",
    "FireCoreHookOwnPrefix": "save",
    "FireDynamicCoreHook": "save-post",
    "FireDynamicCoreFilter": "widget-text",
    "SettingsCoreGroup": "media",
    "RouteDefaultNamespaceWp": "wp",
    "RouteDefaultNamespaceOembed": "oembed",
    "SettingsCoreOption": "page",
    "SettingsCoreOptionNamed": "wp",
    "SettingsCoreOptionChildren": "category",
    "SettingsCoreOptionWidget": "widget",
    "SettingsCoreOptionFtp": "ftp",
    "BlocksDerivedNameInvalid": "2fa-tools",
    "EditorSidebarDerivedNameInvalid": "2fa-tools",
    "BlocksDerivedNameCore": "core",
}

# Negative fixtures whose error is in another file: the settings class they list.
NEGATIVE_PATHS = {
    "FireInEditor": "src/negative/editor/FiringPanel.hx",
    "ThemeRendersNarrowed": "src/fixture/markup/ThemeSingle.hx",
    "ThemeRendersKind": "src/fixture/markup/ThemeIndex.hx",
    "ThemeRendersRequest": "src/fixture/markup/ThemeArchive.hx",
    "TemplateRequestElsewhere": "src/fixture/theme/SearchPage.hx",
    "TemplateListPageLinks": "src/fixture/theme/PageEntry.hx",
    "TemplateListPagination": "src/fixture/theme/Paginated.hx",
    "ThemeLogoWithoutSupport": "src/fixture/theme/Masthead.hx",
    "ThemeThumbnailWithoutSupport": "src/fixture/theme/Featured.hx",
    "ThemeMenuFieldType": "src/fixture/markup/ThemeMenuText.hx",
    "ThemeMenuUndeclared": "src/fixture/theme/FooterNav.hx",
    "ThemeMenuInPost": "src/fixture/theme/MenuSummary.hx",
    "ThemeFooterComments": "src/fixture/theme/FooterComments.hx",
    "ThemeMenuTypo": "src/fixture/theme/MastheadTypo.hx",
    "TemplateRequestFieldType": "src/fixture/markup/ThemeArchiveRaw.hx",
    "TemplateFieldUnknown": "src/fixture/markup/ThemeTypo.hx",
    "TemplateFieldType": "src/fixture/markup/ThemeRawContent.hx",
    "TemplateRecordMutable": "src/fixture/markup/ThemeMutable.hx",
    "MarkupLoadedNarrowed": "src/fixture/markup/NegativeViews.hx",
    "MarkupLoaderDropped": "src/fixture/markup/NegativeViews.hx",
    "MarkupInlinePlanned": "src/fixture/markup/InlineViews.hx",
    "MarkupNoticePlanned": "src/fixture/markup/SyncNotice.hx",
    "SettingsAcronymField": "src/negative/settings/AcronymSettings.hx",
    "SettingsBadOption": "src/negative/settings/BadOptionSettings.hx",
    "SettingsComputedDefault": "src/negative/settings/ComputedDefaultSettings.hx",
    "SettingsConstructor": "src/negative/settings/ConstructorSettings.hx",
    "SettingsDigitField": "src/negative/settings/DigitSettings.hx",
    "SettingsInEditor": "src/negative/editor/EditorSettings.hx",
    "SettingsInMarkup": "src/fixture/markup/MarkupSettings.hx",
    "SettingsIntField": "src/negative/settings/CountSettings.hx",
    "SettingsInterface": "src/negative/settings/InterfaceSettings.hx",
    "SettingsLongOption": "src/negative/settings/LongSettings.hx",
    "PlannedDefaultChanged": "src/negative/settings/GreetingSettings.hx",
    "SettingsCoreOption": "src/negative/settings/FrontSettings.hx",
    "SettingsCoreOptionNamed": "src/negative/settings/RolesSettings.hx",
    "SettingsCoreOptionChildren": "src/negative/settings/ChildrenSettings.hx",
    "SettingsCoreOptionWidget": "src/negative/settings/WidgetTitleSettings.hx",
    "SettingsCoreOptionFtp": "src/negative/settings/CredentialsSettings.hx",
    "SettingsDefaultLineBreak": "src/negative/settings/BrokenDefaultSettings.hx",
    "SettingsDefaultNonAscii": "src/negative/settings/AccentSettings.hx",
    "SettingsNative": "src/negative/settings/NativeSettings.hx",
    "SettingsMarkupLabel": "src/negative/settings/MarkupLabelSettings.hx",
    "SettingsMetadataTwice": "src/negative/settings/TwiceLabelSettings.hx",
    "SettingsMethod": "src/negative/settings/MethodSettings.hx",
    "SettingsMissingDefault": "src/negative/settings/MissingDefaultSettings.hx",
    "SettingsMutableField": "src/negative/settings/MutableSettings.hx",
    "SettingsNoFields": "src/negative/settings/EmptySettings.hx",
    "SettingsNoStructInit": "src/negative/settings/PlainSettings.hx",
    "SettingsNotFinal": "src/negative/settings/OpenSettings.hx",
    "SettingsNullableField": "src/negative/settings/NullableSettings.hx",
    "SettingsOptionCollision": "src/negative/settings/CollidingSettings.hx",
    "SettingsOptionCollisionAcross": "src/negative/settings/EchoSettings.hx",
    "SettingsPrivateField": "src/negative/settings/PrivateFieldSettings.hx",
    "SettingsSharedModule": "src/negative/settings/SharedSettings.hx",
    "SettingsStaticMember": "src/negative/settings/StaticSettings.hx",
    "SettingsTypeParameter": "src/negative/settings/GenericSettings.hx",
    "SettingsUnknownMetadata": "src/negative/settings/LabelTypoSettings.hx",
    "BlocksAttributesMarkupField": "src/negative/blocks/MarkupFieldCard.hx",
    "BlocksAttributesAliasField": "src/negative/blocks/AliasFieldCard.hx",
    "BlocksAttributesAbstractField": "src/negative/blocks/AbstractFieldCard.hx",
    "BlocksAttributesPrivateField": "src/negative/blocks/PrivateFieldCard.hx",
    "BlocksAttributesNoDefault": "src/negative/blocks/NoDefaultCard.hx",
    "BlocksAttributesMethod": "src/negative/blocks/MethodCard.hx",
    "BlocksAttributesEnumField": "src/negative/blocks/EnumFieldCard.hx",
    "BlocksContextFieldType": "src/negative/blocks/FloatContext.hx",
    "BlocksContextCoreType": "src/negative/blocks/CoreTypeContext.hx",
    "BlocksContextCoreName": "src/negative/blocks/CoreNameContext.hx",
    "BlocksAttributesNotStructInit": "src/negative/blocks/PlainCard.hx",
    "BlocksAttributesStaticMember": "src/negative/blocks/StaticCard.hx",
    "BlocksAttributesMutable": "src/negative/blocks/MutableCard.hx",
    "BlocksAttributesSuperglobal": "src/negative/blocks/SuperglobalCard.hx",
    "BlocksAttributesAdapterVariable": "src/negative/blocks/ShadowCard.hx",
    "ContentClassName": "src/negative/content/FAQItem.hx",
    "ContentUnknownMetadata": "src/negative/content/OptionTask.hx",
    "ContentInvalidKey": "src/negative/content/DashKeyTask.hx",
    "ContentCoreKey": "src/negative/content/ThumbnailTask.hx",
    "ContentKeyTwice": "src/negative/content/TwiceKeyTask.hx",
    "ContentFieldType": "src/negative/content/RatioTask.hx",
    "ReadDeclaredFloatClass": "src/negative/content/RatioTask.hx",
    "ContentFieldCase": "src/negative/content/CaseTask.hx",
    "ContentNullableField": "src/negative/content/NullTask.hx",
    "TaxonomyFields": "src/negative/content/FieldTopic.hx",
    "TaxonomyClassName": "src/negative/content/HTTPTopic.hx",
}

# Negative fixtures that use cast, written by this script into a scratch
# source root at run time: the repository's weak-type guard refuses cast in
# every tracked Haxe file. (case: (line, token, message, source)).
GENERATED_NEGATIVES = {
    "RouteCapabilityCast": (
        7,
        'cast "edit_posts"',
        'WPHX7214: `Rest.get` permission `UserCan(cast "edit_posts")` converts a value to `Capability`, which would '
        "admit any capability name. Fix: Write the permission and its capability in the route call, such as "
        "`UserCan(EditPosts)`.",
        """package negative;

import wordpresshx.WordPress;

final class RouteCapabilityCast {
\tpublic static final definition = WordPress.plugin({
\t\troutes: [Rest.get("/todos/{id}", UserCan(cast "edit_posts"), show)]
\t});

\tpublic static function show(id:Int):{final id:Int;} {
\t\treturn {id: id};
\t}
}
""",
    ),
    # A post type reference converted with cast could name any post type
    # (WordPress.postTypeReference, which taxonomies and sidebars share).
    "SavedPostTypeCast": (
        7,
        'cast "post"',
        "WPHX7981: `PostTypes.saved` post type `cast \"post\"` converts a value, which could name any post type. Fix: Replace "
        "it with `Post` or `Page`.",
        """package negative;

import wordpresshx.WordPress;

final class SavedPostTypeCast {
\tpublic static final definition = WordPress.plugin({
\t\thooks: [Hook.action(PostTypes.saved(cast "post"), onSave)]
\t});

\tpublic static function onSave(postId:Int):Void {}
}
""",
    ),
    # An inline constant made with cast is not a Capability constant, and
    # Capability.custom would refuse its name, so the message gives the refusal.
    "RouteCapabilityInlineCast": (
        8,
        "Everyone",
        "WPHX7216: `Everyone` is the capability `exist`, which every user has, so the route would be public. Fix: "
        "Change the permission to `Public`.",
        """package negative;

import wordpresshx.WordPress;

final class RouteCapabilityInlineCast {
\tstatic inline final Everyone:Capability = cast "exist";
\tpublic static final definition = WordPress.plugin({
\t\troutes: [Rest.get("/todos/{id}", UserCan(Everyone), show)]
\t});

\tpublic static function show(id:Int):{final id:Int;} {
\t\treturn {id: id};
\t}
}
""",
    ),
}

def _closed_set(case: str, declaration: str, field: str = "public final shelf = Shelf.Fiction;") -> str:
    """A post type class with one field and its closed set, with the plugin that declares it: `field` is line 7 and `declaration` starts at line 10."""
    return f"""package negative;

import wordpresshx.WordPress;
import wordpresshx.api.*;

@:structInit final class {case} {{
\t{field}
}}

{declaration}

final class {case}Site {{
\tpublic static final definition = WordPress.plugin({{postTypes: [PostTypes.of({case}, {{name: "ht_book"}})]}});
}}
"""


_SHELF = 'enum abstract Shelf(String) {\n\tfinal Fiction = "fiction";\n\tfinal Poetry = "poetry";\n}'
_POSTS = """
final class Books {
\tpublic static function poems():Int
\t\treturn POEMS;
}"""

# A closed set in post meta (WordPress.closedSet): an enum abstract over String, whose constants are literal,
# different ASCII words, and which no conversion fills with another word.
for _case, _line, _token, _message, _source in (
    (
        "ContentSetOfInts",
        7,
        "public final shelf = Shelf.Fiction;",
        "WPHX7056: Post meta field `ContentSetOfInts.shelf` has type `negative.Shelf`, which post meta cannot hold here. Fix: Give "
        "`shelf` the type `String`, `Int`, `Bool` or an enum abstract over `String`.",
        ("enum abstract Shelf(Int) {\n\tfinal Fiction = 1;\n}",),
    ),
    (
        "ContentSetOfEnum",
        7,
        "public final shelf = Shelf.Fiction;",
        "WPHX7056: Post meta field `ContentSetOfEnum.shelf` has type `negative.Shelf`, a Haxe `enum`, whose values are objects that post "
        "meta cannot hold. Fix: Give `shelf` the type `Shelf`, declared as `enum abstract Shelf(String) {final Fiction = \"fiction\"; final NonFiction = "
        "\"non-fiction\";}`.",
        ("enum Shelf {\n\tFiction;\n\tNonFiction;\n}",),
    ),
    # The words that a static block's attribute stores for the same enum.
    (
        "ContentSetOfBlockEnum",
        7,
        "public final shelf = Shelf.Fiction;",
        "WPHX7056: Post meta field `ContentSetOfBlockEnum.shelf` has type `negative.Shelf`, a Haxe `enum`, whose values are objects that "
        "post meta cannot hold. Fix: Give `shelf` the type `Shelf`, declared as `enum abstract Shelf(String) {final Fiction = \"novels\"; final Poetry = "
        "\"poetry\";}`.",
        ('enum Shelf {\n\t@:wpValue("novels") Fiction;\n\tPoetry;\n}',),
    ),
    (
        "ContentSetNullable",
        7,
        "public final shelf:Null<Shelf> = Shelf.Fiction;",
        "WPHX7056: Post meta field `ContentSetNullable.shelf` has type `Null<negative.Shelf>`, which may be null. Fix: Give `shelf` "
        "the type `negative.Shelf`.",
        (_SHELF, "public final shelf:Null<Shelf> = Shelf.Fiction;"),
    ),
    (
        "ContentSetFromString",
        7,
        "public final shelf = Shelf.Fiction;",
        "WPHX7043: Post meta field `ContentSetFromString.shelf` has type `negative.Shelf`, an enum abstract that converts `from "
        "String`, so it can hold a value that is none of its constants. Fix: Remove `from String` from `negative.Shelf`.",
        ('enum abstract Shelf(String) from String {\n\tfinal Fiction = "fiction";\n}',),
    ),
    (
        "ContentSetEmpty",
        7,
        "public final shelf:Shelf;",
        "WPHX7045: Post meta field `ContentSetEmpty.shelf` has type `negative.Shelf`, an enum abstract without constants. Fix: Add a "
        "constant to `negative.Shelf`.",
        ("enum abstract Shelf(String) {}", "public final shelf:Shelf;"),
    ),
    (
        "ContentSetNotLiteral",
        12,
        'final Poetry = "poe" + "try";',
        "WPHX7044: Post meta field `ContentSetNotLiteral.shelf` has type `negative.Shelf`, whose constant `Poetry` has a value that is "
        "not a literal. Fix: Write the value of `negative.Shelf.Poetry` as a literal, such as `final Poetry = \"poetry\";`.",
        ('enum abstract Shelf(String) {\n\tfinal Fiction = "fiction";\n\tfinal Poetry = "poe" + "try";\n}',),
    ),
    # Haxe gives such a constant its name as its word, so a new name would be a new word.
    (
        "ContentSetWithoutValue",
        12,
        "final Poetry;",
        "WPHX7044: Post meta field `ContentSetWithoutValue.shelf` has type `negative.Shelf`, whose constant `Poetry` has no value, so "
        "posts would store its name, and a new name would lose them. Fix: Write the value of `negative.Shelf.Poetry` as a literal, "
        "such as `final Poetry = \"poetry\";`.",
        ('enum abstract Shelf(String) {\n\tfinal Fiction = "fiction";\n\tfinal Poetry;\n}',),
    ),
    (
        "ContentSetWordTwice",
        12,
        'final Poetry = "fiction";',
        "WPHX7065: `negative.Shelf.Fiction` and `negative.Shelf.Poetry` both have the value `fiction`, so WordPress stores the same "
        "word for both. Fix: Give `negative.Shelf.Poetry` another word than `negative.Shelf.Fiction`, or remove it.",
        ('enum abstract Shelf(String) {\n\tfinal Fiction = "fiction";\n\tfinal Poetry = "fiction";\n}',),
    ),
    (
        "ContentSetWordCase",
        12,
        'final Poetry = "Fiction";',
        "WPHX7065: `negative.Shelf.Fiction` and `negative.Shelf.Poetry` have the values `fiction` and `Fiction`, which differ only in "
        "letter case, so a plain WordPress query for one finds both. Fix: Give `negative.Shelf.Poetry` another word than `negative.Shelf.Fiction`, or "
        "remove it.",
        ('enum abstract Shelf(String) {\n\tfinal Fiction = "fiction";\n\tfinal Poetry = "Fiction";\n}',),
    ),
    (
        "ContentSetWordSpaceAfter",
        12,
        'final Poetry = "poetry ";',
        "WPHX7067: The value of `negative.Shelf.Poetry` starts or ends with a space, which a form or an import that trims text removes. "
        "Fix: Write the value of `negative.Shelf.Poetry` as `\"poetry\"`.",
        ('enum abstract Shelf(String) {\n\tfinal Fiction = "fiction";\n\tfinal Poetry = "poetry ";\n}',),
    ),
    (
        "ContentSetWordSpaceBefore",
        12,
        'final Poetry = " poetry";',
        "WPHX7067: The value of `negative.Shelf.Poetry` starts or ends with a space, which a form or an import that trims text removes. "
        "Fix: Write the value of `negative.Shelf.Poetry` as `\"poetry\"`.",
        ('enum abstract Shelf(String) {\n\tfinal Fiction = "fiction";\n\tfinal Poetry = " poetry";\n}',),
    ),
    (
        "ContentSetWordNotAscii",
        12,
        'final Poetry = "poésie";',
        "WPHX7066: The value of `negative.Shelf.Poetry` has the character `é`, which a closed set does not hold yet. "
        "Fix: Replace `é` in the value of `negative.Shelf.Poetry` with printable ASCII; its `@:label` is ASCII too, and a translation of the "
        "label gives the text with `é`.",
        ('enum abstract Shelf(String) {\n\tfinal Fiction = "fiction";\n\tfinal Poetry = "poésie";\n}',),
    ),
    (
        "ContentSetPrivate",
        10,
        "lines 10-13",
        "WPHX7028: Post meta field `ContentSetPrivate.shelf` has the `private` type `Shelf`, which reads and writes of the post cannot "
        "name. Fix: Remove `private` from the declaration of `Shelf`.",
        ("private " + _SHELF,),
    ),
    (
        "ContentSetDefaultNoConstant",
        7,
        'cast "drama"',
        "WPHX7058: The default of post meta field `ContentSetDefaultNoConstant.shelf` is `cast \"drama\"`, not a constant of "
        "`negative.Shelf`. Fix: Write the default of `shelf` as a literal, such as `Shelf.Fiction`.",
        (_SHELF, 'public final shelf:Shelf = cast "drama";'),
    ),
    # Haxe's own check: a word is not a constant.
    (
        "ContentSetDefaultWord",
        7,
        'public final shelf:Shelf = "fiction";',
        "String should be negative.Shelf",
        (_SHELF, 'public final shelf:Shelf = "fiction";'),
    ),
    # Reads, writes and `switch` take the constants only.
    (
        "ReadSetWord",
        16,
        '"poetry"',
        "String should be Null<negative.Shelf>",
        (_SHELF + _POSTS.replace("POEMS", 'Posts.list(ReadSetWord, {meta: {shelf: "poetry"}}).length'),),
    ),
    (
        "WriteSetWord",
        16,
        '"drama"',
        "String should be Null<negative.Shelf>",
        (_SHELF + _POSTS.replace("POEMS", 'Posts.create(WriteSetWord, {title: "a", meta: {shelf: "drama"}}).match(Created(_)) ? 1 : 0'),),
    ),
    (
        "ReadSetOpenSwitch",
        18,
        "shelf",
        "Unmatched patterns: Poetry",
        (_SHELF + _POSTS.replace("POEMS", "[for (book in Posts.list(ReadSetOpenSwitch)) {\n\t\t\tfinal shelf = book.meta.shelf;\n\t\t\tswitch shelf {\n\t\t\t\tcase Fiction: 1;\n\t\t\t}\n\t\t}].length"),),
    ),
):
    GENERATED_NEGATIVES[_case] = (
        _line,
        _token,
        _message,
        _closed_set(_case, *_source),
    )



def _set_block(case: str, declaration: str, field: str = "public final shelf = Shelf.Fiction;") -> str:
    """A dynamic block whose one attribute, `field` in line 7, is of the closed set that `declaration` declares from line 10. The
    attributes class is checked before the views, which do not exist."""
    return f"""package negative;

import wordpresshx.WordPress;

/** The block's attributes. */
@:structInit final class {case} {{
\t{field}
}}

{declaration}

final class {case}Site {{
\tpublic static final definition = WordPress.plugin({{
\t\tblocks: [Blocks.dynamicBlock({case}, {{title: "Book", category: Widgets, edit: Views.edit, render: Views.render}})]
\t}});
}}
"""


# A closed set as a block attribute has the rules that it has as post meta.
for _case, _line, _token, _message, _source in (
    (
        "BlockSetDefaultCast",
        7,
        'cast "drama"',
        "WPHX7058: The default of attribute `BlockSetDefaultCast.shelf` is `cast \"drama\"`, not a constant of `negative.Shelf`. Fix: "
        "Write the default of `shelf` as a literal, such as `Shelf.Fiction`.",
        (_SHELF, 'public final shelf:Shelf = cast "drama";'),
    ),
    (
        "BlockSetNoDefault",
        7,
        "public final shelf:Shelf;",
        "WPHX7057: Attribute `BlockSetNoDefault.shelf` has no default. Fix: Write its default as the initializer, such as `public final "
        "shelf = Shelf.Fiction;`.",
        (_SHELF, "public final shelf:Shelf;"),
    ),
    (
        "BlockSetFromString",
        7,
        "public final shelf = Shelf.Fiction;",
        "WPHX7043: Attribute `BlockSetFromString.shelf` has type `negative.Shelf`, an enum abstract that converts `from String`, so it "
        "can hold a value that is none of its constants. Fix: Remove `from String` from `negative.Shelf`.",
        ('enum abstract Shelf(String) from String {\n\tfinal Fiction = "fiction";\n}',),
    ),
    (
        "BlockSetSameWord",
        12,
        'final Poetry = "fiction";',
        "WPHX7065: `negative.Shelf.Fiction` and `negative.Shelf.Poetry` both have the value `fiction`, so WordPress stores the same "
        "word for both. Fix: Give `negative.Shelf.Poetry` another word than `negative.Shelf.Fiction`, or remove it.",
        ('enum abstract Shelf(String) {\n\tfinal Fiction = "fiction";\n\tfinal Poetry = "fiction";\n}',),
    ),
):
    GENERATED_NEGATIVES[_case] = (_line, _token, _message, _set_block(_case, *_source))

# A type, capability or screen made with cast could be any value: each is refused at the cast.
for _case, _option, _value, _message in (
    (
        "NoticeTypeCast",
        "type",
        'cast "critical"',
        'WPHX7354: `AdminNotice.of` `type` `cast "critical"` is not a `NoticeType` constant written in the call. Fix: Write the '
        "type as a constant in the call, such as `type: Warning`.",
    ),
    (
        "NoticeCapabilityCast",
        "capability",
        'cast "exist"',
        'WPHX7356: `AdminNotice.of` `capability` `cast "exist"` converts a value to `Capability`, which would admit any '
        "capability name. Fix: Write the capability in the call, such as `capability: ManageOptions`.",
    ),
    (
        "NoticeScreenCast",
        "screens",
        '[cast "dashboard"]',
        'WPHX7359: `AdminNotice.of` screen `cast "dashboard"` converts a value, which could name any screen. Fix: Replace '
        '`cast "dashboard"` with `Dashboard` or `Plugins`.',
    ),
):
    GENERATED_NEGATIVES[_case] = (
        7,
        _value.strip("[]"),
        _message,
        f"""package negative;

import wordpresshx.WordPress;

final class {_case} {{
\tpublic static final definition = WordPress.plugin({{
\t\tnotices: [AdminNotice.of(welcome, {{{_option}: {_value}}})]
\t}});

\tpublic static function welcome():String {{
\t\treturn "Ready.";
\t}}
}}
""",
    )


# Defines that wphx would pass to the compile of these fixtures.
FIXTURE_DEFINES = {
    "negative.FireNullArgument": ["--macro", "wordpresshx.WordPress.requireNullSafety()"],
    "negative.FireInEditor": ["-D", "wordpress-hx-editor", "-D", "wordpress-hx-entry-point=negative.Site"],
    "negative.PlannedSanitizeDropped": ["-D", "wordpress-hx-planned-settings=planned/sanitize-dropped.txt"],
    "negative.PlannedDefaultChanged": ["-D", "wordpress-hx-planned-settings=planned/default-changed.txt"],
    "negative.EntryPointElsewhere": ["-D", "wordpress-hx-entry-point=negative.Site"],
    "negative.PlannedNoPlugin": [
        "-D",
        "wordpress-hx-entry-point=negative.PlannedNoPlugin",
        "-D",
        "wordpress-hx-planned-settings=planned/default-changed.txt",
        "--macro",
        "wordpresshx.WordPress.checkPlannedPlugin()",
    ],
    "negative.PrivateArgumentRenamed": [
        "-D",
        "wordpress-hx-private-callbacks=negative.PrivateArgumentRenamed.noteMenu(context:negative.settings.GreetingSettings)",
        "--macro",
        "wordpresshx.WordPress.checkPrivateCallbacks()",
    ],
    "negative.PrivateReturnChanged": [
        "-D",
        "wordpress-hx-private-callbacks=negative.PrivateReturnChanged.decorate(title:String):Void",
        "--macro",
        "wordpresshx.WordPress.checkPrivateCallbacks()",
    ],
    "negative.PrivateSettingsClass": [
        "-D",
        "wordpress-hx-private-callbacks=negative.PrivateSettingsClass.note(settings:negative.settings.AdvancedSettings)",
        "--macro",
        "wordpresshx.WordPress.checkPrivateCallbacks()",
    ],
    "negative.PrivateResponseChanged": [
        "-D",
        "wordpress-hx-private-responses=negative.PrivateResponseChanged.all=Array<String>",
        "--macro",
        "wordpresshx.WordPress.checkPrivateCallbacks()",
    ],
    # wphx gives a project's compile its asset roots; the path of an external template or a stylesheet must be a
    # file in one of them.
    "negative.TemplateExternalOutsideAssets": ["-D", "wordpress-hx-asset-roots=assets"],
    "negative.TemplateExternalMissing": ["-D", "wordpress-hx-asset-roots=assets"],
    "negative.TemplateExternalCase": ["-D", "wordpress-hx-asset-roots=assets"],
    "negative.ThemeStylesheetMissing": ["-D", "wordpress-hx-asset-roots=assets"],
    "negative.ThemeStylesheetCase": ["-D", "wordpress-hx-asset-roots=assets"],
    "negative.BlocksStyleMissing": ["-D", "wordpress-hx-asset-roots=assets"],
    "negative.BlocksStyleCase": ["-D", "wordpress-hx-asset-roots=assets"],
    "negative.ExternPhpMissing": ["-D", "wordpress-hx-asset-roots=assets"],
    "negative.ExternPhpCase": ["-D", "wordpress-hx-asset-roots=assets"],
    "fixture.theme.ExternalTheme": ["-D", "wordpress-hx-asset-roots=assets"],
    # WordPress.checkMarkupCallbacks reads only the typed signatures, so the stock
    # compile of the same markup package checks them as the reflaxe.php compile does.
    "negative.ThemeRendersNarrowed": [
        "-D",
        "wordpress-hx-theme-renders=planned/theme-renders-narrowed.txt",
        "--macro",
        "wordpresshx._internal.ThemeDeclaration.checkTemplates()",
    ],
    "negative.ThemeRendersKind": [
        "-D",
        "wordpress-hx-theme-renders=planned/theme-renders-kind.txt",
        "--macro",
        "wordpresshx._internal.ThemeDeclaration.checkTemplates()",
    ],
    "negative.ThemeRendersRequest": [
        "-D",
        "wordpress-hx-theme-renders=planned/theme-renders-request.txt",
        "--macro",
        "wordpresshx._internal.ThemeDeclaration.checkTemplates()",
    ],
    "negative.MarkupLoadedNarrowed": [
        "-D",
        "wordpress-hx-block-renders=hook-tracer/card=fixture.markup.NegativeViews.loaded(card:negative.blocks.Card)",
        "-D",
        'wordpress-hx-markup-loaded=block:hook-tracer/card=posts:Array<{authorId:Int,date:String,id:Int,link:String,menuOrder:Int,modified:String,parentId:Int,slug:String,status:String in ["publish"],title:String,type:String in ["post","page"]}>',
        "--macro",
        "wordpresshx.WordPress.checkMarkupCallbacks()",
    ],
    "negative.MarkupLoaderDropped": [
        "-D",
        "wordpress-hx-block-renders=hook-tracer/card=fixture.markup.NegativeViews.loaded(card:negative.blocks.Card)",
        "--macro",
        "wordpresshx.WordPress.checkMarkupCallbacks()",
    ],
    "negative.MarkupInlinePlanned": [
        "-D",
        "wordpress-hx-block-renders=hook-tracer/card=fixture.markup.InlineViews.card(card:negative.blocks.Card)",
        "--macro",
        "wordpresshx.WordPress.checkMarkupCallbacks()",
    ],
    "negative.MarkupNoticePlanned": [
        "-D",
        "wordpress-hx-notice-messages=fixture.markup.SyncNotice.plain(settings:fixture.notices.SyncSettings)",
        "--macro",
        "wordpresshx.WordPress.checkMarkupCallbacks()",
    ],
    "negative.PrivateLoaderResultChanged": [
        "-D",
        "wordpress-hx-private-loader-results=negative.PrivateLoaderResultChanged.newest=Array<String>",
        "--macro",
        "wordpresshx.WordPress.checkPrivateCallbacks()",
    ],
    "negative.PrivateResponseEnumChanged": [
        "-D",
        'wordpress-hx-private-responses=negative.PrivateResponseEnumChanged.shades=Array<String in ["light"]>',
        "--macro",
        "wordpresshx.WordPress.checkPrivateCallbacks()",
    ],
}


def compile_fixture(
    module: str, plan: Path, project_id: str = "hook-tracer", root: Path = FIXTURES, defines: list[str] | None = None
) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [
            "haxe",
            *API_PATHS,
            "-cp",
            "src",
            module,
            "-D",
            f"wordpress-hx-project-id={project_id}",
            "-D",
            "wordpress-hx-profile=wp70-release",
            "-D",
            "wordpress-hx-source-roots=src",
            "-D",
            f"wordpress-hx-plan-output={plan}",
            # The markup package: stock typing sees only its signatures (see
            # WordPress.markupLane); ServerMarkup comes from packages/hxx.
            "-cp",
            str(REPOSITORY / "packages/hxx/src"),
            "-D",
            "wordpress-hx-markup-package=fixture.markup",
            "--macro",
            "wordpresshx.WordPress.markupLane()",
            # The editor package: the server compiles see each module as a stub (see WordPress.stubPackage).
            "--macro",
            'wordpresshx.WordPress.stubPackage("fixture.editor")',
            "--no-output",
            *(FIXTURE_DEFINES.get(module, []) if defines is None else defines),
        ],
        cwd=root,
        text=True,
        capture_output=True,
        check=False,
    )


# The block wrapper rule (wordpresshx._internal.BlockWrapperRoot) reads HXX
# syntax, so it runs where the HXX parser is: here, as in the compile of the
# markup package, with tink_hxx through the Lix shim from packages/hxx. Each
# fixture is planned as the render function of probe/card. The positive ones
# compile; each negative one fails at the return that breaks the rule, with
# this message (written by hand).
BLOCK_ROOTS = PACKAGE / "test/block-roots/src"
BLOCK_ROOT_POSITIVE = ("OneRoot", "EmptyOrRoot")
BLOCK_ROOT_MESSAGE = (
    "WPHX7401: `blockroots.markup.{name}.render` returns {returned} here, but the dynamic block `probe/card` needs one "
    "element at the top to carry its wrapper attributes. Fix: Wrap what this `return` gives in one element, such as "
    "`<section>...</section>`, or return `Markup.empty()` to render nothing."
)
# What each refused return gives, as the report names it.
BLOCK_ROOT_RETURNED = {
    "ConditionalRoot": "`<if>` at the top of its markup",
    "HelperRoot": "`heading(card.title)`",
    "ShadowedEmpty": "`Markup.empty()`",
    "TwoRoots": "2 elements at the top of its markup",
    "TextRoot": "2 parts at the top of its markup",
    "LaterReturn": "2 elements at the top of its markup",
}
# (line, text the error range covers)
BLOCK_ROOT_NEGATIVE = {
    "ConditionalRoot": (9, "<if {card.title.length > 0}><h2>{card.title}</h2></if>"),
    "HelperRoot": (9, "heading(card.title)"),
    # The rule resolves Markup as Haxe does at the call: a project class of that name imported after the SDK's is not it.
    "ShadowedEmpty": (11, "Markup.empty()"),
}
# Markup with a fragment at the top cannot be committed: Haxe Formatter 1.18,
# which checks every committed module, breaks a fragment that follows
# `return`. These fixtures are written to a scratch class path instead.
BLOCK_ROOT_GENERATED_SOURCE = """package blockroots.markup;

import blockroots.Card;
import wordpress.hx.hxx.ServerMarkup;

final class {name} {{
\tpublic static function render(card:Card):ServerMarkup {{
{body}
\t}}
}}
"""
BLOCK_ROOT_GENERATED = {
    # Two elements at the top: neither is the block's wrapper.
    "TwoRoots": ("\t\treturn <><h2>{card.title}</h2><p>Second</p></>;", 8, "<><h2>{card.title}</h2><p>Second</p></>"),
    # Text at the top has no element to receive the wrapper attributes.
    "TextRoot": ("\t\treturn <>Title: {card.title}</>;", 8, "<>Title: {card.title}</>"),
    # The first return gives one element; the second gives two and is the one reported.
    "LaterReturn": (
        '\t\tif (card.title == "Card") {\n\t\t\treturn <section class="card"></section>;\n\t\t}\n'
        '\t\treturn <><section class="card"></section><hr/></>;',
        11,
        '<><section class="card"></section><hr/></>',
    ),
}


def compile_block_root(haxe: str, name: str, generated: Path) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [
            haxe,
            "-lib",
            "tink_hxx",
            "-cp",
            "src",
            *API_PATHS,
            "-cp",
            str(BLOCK_ROOTS),
            "-cp",
            str(generated),
            f"blockroots.markup.{name}",
            "-D",
            f"wordpress-hx-block-renders=probe/card=blockroots.markup.{name}.render(card:blockroots.Card)",
            "--macro",
            "wordpresshx.WordPress.checkMarkupCallbacks()",
            "--macro",
            "wordpress.hx.hxx.ServerHxx.enable()",
            "--no-output",
        ],
        cwd=REPOSITORY / "packages/hxx",
        text=True,
        capture_output=True,
        check=False,
    )


def check_block_wrapper_roots(scratch: Path) -> int:
    lix = subprocess.run(["bash", "-c", "command -v lix"], text=True, capture_output=True, check=True).stdout.strip()
    haxe = str(Path(lix).parent / "haxe")
    fixtures = sorted(path.stem for path in (BLOCK_ROOTS / "blockroots/markup").glob("*.hx"))
    if fixtures != sorted(BLOCK_ROOT_POSITIVE + tuple(BLOCK_ROOT_NEGATIVE)):
        raise SystemExit(f"block root fixtures and expectations differ: {fixtures}")
    generated = scratch / "block-roots"
    (generated / "blockroots/markup").mkdir(parents=True)
    cases: dict[str, tuple[Path, int, str]] = {
        name: (BLOCK_ROOTS / f"blockroots/markup/{name}.hx", line, token) for name, (line, token) in BLOCK_ROOT_NEGATIVE.items()
    }
    for name, (body, line, token) in BLOCK_ROOT_GENERATED.items():
        path = generated / f"blockroots/markup/{name}.hx"
        path.write_text(BLOCK_ROOT_GENERATED_SOURCE.format(name=name, body=body), encoding="utf-8")
        cases[name] = (path, line, token)
    for name in BLOCK_ROOT_POSITIVE:
        result = compile_block_root(haxe, name, generated)
        if result.returncode != 0:
            raise SystemExit(f"block root fixture {name} should compile:\n{result.stderr}")
    for name, (path, line, token) in cases.items():
        result = compile_block_root(haxe, name, generated)
        errors = [ERROR.match(text) for text in result.stderr.splitlines() if "Warning :" not in text]
        first = next((match for match in errors if match is not None), None)
        if result.returncode == 0 or first is None:
            raise SystemExit(f"block root fixture {name}: a positioned error was expected:\n{result.stderr}")
        covered = path.read_text(encoding="utf-8").splitlines()[line - 1][int(first["start"] or 1) - 1 : int(first["end"] or 1) - 1]
        if (Path(first["path"]).resolve(), int(first["line"]), covered, first["message"]) != (
            path.resolve(),
            line,
            token,
            BLOCK_ROOT_MESSAGE.format(name=name, returned=BLOCK_ROOT_RETURNED[name]),
        ):
            raise SystemExit(f"block root fixture {name}: unexpected error:\n{first.group(0)}")
    return len(cases)


# SettingsPage.url, PostTypes.listUrl and PostTypes.newUrl expand in the reflaxe.php compile of the markup package,
# which wphx gives the plan's page slugs and post type names. These fixtures are compiled as that compile types them:
# with the HXX parser (Lix shim from packages/hxx), the defines below as the plan of a plugin `link-board`, and,
# for the positive one, reflaxe.php itself, as PluginMarkupCompiler runs it.
ADMIN_URLS = PACKAGE / "test/admin-urls"
ADMIN_URL_DEFINES = [
    "-D",
    "wordpress-hx-settings-pages=adminurls.LinkSettings=link-board;adminurls.AdvancedSettings=link-board-advanced",
    "-D",
    "wordpress-hx-post-types=adminurls.Task=link_board_task",
    "-D",
    "wordpress-hx-markup-lane=adminurls.markup",
]
# The markup module compiled: (the file and line of the error, the text its range covers, the message), written by hand.
ADMIN_URL_NEGATIVE = {
    "SettingsNotListed": (
        "markup/SettingsNotListed.hx",
        10,
        "SpareSettings",
        "WPHX7327: `SettingsPage.url` names the class `adminurls.SpareSettings`, which `settings` of `WordPress.plugin` "
        "does not list as a settings class. Fix: Add `SettingsPage.of(SpareSettings)` to `settings`.",
    ),
    "PostTypeNotDeclared": (
        "markup/PostTypeNotDeclared.hx",
        10,
        "Note",
        "WPHX7980: `PostTypes.newUrl` post type `Note` names the class `adminurls.Note`, which `postTypes` of "
        "`WordPress.plugin` does not declare as a post type. Fix: Add `PostTypes.of(Note)` to `postTypes`, or name `Post` or "
        "`Page`.",
    ),
    # The variable holds LinkSettings, which the fix names.
    "SettingsClassVariable": (
        "markup/SettingsClassVariable.hx",
        11,
        "page",
        "WPHX7050: `SettingsPage.url` is given `page`, not the name of a class, so the page is not known when the plugin is "
        "built. Fix: Pass the class by its name, such as `SettingsPage.url(LinkSettings)`.",
    ),
    "PostTypeByString": (
        "markup/PostTypeByString.hx",
        9,
        '"Task"',
        'WPHX7981: `PostTypes.listUrl` post type `"Task"` names a post type by string. Fix: Replace it with a post type '
        "class of the plugin, `Post` or `Page`.",
    ),
    # Project code outside the markup package, which only the markup compile types, because markup calls it.
    "ThroughShortcut": (
        "Shortcuts.hx",
        9,
        "SettingsPage.url(LinkSettings)",
        "WPHX7703: `SettingsPage.url` is called in `adminurls.Shortcuts`, outside the markup package `adminurls.markup`, "
        "and only markup in that package writes the link it gives into HTML. Fix: Move this `SettingsPage.url` call into "
        "a function of `adminurls.markup`.",
    ),
}
# (text, kept), each what an `admin_url` filter or a loader returns, written from the run-time rule of
# UrlRule.PATTERN: a URL is kept when it starts with https://, http://, mailto:, tel:, sms: (in any letter case), a
# single / (not //), ? or #, or is a PHP file such as index.php, holds only the bytes that esc_url keeps (letters,
# digits, -~+_.?#=!&;,/:%@$|*'()[] and bytes from 0x80) and, outside the host, spaces, but no %0a, %0d, &# or &amp;#,
# and is at most 8,192 bytes long. A refused one must reach esc_url as "". A text in the place of `kept` is the URL that
# is left when the white space around it is taken away; Url.literal refuses such a literal.
# For a query, fragment or relative PHP link, /? must precede the first raw colon.
URL_RULE_CASES = [
    ("http://example.test/wp-admin/options-general.php?page=link-board", True),
    ("https://example.test/blog/wp-admin/edit.php?post_type=link_board_task", True),
    ("https://example.test/a?b=1&c=2&amp;d='e'(f)*[g]~h|i$j@k!l;m,n+o%20p%0b", True),
    ("HTTPS://EXAMPLE.TEST/A", True),
    ("HtTp://example.test", True),
    ("https://", True),
    ("/wp-admin/options-general.php?page=link-board", True),
    ("/", True),
    ("/ünïcödé", True),
    ("/x\u2028y", True),  # LINE SEPARATOR, Unicode whitespace outside ASCII: bytes from 0x80 are kept
    ("#", True),
    ("#section", True),
    # A colon after /? survives esc_url. The reverse order loses the entire link.
    ("#a:b", False),
    ("#notes%3Aday", True),
    ("#a/?b:c", True),
    ("#a:b/?c", False),
    ("?at=10:30", False),
    ("?at=10%3A30", True),
    ("index.php?time=10:30", False),
    ("index.php/?time=10:30", True),
    ("/posts/10:30", True),
    ("https://example.test:8080/notes", True),
    (" \t#a:b\n", False),
    (" #notes/?a:b ", "#notes/?a:b"),
    ("/&sol;other.test/x", True),  # a named reference: esc_url writes its & as &#038;, so it stays text
    ("/&amp;amp;#47;other.test/x", True),  # esc_url decodes one &amp; at most, which leaves &amp;#47;: text
    ("", False),
    ("//other.test/x", False),
    ("/\\other.test", False),
    ("https://example.test\\x", False),
    ("javascript:alert(1)", False),
    ("JaVaScRiPt:alert(1)", False),
    ("data:text/html,x", False),
    ("mailto:a@example.test?subject=Hi there", True),
    ("tel:+1 555 0100", True),
    ("sms:+15550100", True),
    ("?page=link-board", True),
    ("options-general.php?page=link-board", True),
    ("options-general.php:alert(1)", False),
    ("options_general.php", False),
    ("example.test/x", False),
    ("ftp://example.test", False),
    ("?paged=2", True),
    ("index.php?p=3", True),
    ("/x ", "/x"),
    ("/x y", True),
    ("/ /other.test/x", True),
    ("/{x}", False),
    ("/x%0Ay", False),
    ("https://a b", False),
    ("https://a\tb", False),
    ("http://example.test/wp-admin/\n", "http://example.test/wp-admin/"),
    ("http://example.test/wp-admin/\r\njavascript:alert(1)", False),
    (" /x", "/x"),
    ("\u00a0/x", False),  # NO-BREAK SPACE first: none of the starts
    ("\t\r\n /x", "/x"),
    (" //other.test/x", False),
    ("\n/\\other.test/x", False),
    ("\t javascript:alert(1)", False),
    ("/\t/other.test/x", False),
    ("/\n/other.test/x", False),
    ("/ \r/other.test/x", False),
    (" ", False),
    ("\x00/x", False),
    ("/x\x00", False),
    ("/x\x1f", False),
    ("/x\x7f", False),
    # Bytes that esc_url deletes or a browser decodes, so that the link would become //host.
    ('/"/other.test/x', False),
    ("/</other.test/x", False),
    ("/{/other.test/x", False),
    ("/^/other.test/x", False),
    ("/`/other.test/x", False),
    ("/%0a/other.test/x", False),
    ("/%0D/other.test/x", False),
    ("/&#47;other.test/x", False),
    ("/&#x2f;other.test/x", False),
    ("/&#9;/other.test/x", False),
    ("/&#92;other.test/x", False),
    # The esc_url of WordPress 6.8 and earlier decodes &amp; before a numeric reference, so &amp;#47; became &#047;.
    ("/&amp;#47;other.test/x", False),
    ("/&AMP;#x2f;other.test/x", False),
    ("/" + "a" * 8191, True),
    ("/" + "a" * 8192, False),
]
# Values that Haxe strings cannot hold, run in PHP only: bytes that are not UTF-8, which PCRE without the `u` flag
# reads as bytes, so they neither make preg_replace fail (null) nor are refused for that; and a value of 2 MB, which
# the length bound refuses without reaching PCRE's backtracking limit.
URL_RULE_BYTE_CASES = [
    (b"/x\xff\xfe", True),
    (b"javascript:\xff", False),
    (b"/" + b"a" * 2_000_000, False),
    (b"/" + b"a" * 2_000_000 + b" ", False),
]


def url_results() -> list[str]:
    """What the generated check must give for each text of both tables, as `u` and its hex, which the PHP runners print."""
    results = [(url if kept is True else kept or "").encode("utf-8") for url, kept in URL_RULE_CASES]
    results += [url if kept else b"" for url, kept in URL_RULE_BYTE_CASES]
    return ["u" + result.hex() for result in results]


def write_url_cases(directory: Path) -> None:
    """Every URL of both tables as `urls.hex`, one line each, which the PHP runners read."""
    urls = [url.encode("utf-8") for url, _ in URL_RULE_CASES] + [url for url, _ in URL_RULE_BYTE_CASES]
    (directory / "urls.hex").write_text("".join("u" + url.hex() + "\n" for url in urls), encoding="ascii")


ADMIN_URL_RUNNER = r"""<?php
declare(strict_types=1);

namespace {
    // Stand-ins for WordPress: admin_url() gives the site's admin URL and the path, or what a filter returned,
    // which may be another type than a string.
    $GLOBALS['admin_base'] = 'http://example.test/wp-admin/';
    $GLOBALS['admin_filtered'] = null;
    $GLOBALS['admin_filtering'] = false;
    $GLOBALS['admin_paths'] = array();
    $GLOBALS['escaped_urls'] = array();

    /** @return mixed */
    function admin_url(string $path = '', string $scheme = 'admin') {
        $GLOBALS['admin_paths'][] = $path;
        return $GLOBALS['admin_filtering'] ? $GLOBALS['admin_filtered'] : $GLOBALS['admin_base'] . $path;
    }

    function esc_url(string $url): string {
        $GLOBALS['escaped_urls'][] = $url;
        return htmlspecialchars($url, ENT_QUOTES);
    }

    function esc_html(string $text): string {
        return htmlspecialchars($text, ENT_QUOTES);
    }

    /** What reaches esc_url for the eight links, when admin_url() returns $value: one URL, as hex. */
    function verdict($value): string {
        $links = 'Link\\Board\\Markup\\Hx_9_adminurls_6_markup_5_Links';
        $GLOBALS['admin_filtering'] = true;
        $GLOBALS['admin_filtered'] = $value;
        $GLOBALS['escaped_urls'] = array();
        $links::settings(1);
        $links::tasks('x');
        $links::core('x');
        $seen = array_values(array_unique($GLOBALS['escaped_urls']));
        if (count($GLOBALS['escaped_urls']) !== 8 || count($seen) !== 1) {
            return 'mixed';
        }
        return 'u' . bin2hex($seen[0]);
    }

    require $argv[1];
    $links = 'Link\\Board\\Markup\\Hx_9_adminurls_6_markup_5_Links';
    $result = array('markup' => array($links::settings(2), $links::tasks('All <tasks>'), $links::core('Posts')), 'paths' => $GLOBALS['admin_paths']);
    // A site served from a subdirectory over HTTPS.
    $GLOBALS['admin_base'] = 'https://example.test/blog/wp-admin/';
    $GLOBALS['escaped_urls'] = array();
    $links::settings(1);
    $links::tasks('x');
    $links::core('x');
    $result['subdirectory'] = $GLOBALS['escaped_urls'];
    // An admin_url filter that returns each URL of the file.
    $result['verdicts'] = array();
    foreach (file($argv[2], FILE_IGNORE_NEW_LINES) as $line) {
        $result['verdicts'][] = verdict((string) hex2bin(substr($line, 1)));
    }
    // A filter that returns no string, such as one that forgets to return: an empty link, not a TypeError.
    $result['notStrings'] = array(verdict(null), verdict(false), verdict(7), verdict(1.5));
    echo json_encode($result, JSON_UNESCAPED_SLASHES);
}
"""


def admin_url_haxe(arguments: list[str], sources: Path = ADMIN_URLS / "src") -> subprocess.CompletedProcess[str]:
    """Haxe with the HXX parser, as the compile of a markup package runs it, with `sources` on the class path."""
    lix = subprocess.run(["bash", "-c", "command -v lix"], text=True, capture_output=True, check=True).stdout.strip()
    return subprocess.run(
        [str(Path(lix).parent / "haxe"), "-lib", "tink_hxx", "-cp", "src", *API_PATHS, "-cp", str(sources), *arguments],
        cwd=REPOSITORY / "packages/hxx",
        text=True,
        capture_output=True,
        check=False,
    )


def first_error(result: subprocess.CompletedProcess[str]) -> re.Match[str] | None:
    errors = [ERROR.match(text) for text in result.stderr.splitlines() if "Warning :" not in text]
    return next((match for match in errors if match is not None), None)


def check_admin_urls(scratch: Path) -> int:
    """SettingsPage.url and the post type URLs: the refusals at the class, the PHP that reflaxe.php writes for the
    positive fixture (reviewed golden), and what that PHP links to for each value an `admin_url` filter can give,
    on the host's PHP and in the pinned PHP 7.4 and 8.4 images, against verdicts written by hand."""
    markup = [
        "-D",
        "reflaxe_php_profile=php74-modern-v1",
        *ADMIN_URL_DEFINES,
        "--macro",
        "wordpress.hx.hxx.ServerHxx.enable()",
    ]
    fixtures = sorted(path.stem for path in (ADMIN_URLS / "src/adminurls/markup").glob("*.hx"))
    if fixtures != sorted(["Links", *ADMIN_URL_NEGATIVE]):
        raise SystemExit(f"admin URL fixtures and expectations differ: {fixtures}")
    for name, (relative, line, token, message) in ADMIN_URL_NEGATIVE.items():
        result = admin_url_haxe([f"adminurls.markup.{name}", *markup, "--no-output"])
        first = first_error(result)
        if result.returncode == 0 or first is None:
            raise SystemExit(f"admin URL fixture {name}: a positioned error was expected:\n{result.stderr}")
        path = ADMIN_URLS / "src/adminurls" / relative
        covered = path.read_text(encoding="utf-8").splitlines()[line - 1][int(first["start"] or 1) - 1 : int(first["end"] or 1) - 1]
        if (Path(first["path"]).resolve(), int(first["line"]), covered, first["message"]) != (path.resolve(), line, token, message):
            raise SystemExit(f"admin URL fixture {name}: unexpected error:\n{first.group(0)}")
    # Without the plan's names, the editor's compile of the markup package (-D wordpress-hx-ide) types a call and checks
    # only its form; any other compile without them is a defect of wphx, not a silent empty link.
    without_plan = ["adminurls.markup.SettingsNotListed", "-D", "reflaxe_php_profile=php74-modern-v1", "--macro",
                    "wordpress.hx.hxx.ServerHxx.enable()", "--no-output"]  # fmt: skip
    editor = admin_url_haxe([*without_plan, "-D", "wordpress-hx-ide"])
    if editor.returncode != 0:
        raise SystemExit(f"the editor's markup compile should type an admin URL without the plan's names:\n{editor.stderr}")
    defect = admin_url_haxe(without_plan)
    if defect.returncode == 0 or "WPHX7015: wphx compiled the markup package without the settings pages and post types of the plan" not in defect.stderr:
        raise SystemExit(f"a markup compile without the plan's names should stop as a defect:\n{defect.stderr}")
    # The positive fixture through reflaxe.php, with PluginMarkupCompiler's arguments.
    reflaxe = subprocess.run(["haxelib", "libpath", "reflaxe:4.0.0-beta"], text=True, capture_output=True, check=True).stdout.strip()
    graph = scratch / "admin-urls-graph"
    compiled = admin_url_haxe(
        [
            "-cp", str(REPOSITORY / "compiler/reflaxe.php/src"), "-cp", str(Path(reflaxe) / "src"),
            "-D", "reflaxe=4.0.0-beta", "--macro", 'nullSafety("reflaxe")', "--macro", "reflaxe.ReflectCompiler.Start()",
            "-D", f"reflaxe_php_source_root={ADMIN_URLS / 'src'}", "-D", f"reflaxe_php_output={graph}",
            "-D", "reflaxe_php_library", "-D", "reflaxe_php_namespace=Link\\Board\\Markup", "-D", "wordpress-hx-project-id=link-board",
            *markup, "adminurls.markup.Links", "--macro", "reflaxe.php.compiler.CompilerInit.Start()",
        ]
    )  # fmt: skip
    generated = graph / "modules/9_adminurls/6_markup/5_Links/5_Links.php"
    if compiled.returncode != 0 or not generated.is_file():
        raise SystemExit(f"the admin URL fixture did not compile through reflaxe.php:\n{compiled.stderr}")
    expected_php = (ADMIN_URLS / "expected/Links.php").read_text(encoding="utf-8")
    if generated.read_text(encoding="utf-8") != expected_php:
        raise SystemExit(f"generated admin URL PHP differs from the reviewed golden:\n{generated.read_text(encoding='utf-8')}")
    # Url.literal checks a URL literal with the same rule at compile time: in the Haxe macro interpreter, it gives
    # the written verdict for each URL.
    cases = scratch / "admin-url-cases"
    cases.mkdir()
    (cases / "haxe.hex").write_text("".join("u" + url.encode("utf-8").hex() + "\n" for url, _ in URL_RULE_CASES), encoding="ascii")
    probe = subprocess.run(
        ["haxe", "-cp", str(REPOSITORY / "packages/hxx/src"), "-cp", str(ADMIN_URLS / "probe"), "--macro",
         f"UrlRuleProbe.run('{cases / 'haxe.hex'}')"],
        text=True, capture_output=True, check=False,
    )  # fmt: skip
    literal = probe.stdout.splitlines()
    if probe.returncode != 0 or len(literal) != len(URL_RULE_CASES):
        raise SystemExit(f"the Url.literal probe failed:\n{probe.stdout}{probe.stderr}")
    for (url, kept), verdict in zip(URL_RULE_CASES, literal):
        if verdict != ("kept" if kept is True else "rejected"):
            raise SystemExit(f"{url[:40]!r}: written {'kept' if kept is True else 'rejected'}, Url.literal {verdict}")
    write_url_cases(cases)
    (cases / "Links.php").write_bytes(generated.read_bytes())
    (cases / "run-links.php").write_text(ADMIN_URL_RUNNER, encoding="utf-8")
    admin = "http://example.test/wp-admin/"
    subdirectory = "https://example.test/blog/wp-admin/"
    paths = [
        "options-general.php?page=link-board",
        "options-general.php?page=link-board-advanced",
        "edit.php?post_type=link_board_task",
        "post-new.php?post_type=link_board_task",
        # Core's post types: WordPress's Posts menu links edit.php and post-new.php without post_type.
        "edit.php",
        "post-new.php",
        "edit.php?post_type=page",
        "post-new.php?post_type=page",
    ]
    check_php_runs(
        cases,
        ["run-links.php", "Links.php", "urls.hex"],
        {
            "markup": [
                f'<span>2 links wait. <a href="{admin}options-general.php?page=link-board">Settings</a> '
                f'<a href="{admin}options-general.php?page=link-board-advanced">Advanced</a></span>',
                f'<p><a href="{admin}edit.php?post_type=link_board_task">All &lt;tasks&gt;</a> '
                f'<a href="{admin}post-new.php?post_type=link_board_task">Add a task</a></p>',
                f'<p><a href="{admin}edit.php">Posts</a> <a href="{admin}post-new.php">Add a post</a> '
                f'<a href="{admin}edit.php?post_type=page">Pages</a> <a href="{admin}post-new.php?post_type=page">Add a page</a></p>',
            ],
            "paths": paths,
            "subdirectory": [subdirectory + path for path in paths],
            "verdicts": url_results(),
            "notStrings": ["u", "u", "u", "u"],
        },
        "the admin URL markup",
    )
    return len(ADMIN_URL_NEGATIVE) + 1


# What a theme template may translate (wordpresshx.I18n in a theme's markup package, test/theme/translations): its
# own text, with the String and Int values of its records, but no HTML or URL value, which belongs in the markup next
# to the text. The modules are compiled as the compile of a theme's markup package types them, for the theme
# quiet-press. Each negative must fail with (line, the text its range covers, the message), written by hand.
THEME_TRANSLATIONS = PACKAGE / "test/theme/translations"
THEME_TRANSLATION_NEGATIVE = {
    "PaginationInText": (
        10,
        "'More results: ${request.pagination}'",
        "WPHX7865: `tr` value `$request.pagination` is a `TemplateTagHtml`, which is HTML, and a translated text is plain "
        "text. Fix: Print `{request.pagination}` in the markup outside the translated text, such as "
        '`{tr("...")} {request.pagination}`.',
    ),
    "ContentInText": (
        10,
        "'${post.title}: ${post.content}'",
        "WPHX7865: `tr` value `$post.content` is a `PostContent`, which is HTML, and a translated text is plain text. "
        'Fix: Print `{post.content}` in the markup outside the translated text, such as `{tr("...")} {post.content}`.',
    ),
    "LinkInText": (
        10,
        "'Read it at ${post.link}'",
        "WPHX7865: `tr` value `$post.link` is a `ValidatedUrl`, a URL for a link, and a translated text is plain text. "
        'Fix: Print `{post.link}` in the markup outside the translated text, such as `<a href={post.link}>{tr("...")}</a>`.',
    ),
    # A link that may be null gets this error, not WPHX7861, whose default "" would not be a ValidatedUrl.
    "NullableLinkInText": (
        10,
        "'Read more at $target'",
        "WPHX7865: `tr` value `$target` is a `ValidatedUrl`, a URL for a link, and a translated text is plain text. "
        'Fix: Print `{target}` in the markup outside the translated text, such as `<a href={target}>{tr("...")}</a>`.',
    ),
}
# The positive module, Translated, through reflaxe.php: each gettext call that tr and trn must write, written by hand
# from their rules (README "Translations"), with the theme's slug as the text domain, each value numbered in the text and
# passed to sprintf, the translators: comment before the call, and the result escaped where the markup prints it. The
# generated PHP is compared with whitespace runs read as one space.
THEME_TRANSLATION_CALLS = (
    "\\esc_html( \\sprintf( /* translators: %1$s: searchQuery */ \\__( 'Results for %1$s', 'quiet-press' ), $request['searchQuery'] ) )",
    "\\esc_html( \\sprintf( /* translators: %1$d: length */ \\_n( 'One post on this page', '%1$d posts on this page', \\count( $posts ), 'quiet-press' ), (string) \\count( $posts ) ) )",
    "\\esc_html( \\sprintf( /* translators: 1: id, 2: date */ \\__( 'No. %1$d, %2$s', 'quiet-press' ), (string) $post['id'], $post['date'] ) )",
    "\\esc_html( \\sprintf( /* translators: %1$s: date */ \\__( 'Posted on %1$s', 'quiet-press' ), $post['date'] ) )",
    "\\esc_html( \\_x( 'Permalink', 'noun', 'quiet-press' ) )",
    "\\esc_html( \\sprintf( /* translators: The name of the site */ \\__( '%1$s is written in Haxe.', 'quiet-press' ), $site['name'] ) )",
)


def check_theme_translations(scratch: Path) -> int:
    """A theme template's tr and trn: the refusals of an HTML or URL value at the text, and the gettext calls that
    reflaxe.php writes for the positive module, against THEME_TRANSLATION_CALLS."""
    sources = THEME_TRANSLATIONS / "src"
    markup = ["-D", "reflaxe_php_profile=php74-modern-v1", "-D", "wordpress-hx-project-id=quiet-press", "--macro", "wordpress.hx.hxx.ServerHxx.enable()"]
    fixtures = sorted(path.stem for path in (sources / "themetr/markup").glob("*.hx"))
    if fixtures != sorted(["Translated", *THEME_TRANSLATION_NEGATIVE]):
        raise SystemExit(f"theme translation fixtures and expectations differ: {fixtures}")
    for name, (line, token, message) in THEME_TRANSLATION_NEGATIVE.items():
        result = admin_url_haxe([f"themetr.markup.{name}", *markup, "--no-output"], sources)
        first = first_error(result)
        if result.returncode == 0 or first is None:
            raise SystemExit(f"theme translation fixture {name}: a positioned error was expected:\n{result.stderr}")
        path = sources / "themetr/markup" / f"{name}.hx"
        covered = path.read_text(encoding="utf-8").splitlines()[line - 1][int(first["start"] or 1) - 1 : int(first["end"] or 1) - 1]
        if (Path(first["path"]).resolve(), int(first["line"]), covered, first["message"]) != (path.resolve(), line, token, message):
            raise SystemExit(f"theme translation fixture {name}: unexpected error:\n{first.group(0)}")
    reflaxe = subprocess.run(["haxelib", "libpath", "reflaxe:4.0.0-beta"], text=True, capture_output=True, check=True).stdout.strip()
    graph = scratch / "theme-translations-graph"
    compiled = admin_url_haxe(
        [
            "-cp", str(REPOSITORY / "compiler/reflaxe.php/src"), "-cp", str(Path(reflaxe) / "src"),
            "-D", "reflaxe=4.0.0-beta", "--macro", 'nullSafety("reflaxe")', "--macro", "reflaxe.ReflectCompiler.Start()",
            "-D", f"reflaxe_php_source_root={sources}", "-D", f"reflaxe_php_output={graph}",
            "-D", "reflaxe_php_library", "-D", "reflaxe_php_namespace=Quiet\\Press\\Markup",
            *markup, "themetr.markup.Translated", "--macro", "reflaxe.php.compiler.CompilerInit.Start()",
        ],
        sources,
    )  # fmt: skip
    generated = graph / "modules/7_themetr/6_markup/10_Translated/10_Translated.php"
    if compiled.returncode != 0 or not generated.is_file():
        raise SystemExit(f"the theme translation fixture did not compile through reflaxe.php:\n{compiled.stderr}")
    text = re.sub(r"\s+", " ", generated.read_text(encoding="utf-8"))
    for call in THEME_TRANSLATION_CALLS:
        if call not in text:
            raise SystemExit(f"the theme translation PHP lacks the hand-written call:\n  {call}\n{generated.read_text(encoding='utf-8')}")
    if text.count("'quiet-press'") != len(THEME_TRANSLATION_CALLS):
        raise SystemExit(f"the theme translation PHP has another gettext call than the hand-written ones:\n{generated.read_text(encoding='utf-8')}")
    return len(THEME_TRANSLATION_NEGATIVE)


def check_markup_loaded_control(scratch: Path) -> None:
    """The markup tamper cases fail because of the rewrite: the plan's own entries compile."""
    defines = [
        value.replace('status:String in ["publish"]', 'status:String in ["publish","future","draft","pending","private"]')
        for value in FIXTURE_DEFINES["negative.MarkupLoadedNarrowed"]
    ]
    assert defines != FIXTURE_DEFINES["negative.MarkupLoadedNarrowed"]
    result = compile_fixture("negative.MarkupLoadedNarrowed", scratch / "markup-loaded-control.json", defines=defines)
    if result.returncode != 0:
        raise SystemExit(f"the markup check refused the planned loaded entry it should accept:\n{result.stderr}")


def check_fire_free_name(scratch: Path) -> None:
    """FireDynamicCoreHook fails because of its slug: a name that WordPress's `user_*` fits by chance can be fired."""
    result = compile_fixture("fixture.LongerPrefix", scratch / "longer-prefix.json", "user-role-editor")
    if result.returncode != 0:
        raise SystemExit(f"firing a hook of the plugin user-role-editor was refused:\n{result.stderr}")


def check_markup_inline_control(scratch: Path) -> None:
    """MarkupInlinePlanned fails because the planned function is inline: the normal one it registers compiles."""
    defines = [value.replace("InlineViews.card(", "InlineViews.plainCard(") for value in FIXTURE_DEFINES["negative.MarkupInlinePlanned"]]
    assert defines != FIXTURE_DEFINES["negative.MarkupInlinePlanned"]
    result = compile_fixture("negative.MarkupInlinePlanned", scratch / "markup-inline-control.json", defines=defines)
    if result.returncode != 0:
        raise SystemExit(f"the markup check refused the normal render function it should accept:\n{result.stderr}")


def check_theme_renders_control(scratch: Path) -> None:
    """The theme tamper cases fail because of the rewrite: the plan's own entries compile."""
    defines = [value.replace("theme-renders-narrowed.txt", "theme-renders-control.txt") for value in FIXTURE_DEFINES["negative.ThemeRendersNarrowed"]]
    assert defines != FIXTURE_DEFINES["negative.ThemeRendersNarrowed"]
    result = compile_fixture("negative.ThemeRendersNarrowed", scratch / "theme-renders-control.json", defines=defines)
    if result.returncode != 0:
        raise SystemExit(f"the theme check refused the planned template entries it should accept:\n{result.stderr}")


def check_positive(scratch: Path, module: str, expected_name: str, project_id: str = "hook-tracer") -> None:
    plan = scratch / expected_name
    result = compile_fixture(module, plan, project_id)
    if result.returncode != 0:
        raise SystemExit(f"positive fixture {module} failed to compile:\n{result.stderr}")
    expected = json.loads((FIXTURES / "expected" / expected_name).read_text(encoding="utf-8"))
    actual = json.loads(plan.read_text(encoding="utf-8"))
    if actual != expected:
        raise SystemExit(
            f"positive plan of {module} differs from the hand-written expectation:\n"
            + json.dumps(actual, indent=2, sort_keys=True)
        )


POSITIVE_PLANS = (
    "hooks",
    "rest",
    "settings",
    "markup",
    "declared",
    "wpslug",
    "core",
    "lifecycle",
    "blocks",
    "extensions",
    "content",
    "notices",
    "admin",
)


def check_reads_fixture(scratch: Path) -> None:
    """Every form of the reads and writes of Posts and of Terms.forPost types with the result its annotation names, whether
    Haxe types the reads before WordPress.plugin (checked after typing) or after it (checked at once)."""
    for order in (["fixture.reads.Board", "fixture.reads.Site"], ["fixture.reads.Site", "fixture.reads.Board"]):
        plan = scratch / ("reads-" + order[0].rsplit(".", 1)[1] + ".json")
        result = subprocess.run(
            [
                "haxe", *API_PATHS, "-cp", "src", *order,
                "-D", "wordpress-hx-project-id=hook-tracer", "-D", "wordpress-hx-profile=wp70-release",
                "-D", "wordpress-hx-source-roots=src", "-D", f"wordpress-hx-plan-output={plan}", "--no-output",
            ],
            cwd=FIXTURES,
            text=True,
            capture_output=True,
            check=False,
        )  # fmt: skip
        if result.returncode != 0:
            raise SystemExit(f"the reads of fixture.reads.Board do not type with {order[0]} first:\n{result.stderr}")
    # The browser script's compile and an editor's display request check nothing, and type each read as
    # the record it returns, so the code around it types and completes: `task.meta.due` is a String.
    board = FIXTURES / "src/fixture/reads/Board.hx"
    editor = subprocess.run(
        ["haxe", *API_PATHS, "-cp", "src", "fixture.reads.Board", "-D", "wordpress-hx-editor", "-D", "wordpress-hx-project-id=hook-tracer", "--no-output"],
        cwd=FIXTURES,
        text=True,
        capture_output=True,
        check=False,
    )
    if editor.returncode != 0:
        raise SystemExit(f"the reads of fixture.reads.Board do not type in the browser script's compile:\n{editor.stderr}")
    offset = board.read_bytes().index(b"task.meta.due") + len(b"task.meta.")
    hover = subprocess.run(
        ["haxe", *API_PATHS, "-cp", "src", "--display", f"src/fixture/reads/Board.hx@{offset}@type", "-D", "wordpress-hx-project-id=hook-tracer"],
        cwd=FIXTURES,
        text=True,
        capture_output=True,
        check=False,
    )
    if hover.returncode != 0 or hover.stderr.strip().splitlines()[1:2] != ["String"]:
        raise SystemExit(f"a display request does not type `task.meta.due` as String:\n{hover.stderr}")


UPDATE_SOURCE = """package negative;

import negative.content.*;
import wordpresshx.WordPress;
import wordpresshx.api.Post;
import wordpresshx.api.PostDate;
import wordpresshx.api.PostOf;
import wordpresshx.api.PostPart;
import wordpresshx.api.Posts;

/** One mistake in a write or a read of a post. */
final class Update {
\tpublic static final definition = WordPress.plugin({
\t\tpostTypes: [PostTypes.of(Task), PostTypes.of(Job, {hierarchical: true, supports: [Title, Thumbnail]})],
\t\ttaxonomies: [Taxonomies.of(Topic, {postTypes: [Task, Post]}), Taxonomies.of(Label, {postTypes: [Job]})]
\t});

\tpublic static function write(task:PostOf<Task>, job:PostOf<Job>, post:Post, tasks:Array<PostOf<Task>>, passed:wordpresshx.api.HookPost):Bool {
\t\tfinal fields = {due: ""};
CODE
\t}
}
"""
# The cases that the null safety of the source roots finds, which `wphx` turns on in its typing compile.
NULLABLE_AUTHOR = "a list by an author that can be null"
NULLABLE_EXCLUDE = "a list without a post that can be null"
NULLABLE_IDS = "a list of IDs that can be null"
NULL_CASES = (NULLABLE_AUTHOR, NULLABLE_EXCLUDE, NULLABLE_IDS)
# The mistakes of the writes of Posts: (the statement, the text under the error, the message, the statement as the message's fix
# or Haxe's own expected type says, which must compile).
UPDATE_CASES: dict[str, tuple[str, str, str, str]] = {
    "unknown field": (
        'return Posts.update(task, {titel: "Friday"}).match(Refused(_));',
        '"Friday"',
        "WPHX7994: `Posts.update` names `titel`, which is no field of a post. Fix: Rename `titel` to `title`, or "
        "remove it.",
        'return Posts.update(task, {title: "Friday"}).match(Refused(_));',
    ),
    "unknown meta field": (
        'return Posts.update(task, {meta: {deu: "Friday"}}).match(Refused(_));',
        '"Friday"',
        "WPHX7994: `Posts.update` `meta` names `deu`, which the post type class `negative.content.Task` does not "
        "have. Fix: Rename `deu` to `due` or `estimate`, or remove it.",
        'return Posts.update(task, {meta: {due: "Friday"}}).match(Refused(_));',
    ),
    "a meta field outside meta": (
        'return Posts.update(task, {title: "a", due: "Friday"}).match(Refused(_));',
        '"Friday"',
        "WPHX7999: `Posts.update` names the post meta field `due` beside the post's own fields. Fix: Write it in "
        '`meta`, such as `meta: {due: ""}`.',
        'return Posts.update(task, {title: "a", meta: {due: "Friday"}}).match(Refused(_));',
    ),
    "wrong type": (
        "return Posts.update(task, {title: 5}).match(Refused(_));",
        "5",
        "Int should be Null<String>",
        'return Posts.update(task, {title: "5"}).match(Refused(_));',
    ),
    "wrong meta type": (
        'return Posts.update(task, {meta: {estimate: "2"}}).match(Refused(_));',
        '"2"',
        "String should be Null<Int>",
        "return Posts.update(task, {meta: {estimate: 2}}).match(Refused(_));",
    ),
    "field twice": (
        'return Posts.update(task, {meta: {due: "a", estimate: 1, due: "b"}}).match(Refused(_));',
        "due",
        "Duplicate field in object declaration : due",
        'return Posts.update(task, {meta: {due: "a", estimate: 1}}).match(Refused(_));',
    ),
    "a status by name": (
        'return Posts.update(task, {status: "publish"}).match(Refused(_));',
        '"publish"',
        "String should be Null<wordpresshx.api.PostStatus>",
        "return Posts.update(task, {status: Publish}).match(Refused(_));",
    ),
    "an unknown status": (
        "return Posts.update(task, {status: Published}).match(Refused(_));",
        "Published",
        "Identifier 'Published' is not part of wordpresshx.api.PostStatus (Suggestion: Publish)",
        "return Posts.update(task, {status: Publish}).match(Refused(_));",
    ),
    "a status without a date": (
        'return Posts.create(Task, {title: "a", status: Future}).match(Refused(_));',
        "Future",
        "WPHX7998: `Posts.create` sets the status `Future` without a date, which WordPress would publish at once. "
        'Fix: Add the date, such as `date: PostDate.site("2027-01-05T09:00")`, or write another status.',
        'return Posts.create(Task, {title: "a", status: Future, date: PostDate.site("2027-01-05T09:00")}).match(Refused(_));',
    ),
    "a taxonomy of another post type": (
        'return Posts.update(task, {terms: {taxonomy: Label, slugs: ["a"]}}).match(Refused(_));',
        "Label",
        "WPHX7989: `Posts.update` `terms` taxonomy `Label` is attached to `Job`, not to `Task`, which "
        "`Posts.update` writes. Fix: Add `Task` to the `postTypes` of `Taxonomies.of(Label)`.",
        'return Posts.update(job, {terms: {taxonomy: Label, slugs: ["a"]}}).match(Refused(_));',
    ),
    "a taxonomy by name": (
        'return Posts.create(Task, {terms: {taxonomy: "topic", slugs: ["a"]}}).match(Refused(_));',
        '"topic"',
        'WPHX7990: `Posts.create` `terms` taxonomy `"topic"` names a taxonomy by string. Fix: Replace it with a '
        "taxonomy class of the plugin.",
        'return Posts.create(Task, {terms: {taxonomy: Topic, slugs: ["a"]}}).match(Refused(_));',
    ),
    "terms as text": (
        'return Posts.update(task, {terms: "news"}).match(Refused(_));',
        '"news"',
        'WPHX7995: `Posts.update` `terms` is given `"news"`, not an object literal. Fix: Write the values as an '
        'object literal, such as `terms: {taxonomy: Topic, slugs: ["news"]}`.',
        'return Posts.update(task, {terms: {taxonomy: Topic, slugs: ["news"]}}).match(Refused(_));',
    ),
    "terms with a slug": (
        'return Posts.update(task, {terms: {taxonomy: Topic, slug: "news"}}).match(Refused(_));',
        '{taxonomy: Topic, slug: "news"}',
        "WPHX7995: `Posts.update` `terms` has `taxonomy`, `slug`, not `taxonomy` and `slugs`. Fix: Write the "
        'values as an object literal, such as `terms: {taxonomy: Topic, slugs: ["news"]}`.',
        'return Posts.update(task, {terms: {taxonomy: Topic, slugs: ["news"]}}).match(Refused(_));',
    ),
    "slugs that are no list": (
        'return Posts.update(task, {terms: {taxonomy: Topic, slugs: "news"}}).match(Refused(_));',
        '"news"',
        "String should be Null<Array<String>>",
        'return Posts.update(task, {terms: {taxonomy: Topic, slugs: ["news"]}}).match(Refused(_));',
    ),
    "a taxonomy twice": (
        'return Posts.update(task, {terms: [{taxonomy: Topic, slugs: ["a"]}, {taxonomy: Topic, slugs: ["b"]}]})'
        ".match(Refused(_));",
        "Topic",
        "WPHX7006: `Posts.update` sets the terms of `Topic` twice. Fix: Remove one of the two `Topic` fields.",
        'return Posts.update(task, {terms: [{taxonomy: Topic, slugs: ["a", "b"]}]}).match(Refused(_));',
    ),
    "meta of a post of WordPress": (
        'return Posts.update(post, {meta: {due: ""}}).match(Refused(_));',
        '{due: ""}',
        "WPHX7994: `Posts.update` names `meta`, which is no field of a post. Fix: Rename `meta` to `title`, "
        "`content`, `excerpt`, `slug`, `status`, `date`, `author`, `parent`, `featuredImage` or `terms`, or remove it.",
        'return Posts.update(post, {title: ""}).match(Refused(_));',
    ),
    "an ID": (
        'return Posts.updateWithoutPermissionCheck(7, {title: ""}).match(Refused(_));',
        "7",
        "WPHX7993: `Posts.updateWithoutPermissionCheck` post `7` has the type `Int`, not `PostOf<T>` or `Post`. "
        "Fix: Pass a `Post`, or a `PostOf` of one post type class, such as the post that `Posts.find(Task, id)` "
        "returned.",
        'return Posts.updateWithoutPermissionCheck(Posts.find(Task, 7), {title: ""}).match(Refused(_));',
    ),
    "an ID to delete": (
        "return Posts.deletePermanently(task.id).match(Refused(_));",
        "task.id",
        "WPHX7993: `Posts.deletePermanently` post `task.id` has the type `Int`, not `PostOf<T>` or `Post`. Fix: "
        "Pass a `Post`, or a `PostOf` of one post type class, such as the post that `Posts.find(Task, id)` "
        "returned.",
        "return Posts.deletePermanently(task).match(Refused(_));",
    ),
    "meta of a type without fields": (
        'return Posts.update(job, {meta: {due: ""}}).match(Refused(_));',
        '{due: ""}',
        "WPHX7996: `Posts.update` sets `meta` of `negative.content.Job`, which has no fields. Fix: Add a field to "
        '`Job`, such as `public final due = "";`, or remove `meta`.',
        'return Posts.update(job, {title: ""}).match(Refused(_));',
    ),
    "a class that the plugin does not declare": (
        'final tasks:Null<PostOf<Tasks>> = null; return Posts.update(tasks, {title: ""}).match(Refused(_));',
        "tasks",
        "WPHX7980: `Posts.update` post `tasks` names the class `negative.content.Tasks`, which `postTypes` of "
        "`WordPress.plugin` does not declare as a post type. Fix: Add `PostTypes.of(Tasks)` to `postTypes`, or "
        "name a post type class that it declares.",
        'final tasks:Null<PostOf<Task>> = null; return Posts.update(tasks, {title: ""}).match(Refused(_));',
    ),
    "a create of a class that the plugin does not declare": (
        'return Posts.create(Tasks, {title: ""}).match(Refused(_));',
        "Tasks",
        "WPHX7980: `Posts.create` post type `Tasks` names the class `negative.content.Tasks`, which `postTypes` "
        "of `WordPress.plugin` does not declare as a post type. Fix: Add `PostTypes.of(Tasks)` to `postTypes`, or "
        "name `Post` or `Page`.",
        'return Posts.create(Page, {title: ""}).match(Refused(_));',
    ),
    "a variable": (
        "return Posts.update(task, fields).match(Refused(_));",
        "fields",
        "WPHX7995: `Posts.update` is given `fields`, not an object literal. Fix: Write the values as an object "
        'literal, such as `{title: ""}`.',
        'return Posts.update(task, {title: ""}).match(Refused(_));',
    ),
    "no field": (
        "return Posts.update(task, {}).match(Refused(_));",
        "{}",
        "WPHX7995: `Posts.update` is given no field. Fix: Write the values as an object literal, such as `{title: "
        '""}`.',
        'return Posts.update(task, {title: ""}).match(Refused(_));',
    ),
    "no fields": (
        "return Posts.update(task).match(Refused(_));",
        "Posts.update(task)",
        "WPHX7062: `Posts.update` is called without fields. Fix: Complete the call, such as `Posts.update(task, "
        '{title: ""})`.',
        'return Posts.update(task, {title: ""}).match(Refused(_));',
    ),
    "no post": (
        "return Posts.trash().match(Refused(_));",
        "Posts.trash()",
        "WPHX7062: `Posts.trash` is called without a post. Fix: Complete the call, such as `Posts.trash(task)`.",
        "return Posts.trash(task).match(Refused(_));",
    ),
    "a success that is not one": (
        'Posts.update(task, {title: ""}); return true;',
        'Posts.update(task, {title: ""})',
        "WPHX7997: The result of `Posts.update` is not used, so nothing would tell that the write was refused. "
        "Fix: Switch on the result, with the cases `Updated(post)`, `Refused(reason)` and `Failed(failure)`.",
        'return switch Posts.update(task, {title: ""}) { case Updated(_): true; case Refused(_) | Failed(_): false; }',
    ),
    "a new post that may not exist": (
        'Posts.create(Task, {title: ""}); return true;',
        'Posts.create(Task, {title: ""})',
        "WPHX7997: The result of `Posts.create` is not used, so nothing would tell that the write was refused. "
        "Fix: Switch on the result, with the cases `Created(post)`, `Refused(reason)` and `Failed(post, failure)`.",
        'return switch Posts.create(Task, {title: ""}) { case Created(_): true; case Refused(_) | Failed(_): false; }',
    ),
    "a delete that may not have happened": (
        "Posts.deletePermanently(task); return true;",
        "Posts.deletePermanently(task)",
        "WPHX7997: The result of `Posts.deletePermanently` is not used, so nothing would tell that the write was "
        "refused. Fix: Switch on the result, with the cases `Removed`, `Refused(reason)` and `Failed`.",
        "return switch Posts.deletePermanently(task) { case Removed: true; case Refused(_) | Failed: false; }",
    ),
    "a result not used in a loop": (
        "for (item in tasks) if (item.id > 1) Posts.trashWithoutPermissionCheck(item); return true;",
        "Posts.trashWithoutPermissionCheck(item)",
        "WPHX7997: The result of `Posts.trash` is not used, so nothing would tell that the write was refused. "
        "Fix: Switch on the result, with the cases `Removed`, `Refused(reason)` and `Failed`.",
        "for (item in tasks) if (item.id > 1) switch Posts.trashWithoutPermissionCheck(item) { case Removed: case "
        "Refused(_) | Failed: return false; } return true;",
    ),
    "a case left out": (
        'return switch Posts.update(task, {title: ""}) { case Updated(_): true; case Refused(_): false; }',
        'Posts.update(task, {title: ""})',
        "Unmatched patterns: Failed",
        'return switch Posts.update(task, {title: ""}) { case Updated(_): true; case Refused(_) | Failed(_): false; }',
    ),
    # The form before a refusal had a reason. wphx adds the new form to Haxe's error (test-diagnostic-positions.py).
    "a refusal without its reason": (
        'return switch Posts.update(task, {title: ""}) { case Updated(_): true; case Refused | Failed(_): false; }',
        "Refused",
        "(reason : wordpresshx.api.PostRefusal) -> wordpresshx.api.PostUpdate<wordpresshx.api.PostOf<negative.content.Task>> should be "
        "wordpresshx.api.PostUpdate<wordpresshx.api.PostOf<negative.content.Task>>",
        'return switch Posts.update(task, {title: ""}) { case Updated(_): true; case Refused(_) | Failed(_): false; }',
    ),
    # The forms before a failure said what stopped the write.
    "a failure without its cause": (
        'return switch Posts.update(task, {title: ""}) { case Updated(_): true; case Refused(_) | Failed: false; }',
        "Failed",
        "(failure : wordpresshx.api.PostFailure) -> wordpresshx.api.PostUpdate<wordpresshx.api.PostOf<negative.content.Task>> should be "
        "wordpresshx.api.PostUpdate<wordpresshx.api.PostOf<negative.content.Task>>",
        'return switch Posts.update(task, {title: ""}) { case Updated(_): true; case Refused(_) | Failed(_): false; }',
    ),
    "a new post in part, without the cause": (
        'return switch Posts.create(Task, {title: ""}) { case Created(_): true; case Refused(_) | Failed(null): false; '
        "case Failed(task): task.id > 0; }",
        "Failed(null)",
        "Not enough arguments",
        'return switch Posts.create(Task, {title: ""}) { case Created(_): true; case Refused(_) | Failed(null, _): false; '
        "case Failed(task, _): task.id > 0; }",
    ),
    "a reason left out of a switch that names them": (
        "return switch Posts.trash(task) { case Removed: true; case Refused(NotAllowed | NoSuchPost | NotRegistered | WrongStatus | InvalidDate "
        "| MissingDate | DatePassed | DateAhead | WrongAuthor | WrongParent | WrongImage | NotInTrash | NoSuchTerm(_) | EmptyPost) | Failed: false; }",
        "NotAllowed | NoSuchPost | NotRegistered | WrongStatus | InvalidDate | MissingDate | DatePassed | DateAhead | WrongAuthor | "
        "WrongParent | WrongImage | NotInTrash | NoSuchTerm(_) | EmptyPost",
        "Unmatched patterns: Refused(NoTrash)",
        "return switch Posts.trash(task) { case Removed: true; case Refused(NoTrash) | Refused(_) | Failed: false; }",
    ),
    "a post that is there in part": (
        'return switch Posts.create(Task, {title: ""}) { case Created(_): true; case Refused(_) | Failed(null, _): '
        "false; }",
        "null",
        "Unmatched patterns: Failed(_, _)",
        'return switch Posts.create(Task, {title: ""}) { case Created(_) | Failed(_): true; case Refused(_): false; }',
    ),
    "a field that is not written yet": (
        'return Posts.create(Post, {title: "a", password: "b"}).match(Refused(_));',
        '"b"',
        "WPHX7950: `Posts.create` names `password`, which `Posts` cannot write yet. Fix: Remove `password`, or write it "
        "with a WordPress function that you declare as a Haxe extern.",
        'return Posts.create(Post, {title: "a"}).match(Refused(_));',
    ),
    "a date, as core REST and WordPress spell it": (
        'return Posts.update(task, {dateGmt: "2027-01-01"}).match(Refused(_));',
        '"2027-01-01"',
        "WPHX7994: `Posts.update` names `dateGmt`, which is no field of a post. Fix: Rename `dateGmt` to `date`, or remove it.",
        'return Posts.update(task, {date: PostDate.gmt("2027-01-01")}).match(Refused(_));',
    ),
    "the featured image by its REST name": (
        "return Posts.create(Post, {featured_media: 4}).match(Refused(_));",
        "4",
        "WPHX7994: `Posts.create` names `featured_media`, which is no field of a post. Fix: Rename `featured_media` to `featuredImage`, or remove it.",
        "return Posts.create(Post, {featuredImage: 4}).match(Refused(_));",
    ),
    "categories as a field": (
        "return Posts.create(Post, {categories: [4]}).match(Refused(_));",
        "[4]",
        "WPHX7994: `Posts.create` names `categories`, which is no field of a post. Fix: Rename `categories` to `terms`, "
        'such as `terms: {taxonomy: Category, slugs: ["news"]}`, or remove it.',
        'return Posts.create(Post, {terms: {taxonomy: Category, slugs: ["news"]}}).match(Refused(_));',
    ),
    "a date without its clock": (
        'return Posts.create(Task, {date: "2027-01-05T09:00"}).match(Refused(_));',
        '"2027-01-05T09:00"',
        'WPHX7922: `Posts.create` `date` `"2027-01-05T09:00"` is a `String`, not a `PostDate`. Fix: Write `PostDate.site("2027-01-05T09:00")` '
        'for a date on the site\'s clock, or `PostDate.gmt("2027-01-05T09:00")` for one in UTC.',
        'return Posts.create(Task, {date: PostDate.site("2027-01-05T09:00")}).match(Refused(_));',
    ),
    "a Haxe date": (
        "return Posts.update(task, {date: Date.now()}).match(Refused(_));",
        "Date.now()",
        "WPHX7922: `Posts.update` `date` `Date.now()` is a `Date`, not a `PostDate`. Fix: Write `PostDate.at(Date.now())`.",
        "return Posts.update(task, {date: PostDate.at(Date.now())}).match(Refused(_));",
    ),
    "an author by name": (
        'return Posts.update(post, {author: "anna"}).match(Refused(_));',
        '"anna"',
        "String should be Null<Int>",
        "return Posts.update(post, {author: 4}).match(Refused(_));",
    ),
    "a parent on a type without one": (
        "return Posts.update(task, {parent: 4}).match(Refused(_));",
        "4",
        "WPHX7923: `Posts.update` sets `parent`, but the post type `negative.content.Task` is not hierarchical. Fix: Remove `parent`; only a `Page` "
        "has one, and a post type with `hierarchical: true` in its `PostTypes.of`.",
        "return Posts.update(job, {parent: 4}).match(Refused(_));",
    ),
    "a parent of a blog post": (
        "return Posts.create(Post, {parent: 4}).match(Refused(_));",
        "4",
        "WPHX7923: `Posts.create` sets `parent`, but the post type `Post` is not hierarchical. Fix: Remove `parent`; only a `Page` "
        "has one, and a post type with `hierarchical: true` in its `PostTypes.of`.",
        "return Posts.create(Page, {parent: 4}).match(Refused(_));",
    ),
    "a featured image on a type without one": (
        "return Posts.create(Task, {featuredImage: 4}).match(Refused(_));",
        "4",
        "WPHX7924: `Posts.create` sets `featuredImage`, but the post type `negative.content.Task` has no featured image. Fix: Remove the featured image, or "
        "add `Thumbnail` to the `supports` of `PostTypes.of(Task)`.",
        "return Posts.create(Job, {featuredImage: 4}).match(Refused(_));",
    ),
    "a category on a type of the plugin": (
        'return Posts.create(Task, {terms: {taxonomy: Category, slugs: ["news"]}}).match(Refused(_));',
        "Category",
        "WPHX7921: `Posts.create` `terms` taxonomy `Category` is a taxonomy of WordPress's posts, not of `Task`, which `Posts.create` writes. "
        "Fix: Declare a taxonomy for `Task` with `Taxonomies.of`, and name its class.",
        'return Posts.create(Post, {terms: {taxonomy: Category, slugs: ["news"]}}).match(Refused(_));',
    ),
    "a tag on a page": (
        'return Posts.create(Page, {terms: {taxonomy: Tag, slugs: ["news"]}}).match(Refused(_));',
        "Tag",
        "WPHX7921: `Posts.create` `terms` taxonomy `Tag` is a taxonomy of WordPress's posts, not of `Page`, which `Posts.create` writes. "
        "Fix: Declare a taxonomy for `Page` with `Taxonomies.of`, and name its class.",
        'return Posts.update(post, {terms: [{taxonomy: Tag, slugs: ["news"]}, {taxonomy: Topic, slugs: []}]}).match(Refused(_));',
    ),
    "a category by its name in the database": (
        'return Posts.create(Post, {terms: {taxonomy: "category", slugs: ["news"]}}).match(Refused(_));',
        '"category"',
        'WPHX7990: `Posts.create` `terms` taxonomy `"category"` names a taxonomy of WordPress by string. Fix: Replace it with `Category`.',
        'return Posts.create(Post, {terms: {taxonomy: Category, slugs: ["news"]}}).match(Refused(_));',
    ),
    "a restore of a record": (
        "return Posts.restore(task, 4).match(Refused(_));",
        "task",
        "WPHX7981: `Posts.restore` post type `task` is not a post type class of the plugin, `Post` or `Page`. Fix: Replace it with a post type class "
        "of the plugin, `Post` or `Page`.",
        "return Posts.restore(Task, 4).match(Refused(_));",
    ),
    "a restore whose answer nobody reads": (
        "Posts.restore(Task, 4); return true;",
        "Posts.restore(Task, 4)",
        "WPHX7997: The result of `Posts.restore` is not used, so nothing would tell that the write was refused. Fix: Switch on the result, with the "
        "cases `Updated(post)`, `Refused(reason)` and `Failed(failure)`.",
        "return switch Posts.restore(Task, 4) { case Updated(_): true; case Refused(_) | Failed(_): false; }",
    ),
    "a field by its column": (
        'return Posts.create(Post, {post_name: "a"}).match(Refused(_));',
        '"a"',
        "WPHX7994: `Posts.create` names `post_name`, which is no field of a post. Fix: Rename `post_name` to "
        "`slug`, or remove it.",
        'return Posts.create(Post, {slug: "a"}).match(Refused(_));',
    ),
    "a short name that is another word": (
        'return Posts.create(Post, {title: "a", sku: "x"}).match(Refused(_));',
        '"x"',
        "WPHX7994: `Posts.create` names `sku`, which is no field of a post. Fix: Rename `sku` to `title`, "
        "`content`, `excerpt`, `slug`, `status`, `date`, `author`, `parent`, `featuredImage` or `terms`, or remove it.",
        'return Posts.create(Post, {title: "a", content: "x"}).match(Refused(_));',
    ),
    "no post type": (
        'return Posts.create({title: "a"}).match(Refused(_));',
        'Posts.create({title: "a"})',
        "WPHX7062: `Posts.create` is called without a post type. Fix: Complete the call, such as "
        '`Posts.create(Task, { title : "a" })`.',
        'return Posts.create(Task, {title: "a"}).match(Refused(_));',
    ),
    "terms without slugs": (
        "return Posts.update(task, {terms: {taxonomy: Topic}}).match(Refused(_));",
        "{taxonomy: Topic}",
        "WPHX7995: `Posts.update` `terms` gives no `slugs`. Fix: Write the values as an object literal, such as "
        '`terms: {taxonomy: Topic, slugs: ["news"]}`.',
        "return Posts.update(task, {terms: {taxonomy: Topic, slugs: []}}).match(Refused(_));",
    ),
    # The reads of one post by a key, and those that ask no permission.
    "a find by nothing": (
        "return Posts.findWithoutPermissionCheck(Task, {}) == null;",
        "{}",
        "WPHX7920: `Posts.findWithoutPermissionCheck` is given no key to find a post by. Fix: Write an id, or one key such as "
        '`{meta: {due: ""}}`.',
        'return Posts.findWithoutPermissionCheck(Task, {meta: {due: ""}}) == null;',
    ),
    "a find by two keys": (
        'return Posts.find(Task, {slug: "a", meta: {due: ""}}) == null;',
        '{slug: "a", meta: {due: ""}}',
        "WPHX7920: `Posts.find` is given `slug` and `meta`, not one key to find a post by. Fix: Write an id, or one key such as "
        '`{meta: {due: ""}}`.',
        'return Posts.find(Task, {slug: "a"}) == null;',
    ),
    "a find by another field": (
        'return Posts.find(Page, {title: "About"}) == null;',
        '{title: "About"}',
        "WPHX7920: `Posts.find` is given `title`, not one key to find a post by. Fix: Write an id, or one key such as "
        '`{slug: "about"}`.',
        'return Posts.find(Page, {slug: "about"}) == null;',
    ),
    "a find by a text": (
        'return Posts.find(Page, "about") == null;',
        '"about"',
        "WPHX7920: `Posts.find` is given a text, not an id. Fix: Write an id, or one key such as "
        '`{slug: "about"}`.',
        'return Posts.find(Page, {slug: "about"}) == null;',
    ),
    "a find by null": (
        "return Posts.find(Task, {meta: null}) == null;",
        "null",
        "WPHX7920: `Posts.find` is given no `meta`. Fix: Write an id, or one key such as "
        '`{meta: {due: ""}}`.',
        'return Posts.find(Task, {meta: {due: null}}) == null;',
    ),
    "a find by meta of a page": (
        'return Posts.findWithoutPermissionCheck(Page, {meta: {due: ""}}) == null;',
        '{due: ""}',
        "WPHX7986: `Posts.findWithoutPermissionCheck` of `Page` sets `meta`, but `Page` has no post meta. Fix: Remove "
        "`meta`.",
        'return Posts.findWithoutPermissionCheck(Page, {slug: ""}) == null;',
    ),
    "a find by an unknown field": (
        'return Posts.find(Task, {meta: {dew: ""}}) == null;',
        '""',
        "WPHX7984: `Posts.find` `meta` names `dew`, which the post type class `negative.content.Task` does not have. Fix: "
        "Rename `dew` to `due` or `estimate`, or remove it.",
        'return Posts.find(Task, {meta: {due: ""}}) == null;',
    ),
    "an unchecked list of any status": (
        "return Posts.listWithoutPermissionCheck(Task).length == 0;",
        "Posts.listWithoutPermissionCheck(Task)",
        "WPHX7062: `Posts.listWithoutPermissionCheck` is called without a `status`. Fix: Complete the call, such as "
        "`Posts.listWithoutPermissionCheck(Task, {status: Draft})`.",
        "return Posts.listWithoutPermissionCheck(Task, {status: Draft}).length == 0;",
    ),
    "an unchecked list of the status null": (
        "return Posts.listWithoutPermissionCheck(Task, {status: null, perPage: 5}).length == 0;",
        "Posts.listWithoutPermissionCheck(Task, {status: null, perPage: 5})",
        "WPHX7062: `Posts.listWithoutPermissionCheck` is called without a `status`. Fix: Complete the call, such as "
        "`Posts.listWithoutPermissionCheck(Task, {status: Draft})`.",
        "return Posts.listWithoutPermissionCheck(Task, {status: Private, perPage: 5}).length == 0;",
    ),
    # What `with` adds is a part of the type, so the compiler must read the list.
    "parts in a variable": (
        "final parts = [PostPart.Author]; return Posts.list(Task, {with: parts}).length == 0;",
        "parts",
        "WPHX7926: `Posts.list` `with` is `parts`, not an array literal. Fix: Write the list in the call, such as "
        "`with: [Author, FeaturedImage(Medium)]`.",
        "return Posts.list(Task, {with: [Author]}).length == 0;",
    ),
    "a misspelt part": (
        "return Posts.find(Task, 7, {with: [Autor]}) == null;",
        "Autor",
        "WPHX7927: `Posts.find` `with` lists `Autor`, which is no part of a post. Fix: Replace `Autor` with `Author`.",
        "return Posts.find(Task, 7, {with: [Author]}) == null;",
    ),
    "a part that a read does not have": (
        "return Posts.listWithTotal(Post, {with: [Author, Comments]}).total == 0;",
        "Comments",
        "WPHX7927: `Posts.listWithTotal` `with` lists `Comments`, which is no part of a post. Fix: Replace `Comments` with `Author`, "
        "`RenderedExcerpt` or `FeaturedImage(Medium)`.",
        "return Posts.listWithTotal(Post, {with: [Author, RenderedExcerpt]}).total == 0;",
    ),
    "an image without a size": (
        "return Posts.list(Post, {with: [FeaturedImage]}).length == 0;",
        "FeaturedImage",
        "WPHX7927: `Posts.list` `with` lists `FeaturedImage`, without one size. Fix: Replace `FeaturedImage` with "
        "`FeaturedImage(Medium)`, or another size.",
        "return Posts.list(Post, {with: [FeaturedImage(Medium)]}).length == 0;",
    ),
    "a part twice": (
        "return Posts.list(Job, {with: [FeaturedImage(Medium), FeaturedImage(Large)]}).length == 0;",
        "FeaturedImage(Large)",
        "WPHX7928: `Posts.list` `with` lists `FeaturedImage` twice. Fix: Remove one `FeaturedImage`.",
        "return Posts.list(Job, {with: [FeaturedImage(Medium)]}).length == 0;",
    ),
    "an image of a type without one": (
        "return Posts.find(Task, 7, {with: [FeaturedImage(Full)]}) == null;",
        "FeaturedImage(Full)",
        "WPHX7924: `Posts.find` asks for the featured image, but the post type `negative.content.Task` has none. Fix: Remove the "
        "featured image, or add `Thumbnail` to the `supports` of `PostTypes.of(Task)`.",
        "return Posts.find(Job, 7, {with: [FeaturedImage(Full)]}) == null;",
    ),
    "a part that was not asked for": (
        "for (task in Posts.list(Task, {with: [RenderedExcerpt]})) return task.author == null; return false;",
        "author",
        "{ title : String, status : wordpresshx.api.PostStatus, slug : String, renderedExcerpt : "
        "Null<wordpresshx.api.RenderedContent>, parentId : Int, modified : wordpresshx.api.PostDate, meta : negative.content.Task, "
        "menuOrder : Int, link : String, id : Int, date : wordpresshx.api.PostDate, authorId : Int } has no field author "
        "(Suggestion: authorId)",
        "for (task in Posts.list(Task, {with: [Author]})) return task.author == null; return false;",
    ),
    "an option of a find": (
        "return Posts.find(Task, 7, {status: Draft}) == null;",
        "Draft",
        "WPHX7007: `Posts.find` has no option `status`. Fix: Rename `status` to `with`, or remove it.",
        "return Posts.find(Task, 7, {with: []}) == null;",
    ),
    "a list below a post of a flat type": (
        "return Posts.list(Task, {parent: 7}).length == 0;",
        "7",
        "WPHX7923: `Posts.list` sets `parent`, but the post type `negative.content.Task` is not hierarchical. Fix: Remove `parent`; only a "
        "`Page` has one, and a post type with `hierarchical: true` in its `PostTypes.of`.",
        "return Posts.list(Job, {parent: 7}).length == 0;",
    ),
    # Every blog post is at the top, so `parent: 0` would say nothing.
    "a list of the blog posts at the top": (
        "return Posts.list(Post, {parent: 0}).length == 0;",
        "0",
        "WPHX7923: `Posts.list` sets `parent`, but the post type `Post` is not hierarchical. Fix: Remove `parent`; only a `Page` has one, "
        "and a post type with `hierarchical: true` in its `PostTypes.of`.",
        "return Posts.list(Page, {parent: 0}).length == 0;",
    ),
    # A null here would be no filter, and the list would hold the posts of everybody. A test before the call is enough.
    NULLABLE_AUTHOR: (
        "final query:{?author:Int} = {}; return Posts.list(Post, {author: query.author}).length == 0;",
        "query.author",
        'Null safety: Cannot pass nullable value to not-nullable argument "id" of function "givenId".',
        "final query:{?author:Int} = {}; if (query.author == null) return true; return Posts.list(Post, {author: query.author}).length == 0;",
    ),
    # The same for a post to leave out, and for the posts to read: WordPress takes an empty list of either for no filter.
    NULLABLE_EXCLUDE: (
        "final query:{?post:Int} = {}; return Posts.list(Post, {exclude: [query.post]}).length == 0;",
        "query.post",
        "Null safety: Cannot use nullable value of Null<Int> as an item in Array<Int>",
        "final query:{?post:Int} = {}; return Posts.list(Post, {exclude: [query.post ?? 0]}).length == 0;",
    ),
    NULLABLE_IDS: (
        "final query:{?ids:Array<Int>} = {}; return Posts.list(Post, {ids: query.ids}).length == 0;",
        "query.ids",
        'Null safety: Cannot pass nullable value to not-nullable argument "ids" of function "givenIds".',
        "final query:{?ids:Array<Int>} = {}; return Posts.list(Post, {ids: query.ids ?? []}).length == 0;",
    ),
    "an ID where a list of IDs belongs": (
        "return Posts.list(Task, {exclude: task.id}).length == 0;",
        "task.id",
        "Int should be Array<Int>",
        "return Posts.list(Task, {exclude: [task.id]}).length == 0;",
    ),
    "a direction of the IDs": (
        "return Posts.list(Task, {ids: [7, 3], order: Desc}).length == 0;",
        "Desc",
        "WPHX7930: `Posts.list` sets `order` for a list of `ids`, which keeps the order of the IDs. Fix: Remove `order`, or add what to sort by, "
        "such as `orderBy: Title`.",
        "return Posts.list(Task, {ids: [7, 3], orderBy: Title, order: Desc}).length == 0;",
    ),
    "a page of all": (
        "return Posts.listAll(Task, {perPage: 100}).length == 0;",
        "100",
        "WPHX7929: `Posts.listAll` sets `perPage`, but it gives every post. Fix: Remove `perPage`, or call `Posts.list` for one page.",
        "return Posts.list(Task, {perPage: 100}).length == 0;",
    ),
    "a page of all, unchecked": (
        "return Posts.listAllWithoutPermissionCheck(Task, {status: Draft, page: 2}).length == 0;",
        "2",
        "WPHX7929: `Posts.listAllWithoutPermissionCheck` sets `page`, but it gives every post. Fix: Remove `page`, or call "
        "`Posts.listWithoutPermissionCheck` for one page.",
        "return Posts.listWithoutPermissionCheck(Task, {status: Draft, page: 2}).length == 0;",
    ),
    "all without a check or a status": (
        "return Posts.listAllWithoutPermissionCheck(Task).length == 0;",
        "Posts.listAllWithoutPermissionCheck(Task)",
        "WPHX7062: `Posts.listAllWithoutPermissionCheck` is called without a `status`. Fix: Complete the call, such as "
        "`Posts.listAllWithoutPermissionCheck(Task, {status: Draft})`.",
        "return Posts.listAllWithoutPermissionCheck(Task, {status: [Draft, Pending]}).length == 0;",
    ),
    "the name that get_posts gives to IDs": (
        "return Posts.list(Task, {include: [7, 3]}).length == 0;",
        "[7, 3]",
        "WPHX7007: `Posts.list` has no option `include`. Fix: Rename `include` to `ids`, or remove it.",
        "return Posts.list(Task, {ids: [7, 3]}).length == 0;",
    ),
    "the name that WP_Query gives to IDs": (
        "return Posts.listAll(Task, {post__in: [7, 3]}).length == 0;",
        "[7, 3]",
        "WPHX7007: `Posts.listAll` has no option `post__in`. Fix: Rename `post__in` to `ids`, or remove it.",
        "return Posts.listAll(Task, {ids: [7, 3]}).length == 0;",
    ),
    "the name that WP_Query gives to posts left out": (
        "return Posts.list(Task, {post__not_in: [task.id]}).length == 0;",
        "[task.id]",
        "WPHX7007: `Posts.list` has no option `post__not_in`. Fix: Rename `post__not_in` to `exclude`, or remove it.",
        "return Posts.list(Task, {exclude: [task.id]}).length == 0;",
    ),
    "the name that WP_Query gives to a page's size": (
        "return Posts.list(Task, {posts_per_page: 5}).length == 0;",
        "5",
        "WPHX7007: `Posts.list` has no option `posts_per_page`. Fix: Rename `posts_per_page` to `perPage`, or remove it.",
        "return Posts.list(Task, {perPage: 5}).length == 0;",
    ),
    "a misspelt status in a list": (
        "return Posts.list(Task, {status: [Draft, Pendng]}).length == 0;",
        "Pendng",
        "Identifier 'Pendng' is not part of wordpresshx.api.PostStatus (Suggestion: Pending)",
        "return Posts.list(Task, {status: [Draft, Pending]}).length == 0;",
    ),
    "an edit link by an id": (
        'return Posts.editUrl(task.id) != "";',
        "task.id",
        "WPHX7993: `Posts.editUrl` post `task.id` has the type `Int`, not `PostOf<T>` or `Post`. Fix: Pass a "
        "`Post`, or a `PostOf` of one post type class, such as the post that `Posts.find(Task, id)` returned.",
        'return Posts.editUrl(task) != "";',
    ),
    "an edit link for an undeclared class": (
        'final tasks:Null<PostOf<Tasks>> = null; return Posts.editUrl(tasks) != "";',
        "tasks",
        "WPHX7980: `Posts.editUrl` post `tasks` names the class `negative.content.Tasks`, which `postTypes` of "
        "`WordPress.plugin` does not declare as a post type. Fix: Add `PostTypes.of(Tasks)` to `postTypes`, or "
        "name a post type class that it declares.",
        'final tasks:Null<PostOf<Task>> = null; return Posts.editUrl(tasks) != "";',
    ),
    "content by an id": (
        "return Posts.storedContent(task.id) == null;",
        "task.id",
        "WPHX7993: `Posts.storedContent` post `task.id` has the type `Int`, not `PostOf<T>` or `Post`. Fix: Pass a "
        "`Post`, or a `PostOf` of one post type class, such as the post that `Posts.find(Task, id)` returned.",
        "return Posts.storedContent(task) == null;",
    ),
    "a date without a time": (
        'return Posts.update(task, {date: "2027-01-05"}).match(Refused(_));',
        '"2027-01-05"',
        'WPHX7922: `Posts.update` `date` `"2027-01-05"` is a `String`, not a `PostDate`. Fix: Write '
        '`PostDate.site("2027-01-05T09:00")` for a date on the site\'s clock, or `PostDate.gmt("2027-01-05T09:00")` for one in UTC.',
        'return Posts.update(task, {date: PostDate.site("2027-01-05T09:00")}).match(Refused(_));',
    ),
    "a restore of a post": (
        "return Posts.restore(task).match(Refused(_));",
        "Posts.restore(task)",
        "WPHX7062: `Posts.restore` is called without an id. Fix: Complete the call, such as `Posts.restore(Task, id)`.",
        "return Posts.restore(Task, task.id).match(Refused(_));",
    ),
    "a post before the taxonomy": (
        "return wordpresshx.api.Terms.forPost(post, Category) == null;",
        "Category",
        "WPHX7991: `Terms.forPost` post `Category` is a taxonomy, which comes first. Fix: Pass a post that `Posts.find` or "
        "`Posts.list` returned, a `PostOf<T>` or a `Post`.",
        "return wordpresshx.api.Terms.forPost(Category, post) == null;",
    ),
    # Rendered content written back would replace the blocks with their HTML; stored text is not HTML to print.
    "rendered content written back": (
        "return Posts.update(task, {content: Posts.renderedContent(task)}).match(Refused(_));",
        "Posts.renderedContent(task)",
        "Null<wordpresshx.api.RenderedContent> should be Null<String>",
        "return Posts.update(task, {content: Posts.storedContent(task)}).match(Refused(_));",
    ),
    "stored content as rendered content": (
        "final content:Null<wordpresshx.api.RenderedContent> = Posts.storedContent(task); return content == null;",
        "final content:Null<wordpresshx.api.RenderedContent> = Posts.storedContent(task);",
        "Null<String> should be Null<wordpresshx.api.RenderedContent>",
        "final content:Null<wordpresshx.api.RenderedContent> = Posts.renderedContent(task); return content == null;",
    ),
    # The post that a hook passes holds raw text, and no meta.
    "the content of a passed post as rendered content": (
        "final content:Null<wordpresshx.api.RenderedContent> = passed.content; return content == null;",
        "final content:Null<wordpresshx.api.RenderedContent> = passed.content;",
        "String should be Null<wordpresshx.api.RenderedContent>",
        "final task = passed.as(Task); return task == null || Posts.renderedContent(task) == null;",
    ),
    "the content of a passed post as markup": (
        "final title:wordpress.hx.hxx.ServerMarkup = passed.title; return title == null;",
        "final title:wordpress.hx.hxx.ServerMarkup = passed.title;",
        "String should be wordpress.hx.hxx.ServerMarkup",
        "final title:String = passed.title; return title == '';",
    ),
    "the meta of a passed post": (
        "return passed.meta.due == '';",
        "meta",
        "wordpresshx.api.HookPost has no field meta",
        "final task = passed.as(Task); return task != null && task.meta.due == '';",
    ),
    "a passed post as nothing": (
        "return passed.as() == null;",
        "passed.as()",
        "WPHX7062: `as` of a `HookPost` is called without a post type. Fix: Complete the call, such as `post.as(Post)`.",
        "return passed.as(Post) == null;",
    ),
    "the type of a passed post by name": (
        "return passed.hasType('page');",
        "'page'",
        "WPHX7981: `HookPost.hasType` post type `'page'` names core's post type by string. Fix: Replace it with `Page`.",
        "return passed.hasType(Page);",
    ),
    "no meta field": (
        "return Posts.update(task, {meta: {}}).match(Refused(_));",
        "{}",
        "WPHX7995: `Posts.update` `meta` is given no field. Fix: Write the values as an object literal, such as "
        '`meta: {due: ""}`.',
        'return Posts.update(task, {meta: {due: ""}}).match(Refused(_));',
    ),
}


def check_updates(scratch: Path) -> int:
    """Each mistake of a write or a read stops at its text, and the statement that its message leads to compiles."""
    root = scratch / "updates"
    (root / "src/negative").mkdir(parents=True)
    path = root / "src/negative/Update.hx"
    line = UPDATE_SOURCE.split("CODE")[0].count("\n") + 1
    # The post type classes that the source names.
    shutil.copytree(FIXTURES / "src/negative/content", root / "src/negative/content")
    for name, (code, token, message, fixed) in UPDATE_CASES.items():
        defines = ["--macro", "wordpresshx.WordPress.requireNullSafety()"] if name in NULL_CASES else None
        path.write_text(UPDATE_SOURCE.replace("CODE", "\t\t" + code), encoding="utf-8")
        result = compile_fixture("negative.Update", scratch / "update.json", root=root, defines=defines)
        match = ERROR.match(result.stderr.splitlines()[0]) if result.returncode != 0 and result.stderr else None
        if match is None or int(match["line"]) != line or match["message"] != message:
            raise SystemExit(f"a write, {name}: expected line {line}: {message}\n{result.stderr}")
        covered = ("\t\t" + code)[int(match["start"]) - 1 : int(match["end"]) - 1]
        if covered != token:
            raise SystemExit(f"a write, {name}: the error covers {covered!r}, expected {token!r}")
        path.write_text(UPDATE_SOURCE.replace("CODE", "\t\t" + fixed), encoding="utf-8")
        result = compile_fixture("negative.Update", scratch / "update.json", root=root, defines=defines)
        if result.returncode != 0:
            raise SystemExit(f"a write, {name}: the fix does not compile:\n{result.stderr}")
    return len(UPDATE_CASES)


def check_codec_round_trip(scratch: Path) -> None:
    """Both targets of the plan codec must read and write every plan as the macro wrote it."""
    arguments = ["-cp", str(PACKAGE / "src"), *API_PATHS, "-cp", str(FIXTURES / "codec"), "-main", "PlanRoundTrip"]
    for name in POSITIVE_PLANS:
        arguments += ["-resource", f"{FIXTURES / 'expected' / (name + '-plan.json')}@expected/{name}"]
        arguments += ["-resource", f"{scratch / (name + '-plan.json')}@macro/{name}"]
    interpreted = subprocess.run(["haxe", *arguments, "--interp"], text=True, capture_output=True, check=False)
    script = scratch / "plan-round-trip.js"
    compiled = subprocess.run(["haxe", *arguments, "-js", str(script)], text=True, capture_output=True, check=False)
    if interpreted.returncode != 0 or compiled.returncode != 0:
        raise SystemExit(f"plan codec round trip failed to run:\n{interpreted.stderr}{compiled.stderr}")
    node = subprocess.run(["node", str(script)], text=True, capture_output=True, check=False)
    if node.returncode != 0 or node.stdout != interpreted.stdout:
        raise SystemExit(f"plan codec differs between Node and the Haxe interpreter:\n{node.stdout}{node.stderr}\n{interpreted.stdout}")
    written = dict(line.split("\t", 1) for line in interpreted.stdout.splitlines())
    for name in POSITIVE_PLANS:
        macro = (scratch / f"{name}-plan.json").read_text(encoding="utf-8")
        if not macro.endswith("\n") or "\n" in macro[:-1]:
            raise SystemExit(f"the macro must write the {name} plan as one line of JSON")
        for source in ("expected", "macro"):
            if written[f"{source}/{name}"] != macro[:-1]:
                raise SystemExit(f"plan codec does not write the {source} {name} plan as the macro wrote it:\n{written[f'{source}/{name}']}")


def check_core_contracts() -> None:
    """Every CoreHooks field passes a registration's checks; hand-picked rows and absences hold."""
    result = subprocess.run(
        ["haxe", *API_PATHS, "-cp", "src", "-main", "contracts.PrintCoreContracts", "--interp"],
        cwd=FIXTURES,
        text=True,
        capture_output=True,
        check=False,
    )
    if result.returncode != 0:
        raise SystemExit(f"a CoreHooks contract fails the checks of a registration:\n{result.stderr}")
    rows = result.stdout.splitlines()
    missing = [row for row in CORE_CONTRACT_ROWS if row not in rows]
    if missing:
        raise SystemExit("CoreHooks contracts differ from the hand-written rows:\n" + "\n".join(missing))
    reviewed = sorted(row for row in rows if row.endswith(" reviewed"))
    if reviewed != sorted(row for row in CORE_CONTRACT_ROWS if row.endswith(" reviewed")):
        raise SystemExit("CoreHooks aliases are not exactly the five reviewed hooks:\n" + "\n".join(reviewed))
    present = [row.split(" ")[1] for row in rows]
    unexpected = [hook for hook in CORE_ABSENT_HOOKS if hook in present]
    if unexpected:
        raise SystemExit(f"CoreHooks has fields for hooks that must have none: {unexpected}")


# Hand-written: fixture.redeclared.Site declares two core hooks with its own
# contracts. Each declaration compiles with one warning at the hook name, and
# the plan records the plugin's contracts.
REDECLARED_WARNINGS = [
    (
        7,
        '"add_term_relationship"',
        "Warning : WPHX7119: `CoreHooks.addTermRelationship` gives `add_term_relationship` the contract "
        "`(objectId:Int, ttId:Int, taxonomy:String) -> Void`, which this declaration replaces in the plugin. "
        "Fix: Use `CoreHooks.addTermRelationship` in place of this declaration if its contract fits the plugin.",
    ),
    (
        8,
        '"dashboard_secondary_items"',
        # The reason after the colon is the override's own, from scripts/wordpress-hooks/overrides.json.
        "Warning : WPHX7120: `dashboard_secondary_items` has no contract in `CoreHooks`: documented as string $items, but "
        "wp-admin/includes/dashboard.php line 1617 passes the integer 3. "
        "Fix: Check that this contract fits every call of `dashboard_secondary_items`.",
    ),
]
REDECLARED_CONTRACTS = [
    {"hook": "add_term_relationship", "kind": "action", "parameters": [{"name": "objectId", "type": "Int"}, {"name": "ttId", "type": "String"}]},
    {"hook": "dashboard_secondary_items", "kind": "filter", "parameters": [{"name": "items", "type": "Int"}]},
]


def check_redeclared(scratch: Path) -> None:
    """A plugin's own contract for a core hook compiles, warns at the declaration, and is the one the plan records."""
    plan = scratch / "redeclared-plan.json"
    result = compile_fixture("fixture.redeclared.Site", plan)
    if result.returncode != 0:
        raise SystemExit(f"fixture.redeclared.Site failed to compile:\n{result.stderr}")
    lines = [line for line in result.stderr.splitlines() if line.strip()]
    if len(lines) != len(REDECLARED_WARNINGS):
        raise SystemExit(f"fixture.redeclared.Site printed other diagnostics than the expected warnings:\n{result.stderr}")
    source = (FIXTURES / "src/fixture/redeclared/Site.hx").read_text(encoding="utf-8").splitlines()
    for line, (expected_line, token, message) in zip(lines, REDECLARED_WARNINGS):
        match = ERROR.match(line)
        if match is None or match["path"] != "src/fixture/redeclared/Site.hx" or int(match["line"]) != expected_line:
            raise SystemExit(f"redeclared warning is not at line {expected_line}:\n{line}")
        covered = source[expected_line - 1][int(match["start"]) - 1 : int(match["end"]) - 1]
        if covered != token or match["message"] != message:
            raise SystemExit(f"redeclared warning differs:\n  actual:   {covered} {match['message']}\n  expected: {token} {message}")
    contracts = json.loads(plan.read_text(encoding="utf-8"))["hookContracts"]
    if contracts != REDECLARED_CONTRACTS:
        raise SystemExit(f"redeclared plan records other contracts: {contracts}")


# An Editor.sidebar post type in quotes that is the plugin's own: a warning at the name, which
# suggests the class (the build goes on); another plugin's post type name gets none.
SIDEBAR_HINT_WARNINGS = [
    (
        15,
        '"hook_tracer_task"',
        'Warning : WPHX7611: `Editor.sidebar` `postTypes` entry `"hook_tracer_task"` names the post type of '
        "`fixture.sidebarhint.Task` by its name. Fix: Write the post type class `Task` in place of the name.",
    ),
]


def check_sidebar_hint(scratch: Path) -> None:
    """A sidebar that names the plugin's own post type in quotes compiles, with one positioned warning."""
    plan = scratch / "sidebarhint-plan.json"
    result = compile_fixture("fixture.sidebarhint.Site", plan)
    if result.returncode != 0:
        raise SystemExit(f"fixture.sidebarhint.Site failed to compile:\n{result.stderr}")
    lines = [line for line in result.stderr.splitlines() if line.strip()]
    source = (FIXTURES / "src/fixture/sidebarhint/Site.hx").read_text(encoding="utf-8").splitlines()
    if len(lines) != len(SIDEBAR_HINT_WARNINGS):
        raise SystemExit(f"fixture.sidebarhint.Site printed other diagnostics than the expected warning:\n{result.stderr}")
    for line, (expected_line, token, message) in zip(lines, SIDEBAR_HINT_WARNINGS):
        match = ERROR.match(line)
        if match is None or match["path"] != "src/fixture/sidebarhint/Site.hx" or int(match["line"]) != expected_line:
            raise SystemExit(f"sidebar hint warning is not at line {expected_line}:\n{line}")
        covered = source[expected_line - 1][int(match["start"]) - 1 : int(match["end"]) - 1]
        if covered != token or match["message"] != message:
            raise SystemExit(f"sidebar hint warning differs:\n  actual:   {covered} {match['message']}\n  expected: {token} {message}")


# A plugin of small modules, written to a scratch folder: `Sender` and `Labels` can declare one hook name,
# and `Reader` reads a post type that `Site` declares.
WARM_SITE = """package warm;

import wordpresshx.WordPress;

final class Site {{
\tpublic static final plugin = WordPress.plugin({{postTypes: [{post_types}]}});

\tstatic function main():Void {{
\t\t{calls}
\t}}
}}
"""
WARM_SENDER = """package warm;

import wordpresshx.WordPress;

final class Sender {{
\tpublic static final sent:ActionHook<(id:Int) -> Void> = Hook.declareAction("{name}");

\tpublic static function run():Void {{
\t\tsent.fire({id});
\t}}
}}
"""
WARM_LABELS = """package warm;

import wordpresshx.WordPress;

final class Labels {{
\tpublic static final label:FilterHook<(text:String) -> String> = Hook.declareFilter("{name}");

\tpublic static function run():String {{
\t\treturn label.apply("New");
\t}}
}}
"""
WARM_TASK = """package warm;

import wordpresshx.WordPress;

@:structInit
final class Task {
\t@:label("Due") public final due:String = "";
}
"""
WARM_READER = """package warm;

import wordpresshx.api.Posts;

final class Reader {
\tpublic static function run():Bool {
\t\treturn Posts.find(Task, 1) != null;
\t}
}
"""
WARM_TWICE = (
    "src/warm/Labels.hx:9: characters 10-15 : WPHX7110: `hook_tracer_sent` is declared twice, by `warm.Sender.sent` and "
    "`warm.Labels.label`; one hook has one contract. Fix: Use `warm.Sender.sent` instead of `warm.Labels.label`."
)
WARM_UNDECLARED = (
    "src/warm/Reader.hx:7: characters 21-25 : WPHX7980: `Posts.find` post type `Task` names the class `warm.Task`, which "
    "`postTypes` of `WordPress.plugin` does not declare as a post type. Fix: Add `PostTypes.of(Task)` to `postTypes`, or "
    "name `Post` or `Page`."
)


def warm_site(calls: str, post_types: str = "PostTypes.of(Task)") -> str:
    return WARM_SITE.format(calls=calls, post_types=post_types)


# (the edit, the files it writes, or None for one it deletes, and the error of the result, or "")
WARM_STEPS: list[tuple[str, dict[str, str | None], str]] = [
    (
        "one declaration",
        {
            "Site": warm_site("Sender.run();"),
            "Sender": WARM_SENDER.format(name="hook_tracer_sent", id=1),
            "Task": WARM_TASK,
            "Reader": WARM_READER,
        },
        "",
    ),
    (
        "a second declaration, in a new module",
        {"Site": warm_site("Sender.run(); Labels.run();"), "Labels": WARM_LABELS.format(name="hook_tracer_sent")},
        WARM_TWICE,
    ),
    ("the first module edited", {"Sender": WARM_SENDER.format(name="hook_tracer_sent", id=2)}, WARM_TWICE),
    ("the second declaration renamed", {"Labels": WARM_LABELS.format(name="hook_tracer_label")}, ""),
    ("the second named as the first again", {"Labels": WARM_LABELS.format(name="hook_tracer_sent")}, WARM_TWICE),
    ("the second module deleted", {"Site": warm_site("Sender.run(); Reader.run();"), "Labels": None}, ""),
    ("the post type of a read no longer declared", {"Site": warm_site("Sender.run(); Reader.run();", "")}, WARM_UNDECLARED),
    ("the post type declared again", {"Site": warm_site("Sender.run(); Reader.run();")}, ""),
]


def check_warm_declarations(scratch: Path) -> None:
    """After each edit of WARM_STEPS, one compile server and a compile without it give the same hand-written result."""
    project = scratch / "warm"
    source = project / "src/warm"
    source.mkdir(parents=True)
    # What makes wphx's typing compile the same on a server as without one (PluginMacroRuntime.compilerArguments).
    arguments = [*API_PATHS, "-cp", "src", "warm.Site", "-D", "wordpress-hx-project-id=hook-tracer",
                 "-D", "wordpress-hx-profile=wp70-release", "-D", "wordpress-hx-source-roots=src",
                 "-D", f"wordpress-hx-plan-output={scratch / 'warm-plan.json'}",
                 "--macro", "wordpresshx.WordPress.retypeProjectSources()", "--no-output"]  # fmt: skip
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        port = str(probe.getsockname()[1])
    # The Lix shim runs the server as its child, so the server gets a process group of its own, which is stopped as one.
    server = subprocess.Popen(
        ["haxe", "--wait", port], cwd=project, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True
    )
    try:
        for _ in range(300):
            # The shim prints a failure to connect as text and still exits with 0.
            answer = subprocess.run(["haxe", "--connect", port, "-version"], cwd=project, text=True, capture_output=True, check=False)
            if (answer.stdout + answer.stderr).strip() == "4.3.7":
                break
            time.sleep(0.1)
        else:
            raise SystemExit("the Haxe compile server did not answer")
        for name, files, expected in WARM_STEPS:
            for module, text in files.items():
                path = source / f"{module}.hx"
                path.unlink() if text is None else path.write_text(text, encoding="utf-8")
            for how, connect in (("on the compile server", ["--connect", port]), ("without a server", [])):
                result = subprocess.run(["haxe", *connect, *arguments], cwd=project, text=True, capture_output=True, check=False)
                printed = (result.stdout + result.stderr).strip()
                if printed != expected or (result.returncode == 0) != (expected == ""):
                    raise SystemExit(
                        f"{name}, {how}: exit {result.returncode}\n  actual:   {printed or 'no error'}\n  expected: {expected or 'no error'}"
                    )
    finally:
        os.killpg(server.pid, signal.SIGTERM)
        server.wait(timeout=30)


def check_contract_table() -> None:
    result = subprocess.run(
        ["haxe", *API_PATHS, "-cp", "src", "-main", "contracts.PrintContracts", "--interp"],
        cwd=FIXTURES,
        text=True,
        capture_output=True,
        check=False,
    )
    if result.returncode != 0 or result.stdout != CONTRACT_ROWS:
        raise SystemExit(f"reviewed hook contract table differs:\n{result.stdout}{result.stderr}")


ADAPTER_RUNNER = r"""<?php
declare(strict_types=1);

namespace Acme\Probe\Runtime {
    final class Settings
    {
    }

    // The copy of the values that the private runtime makes of a WP_Post.
    final class HookPosts
    {
        public static function passed(\WP_Post $post): object
        {
            return (object) array('id' => $post->ID, 'typeName' => $post->post_type);
        }
    }

    final class Site
    {
        /** @var list<string> */
        public static $calls = array();

        public static function onSave(int $postId, bool $update): void
        {
            self::$calls[] = 'onSave(' . $postId . ',' . ($update ? 'true' : 'false') . ')';
        }

        public static function shout(string $title): string
        {
            self::$calls[] = 'shout(' . $title . ')';
            return strtoupper($title);
        }

        public static function keepCount(int $count): int
        {
            self::$calls[] = 'keepCount(' . $count . ')';
            return $count;
        }

        public static function stamp(string $title, int $postId, Settings $settings): string
        {
            self::$calls[] = 'stamp(' . $title . ',' . $postId . ',' . get_class($settings) . ')';
            return $title . ' #' . $postId;
        }

        public static function noteSave(int $postId, bool $update): void
        {
            self::$calls[] = 'noteSave(' . $postId . ',' . ($update ? 'true' : 'false') . ')';
        }

        public static function restSaved(int $postId, bool $creating): void
        {
            self::$calls[] = 'restSaved(' . $postId . ',' . ($creating ? 'true' : 'false') . ')';
        }

        public static function firstRestSave(int $postId): void
        {
            self::$calls[] = 'firstRestSave(' . $postId . ')';
        }

        public static function keepSave(int $postId, bool $update): void
        {
            self::$calls[] = 'keepSave(' . $postId . ',' . ($update ? 'true' : 'false') . ')';
        }

        public static function afterSave(int $postId, bool $update): void
        {
            self::$calls[] = 'afterSave(' . $postId . ',' . ($update ? 'true' : 'false') . ')';
            if (100 <= $postId) {
                // Like a callback that saves the post, or another one: WordPress calls every callback of the action again.
                \Acme\Probe\PrivateBridge::afterSave($postId, new \WP_Post($postId, 'probe_task'), true);
                \Acme\Probe\PrivateBridge::afterSave(200, new \WP_Post(200, 'probe_task'), false);
                \Acme\Probe\PrivateBridge::keepPost($postId, new \WP_Post($postId, 'probe_task'));
            }
            if (101 === $postId) {
                throw new \RuntimeException('callback failed');
            }
        }

        public static function countAfterSave(): void
        {
            self::$calls[] = 'countAfterSave()';
        }

        public static function keepPost(int $post): void
        {
            self::$calls[] = 'keepPost(' . $post . ')';
        }

        public static function onStatus(string $newStatus, string $oldStatus, object $post): void
        {
            self::$calls[] = 'onStatus(' . $newStatus . ',' . $oldStatus . ',' . $post->typeName . ' ' . $post->id . ')';
        }

        public static function labelPost(string $label, object $post, Settings $settings): string
        {
            self::$calls[] = 'labelPost(' . $label . ',' . $post->typeName . ' ' . $post->id . ')';
            return $label . ' of ' . $post->id;
        }
    }
}

namespace {
    // WordPress's post object, with the public ID and post type that other code can set to anything.
    final class WP_Post
    {
        public $ID;

        public $post_type;

        public function __construct($id, $post_type = 'post')
        {
            $this->ID = $id;
            $this->post_type = $post_type;
        }
    }

    $wrong = array();

    $reenter = false;
    $throwing = false;
    $nested = array();

    function _doing_it_wrong(string $function, string $message, string $version): void
    {
        global $wrong, $reenter, $throwing, $nested;
        $wrong[] = $function;
        if ($reenter) {
            // Like a doing_it_wrong_run listener that fires the same filter
            // with a wrong value: the report must not repeat.
            $nested[] = \Acme\Probe\PrivateBridge::shout(42);
        }
        if ($throwing) {
            // Like an error handler that turns the WP_DEBUG notice into an exception.
            throw new \RuntimeException('report failed');
        }
    }

    require $argv[1];
    require $argv[2];
    $results = array(
        'actionMatch' => \Acme\Probe\PrivateBridge::onSave(7, true),
        // WordPress core passes many int IDs as numeric strings.
        'actionNumericString' => \Acme\Probe\PrivateBridge::onSave('7', true),
        'actionMismatch' => \Acme\Probe\PrivateBridge::onSave('7'),
        // A PHP int outside Haxe's 32-bit Int range is not an Int.
        'actionOutOfRange' => \Acme\Probe\PrivateBridge::onSave(4294967301, true),
        // A Bool is never converted.
        'actionTextBool' => \Acme\Probe\PrivateBridge::onSave(7, '1'),
        'actionIntBool' => \Acme\Probe\PrivateBridge::onSave(7, 1),
        'filterMatch' => \Acme\Probe\PrivateBridge::shout('seed'),
        'filterMismatch' => \Acme\Probe\PrivateBridge::shout(null),
        // Nor is an int converted to a String.
        'filterIntForString' => \Acme\Probe\PrivateBridge::shout(5),
        // The Int argument is converted; the settings object after it is not.
        'filterWithSettings' => \Acme\Probe\PrivateBridge::stamp('Title', '12'),
        // save_post_<type> passes the post ID, the WP_Post and the update flag; the WP_Post is no
        // callback's, and its adapter does not look at it.
        'savedWithPost' => \Acme\Probe\PrivateBridge::noteSave(7, new \WP_Post(7), false),
        'savedNumericString' => \Acme\Probe\PrivateBridge::noteSave('7', null, true),
        'savedTextFlag' => \Acme\Probe\PrivateBridge::noteSave(7, new \WP_Post(7), 'yes'),
        'savedWithoutFlag' => \Acme\Probe\PrivateBridge::noteSave(7, new \WP_Post(7)),
        // rest_after_insert_<type> passes the WP_Post, the request and the creating flag; the callback
        // takes the WP_Post's ID when it is an int from 1 to 2147483647.
        'restSaved' => \Acme\Probe\PrivateBridge::restSaved(new \WP_Post(9), new \stdClass(), true),
        'restSavedPlainObject' => \Acme\Probe\PrivateBridge::restSaved((object) array('ID' => 9), null, true),
        // A WP_Post built from a database row holds its ID as a string; WordPress's get_post() casts it.
        'restSavedStringId' => \Acme\Probe\PrivateBridge::restSaved(new \WP_Post('9'), null, false),
        'restSavedZeroId' => \Acme\Probe\PrivateBridge::restSaved(new \WP_Post(0), null, false),
        'restSavedWideId' => \Acme\Probe\PrivateBridge::restSaved(new \WP_Post(2147483648), null, false),
        'restSavedPostIdOnly' => \Acme\Probe\PrivateBridge::firstRestSave(new \WP_Post(11)),
        'restSavedIdForPost' => \Acme\Probe\PrivateBridge::firstRestSave(11),
        // The skipped argument's name moves aside for the callback's own unused2.
        'savedFlagNamedAsSkipped' => \Acme\Probe\PrivateBridge::keepSave(5, new \WP_Post(5), true),
        // wp_after_insert_post passes the post ID, the WP_Post and the update flag for a save of any
        // post type: the adapter runs the callback for a post of its type, skips one of another type
        // without a report (a revision too), and reports values of other types.
        'afterSave' => \Acme\Probe\PrivateBridge::afterSave(7, new \WP_Post(7, 'probe_task'), true),
        'afterSaveNumericString' => \Acme\Probe\PrivateBridge::afterSave('7', new \WP_Post(7, 'probe_task'), false),
        'afterSaveOtherType' => \Acme\Probe\PrivateBridge::afterSave(8, new \WP_Post(8, 'post'), true),
        'afterSaveRevision' => \Acme\Probe\PrivateBridge::afterSave(9, new \WP_Post(9, 'revision'), false),
        'afterSavePlainObject' => \Acme\Probe\PrivateBridge::afterSave(7, (object) array('ID' => 7, 'post_type' => 'probe_task'), true),
        'afterSaveTextFlag' => \Acme\Probe\PrivateBridge::afterSave(7, new \WP_Post(7, 'probe_task'), 'yes'),
        'afterSaveIdOnly' => \Acme\Probe\PrivateBridge::afterSave(7),
        // A callback that takes nothing still gets its adapter the WP_Post, to check its type.
        'countAfterSave' => \Acme\Probe\PrivateBridge::countAfterSave(3, new \WP_Post(3, 'post')),
        'countAfterSaveOtherType' => \Acme\Probe\PrivateBridge::countAfterSave(4, new \WP_Post(4, 'probe_task')),
        'countAfterSaveWithoutPost' => \Acme\Probe\PrivateBridge::countAfterSave(3),
        // The adapter's WP_Post moves aside for the callback's own post.
        'afterSaveParameterNamedPost' => \Acme\Probe\PrivateBridge::keepPost(5, new \WP_Post(5, 'probe_task')),
        // transition_post_status passes the two statuses and the WP_Post, whose copy the callback takes.
        'post' => \Acme\Probe\PrivateBridge::onStatus('publish', 'draft', new \WP_Post(6, 'page')),
        'postLargestId' => \Acme\Probe\PrivateBridge::onStatus('publish', 'draft', new \WP_Post(2147483647)),
        'postPlainObject' => \Acme\Probe\PrivateBridge::onStatus('publish', 'draft', (object) array('ID' => 6, 'post_type' => 'page')),
        'postIdForPost' => \Acme\Probe\PrivateBridge::onStatus('publish', 'draft', 6),
        // As an Int argument, the ID may be the text that a database row holds.
        'postStringId' => \Acme\Probe\PrivateBridge::onStatus('publish', 'draft', new \WP_Post('6')),
        'postZeroId' => \Acme\Probe\PrivateBridge::onStatus('publish', 'draft', new \WP_Post(0)),
        'postWideId' => \Acme\Probe\PrivateBridge::onStatus('publish', 'draft', new \WP_Post(2147483648)),
        'postMissing' => \Acme\Probe\PrivateBridge::onStatus('publish', 'draft'),
        // A filter keeps its value when the post after it is none.
        'filterWithPost' => \Acme\Probe\PrivateBridge::labelPost('Label', new \WP_Post(8)),
        'filterWithNullPost' => \Acme\Probe\PrivateBridge::labelPost('Label', null),
    );
    // A callback does not run for the saves that it makes, while another callback does; afterwards, also after a
    // throw, it runs again.
    $results['afterSaveSaves'] = \Acme\Probe\PrivateBridge::afterSave(100, new \WP_Post(100, 'probe_task'), false);
    try {
        $results['afterSaveThrew'] = \Acme\Probe\PrivateBridge::afterSave(101, new \WP_Post(101, 'probe_task'), false);
    } catch (\RuntimeException $error) {
        $results['afterSaveThrew'] = $error->getMessage();
    }
    $results['afterSaveAfterThrow'] = \Acme\Probe\PrivateBridge::afterSave(12, new \WP_Post(12, 'probe_task'), true);
    $reenter = true;
    $results['filterReportedInsideReport'] = \Acme\Probe\PrivateBridge::shout(null);
    $reenter = false;
    // The guard is reset after the report, so the next mismatch reports again.
    $results['actionAfterNestedReport'] = \Acme\Probe\PrivateBridge::onSave(1, 'no');
    $throwing = true;
    try {
        $results['filterReportThrew'] = \Acme\Probe\PrivateBridge::shout(null);
    } catch (\RuntimeException $error) {
        $results['filterReportThrew'] = get_class($error);
    }
    $throwing = false;
    // The throw cleared the guard, so the next mismatch still reports.
    $results['filterAfterThrow'] = \Acme\Probe\PrivateBridge::shout(false);
    $observed = array('calls' => \Acme\Probe\Runtime\Site::$calls, 'results' => $results, 'wrong' => $wrong, 'nested' => $nested);

    // Each edge value through the Int filter: its PHP type and JSON value
    // after the filter, and how many _doing_it_wrong reports it caused.
    $edges = array(
        'decimal' => '5',
        'zero' => '0',
        'negative' => '-7',
        'int32Max' => '2147483647',
        'int32Min' => '-2147483648',
        'int' => 5,
        'leadingZeros' => '007',
        'negativeZero' => '-0',
        'plusSign' => '+5',
        'leadingSpace' => ' 5',
        'trailingNewline' => "5\n",
        'exponent' => '1e3',
        'decimalPoint' => '5.0',
        'empty' => '',
        'hexadecimal' => '0x1A',
        'aboveInt32' => '2147483648',
        'belowInt32' => '-2147483649',
        'int64Max' => '9223372036854775807',
        'aboveInt64' => '9223372036854775808',
        'fullWidthDigit' => "\u{FF15}",
        'float' => 5.0,
        'bool' => true,
        'false' => false,
        'null' => null,
        'array' => array('5'),
        'object' => new \stdClass(),
    );
    \Acme\Probe\Runtime\Site::$calls = array();
    $observed['edges'] = array();
    $observed['recorderAccepts'] = array();
    foreach ($edges as $label => $value) {
        $reports = count($wrong);
        $filtered = \Acme\Probe\PrivateBridge::keepCount($value);
        $observed['edges'][$label] = array(gettype($filtered) . ' ' . json_encode($filtered), count($wrong) - $reports);
        // The type recorder's copy of the rule, on the same value.
        $observed['recorderAccepts'][$label] = wordpresshx_type_recorder_matches('Int', $value);
    }
    $observed['edgeCalls'] = \Acme\Probe\Runtime\Site::$calls;
    // No conversion for the other types in the recorder either.
    $observed['recorderOther'] = array(
        wordpresshx_type_recorder_matches('Bool', true),
        wordpresshx_type_recorder_matches('Bool', '1'),
        wordpresshx_type_recorder_matches('String', '5'),
        wordpresshx_type_recorder_matches('String', 5),
        wordpresshx_type_recorder_matches('HookPost', new \WP_Post(6)),
        wordpresshx_type_recorder_matches('HookPost', new \WP_Post('6')),
        wordpresshx_type_recorder_matches('HookPost', new \WP_Post(0)),
        wordpresshx_type_recorder_matches('HookPost', new \WP_Post(2147483648)),
        wordpresshx_type_recorder_matches('HookPost', (object) array('ID' => 6)),
    );
    echo json_encode($observed), "\n";
}
"""

# Hand-written: matching calls reach the typed methods and report nothing; each
# mismatched call, including an int outside -2147483648..2147483647, reports
# once and never reaches its typed method. An Int argument may also be the
# canonical decimal string of an int, which reaches the method as that int;
# a Bool or a String is never converted. A mismatched call made while the
# class reports another one (from inside _doing_it_wrong) returns its value
# unchanged without a second report, and the next mismatch reports again,
# also after a _doing_it_wrong that throws. A callback of a save action is
# not called for a save that comes while it runs.
ADAPTER_BEHAVIOR = {
    "calls": [
        "onSave(7,true)",
        "onSave(7,true)",
        "shout(seed)",
        "stamp(Title,12,Acme\\Probe\\Runtime\\Settings)",
        "noteSave(7,false)",
        "noteSave(7,true)",
        "restSaved(9,true)",
        "firstRestSave(11)",
        "keepSave(5,true)",
        "afterSave(7,true)",
        "afterSave(7,false)",
        "countAfterSave()",
        "keepPost(5)",
        "onStatus(publish,draft,page 6)",
        "onStatus(publish,draft,post 2147483647)",
        "onStatus(publish,draft,post 6)",
        "labelPost(Label,post 8)",
        "afterSave(100,false)",
        "keepPost(100)",
        "afterSave(101,false)",
        "keepPost(101)",
        "afterSave(12,true)",
    ],
    "results": {
        "actionMatch": None,
        "actionNumericString": None,
        "actionMismatch": None,
        "actionOutOfRange": None,
        "actionTextBool": None,
        "actionIntBool": None,
        "filterMatch": "SEED",
        "filterMismatch": None,
        "filterIntForString": 5,
        "filterWithSettings": "Title #12",
        "savedWithPost": None,
        "savedNumericString": None,
        "savedTextFlag": None,
        "savedWithoutFlag": None,
        "restSaved": None,
        "restSavedPlainObject": None,
        "restSavedStringId": None,
        "restSavedZeroId": None,
        "restSavedWideId": None,
        "restSavedPostIdOnly": None,
        "restSavedIdForPost": None,
        "savedFlagNamedAsSkipped": None,
        "afterSave": None,
        "afterSaveNumericString": None,
        "afterSaveOtherType": None,
        "afterSaveRevision": None,
        "afterSavePlainObject": None,
        "afterSaveTextFlag": None,
        "afterSaveIdOnly": None,
        "countAfterSave": None,
        "countAfterSaveOtherType": None,
        "countAfterSaveWithoutPost": None,
        "afterSaveParameterNamedPost": None,
        "post": None,
        "postLargestId": None,
        "postPlainObject": None,
        "postIdForPost": None,
        "postStringId": None,
        "postZeroId": None,
        "postWideId": None,
        "postMissing": None,
        "filterWithPost": "Label of 8",
        "filterWithNullPost": "Label",
        "afterSaveSaves": None,
        "afterSaveThrew": "callback failed",
        "afterSaveAfterThrow": None,
        "filterReportedInsideReport": None,
        "actionAfterNestedReport": None,
        "filterReportThrew": "RuntimeException",
        "filterAfterThrow": False,
    },
    "wrong": [
        "Acme\\Probe\\PrivateBridge::onSave",
        "Acme\\Probe\\PrivateBridge::onSave",
        "Acme\\Probe\\PrivateBridge::onSave",
        "Acme\\Probe\\PrivateBridge::onSave",
        "Acme\\Probe\\PrivateBridge::shout",
        "Acme\\Probe\\PrivateBridge::shout",
        # A text flag and a missing one; a plain object, a string ID, ID 0, an ID beyond Haxe's Int, and an int for the WP_Post.
        "Acme\\Probe\\PrivateBridge::noteSave",
        "Acme\\Probe\\PrivateBridge::noteSave",
        "Acme\\Probe\\PrivateBridge::restSaved",
        "Acme\\Probe\\PrivateBridge::restSaved",
        "Acme\\Probe\\PrivateBridge::restSaved",
        "Acme\\Probe\\PrivateBridge::restSaved",
        "Acme\\Probe\\PrivateBridge::firstRestSave",
        # A plain object for the WP_Post, a text flag, a missing WP_Post and flag, and a missing WP_Post; a
        # WP_Post of another type is no mismatch.
        "Acme\\Probe\\PrivateBridge::afterSave",
        "Acme\\Probe\\PrivateBridge::afterSave",
        "Acme\\Probe\\PrivateBridge::afterSave",
        "Acme\\Probe\\PrivateBridge::countAfterSave",
        # A plain object, an int, ID 0, an ID beyond Haxe's Int and nothing for a WP_Post that the callback takes.
        "Acme\\Probe\\PrivateBridge::onStatus",
        "Acme\\Probe\\PrivateBridge::onStatus",
        "Acme\\Probe\\PrivateBridge::onStatus",
        "Acme\\Probe\\PrivateBridge::onStatus",
        "Acme\\Probe\\PrivateBridge::onStatus",
        "Acme\\Probe\\PrivateBridge::labelPost",
        "Acme\\Probe\\PrivateBridge::shout",
        "Acme\\Probe\\PrivateBridge::onSave",
        "Acme\\Probe\\PrivateBridge::shout",
        "Acme\\Probe\\PrivateBridge::shout",
    ],
    "nested": [42],
    # Hand-written: an int, or a string that PHP's (string) (int) gives back
    # unchanged (no sign but a leading '-', no leading zero, no space, no
    # exponent or point, ASCII digits only), within the 32-bit range, leaves
    # the Int filter as an int without a report. Every other value is
    # returned unchanged, with one report.
    "edges": {
        "decimal": ["integer 5", 0],
        "zero": ["integer 0", 0],
        "negative": ["integer -7", 0],
        "int32Max": ["integer 2147483647", 0],
        "int32Min": ["integer -2147483648", 0],
        "int": ["integer 5", 0],
        "leadingZeros": ['string "007"', 1],
        "negativeZero": ['string "-0"', 1],
        "plusSign": ['string "+5"', 1],
        "leadingSpace": ['string " 5"', 1],
        "trailingNewline": ['string "5\\n"', 1],
        "exponent": ['string "1e3"', 1],
        "decimalPoint": ['string "5.0"', 1],
        "empty": ['string ""', 1],
        "hexadecimal": ['string "0x1A"', 1],
        "aboveInt32": ['string "2147483648"', 1],
        "belowInt32": ['string "-2147483649"', 1],
        "int64Max": ['string "9223372036854775807"', 1],
        "aboveInt64": ['string "9223372036854775808"', 1],
        "fullWidthDigit": ['string "\\uff15"', 1],
        # json_encode() writes the float 5.0 as 5 without JSON_PRESERVE_ZERO_FRACTION.
        "float": ["double 5", 1],
        "bool": ["boolean true", 1],
        "false": ["boolean false", 1],
        "null": ["NULL null", 1],
        # The type checks come before (int), so neither reaches it, and
        # PHP's notice or warning for an object converted to int never appears.
        "array": ['array ["5"]', 1],
        "object": ["object {}", 1],
    },
    "edgeCalls": ["keepCount(5)", "keepCount(0)", "keepCount(-7)", "keepCount(2147483647)", "keepCount(-2147483648)", "keepCount(5)"],
    "recorderOther": [True, False, True, False, True, True, False, False, False],
}
# The recorder accepts exactly the edge values that leave the filter without
# a report, from the hand-written outcomes above.
ADAPTER_BEHAVIOR["recorderAccepts"] = {label: reports == 0 for label, (_, reports) in ADAPTER_BEHAVIOR["edges"].items()}


def php_images() -> list[str]:
    images = json.loads((REPOSITORY / "docker/images.lock.json").read_text(encoding="utf-8"))["images"]
    return [images["php74Floor"]["reference"], images["php84Cli"]["reference"]]


def check_adapter_shapes(scratch: Path) -> None:
    printed = subprocess.run(
        [
            "haxe",
            "-cp",
            str(PACKAGE / "src"),
            *API_PATHS,
            "-cp",
            str(REPOSITORY / "compiler/reflaxe.php/src"),
            "-cp",
            str(REPOSITORY / "compiler/wordpress/src"),
            "-cp",
            str(REPOSITORY / "packages/hxx/src"),
            "-cp",
            str(PACKAGE / "test/hook-adapter/src"),
            "-main",
            "hookadapter.PrintAdapters",
            "--interp",
        ],
        text=True,
        capture_output=True,
        check=False,
    )
    expected = (PACKAGE / "test/hook-adapter/expected/PrivateBridge.php.txt").read_text(encoding="utf-8")
    if printed.returncode != 0 or printed.stdout != expected:
        raise SystemExit(f"generated hook adapters differ from the hand-written PHP:\n{printed.stdout}{printed.stderr}")
    adapters = scratch / "hook-adapters"
    adapters.mkdir()
    (adapters / "PrivateBridge.php").write_text(printed.stdout, encoding="utf-8")
    (adapters / "run-adapters.php").write_text(ADAPTER_RUNNER, encoding="utf-8")
    (adapters / "type-matches.php").write_bytes((REPOSITORY / "scripts/wordpress-hooks/type-matches.php").read_bytes())
    check_php_runs(adapters, ["run-adapters.php", "PrivateBridge.php", "type-matches.php"], ADAPTER_BEHAVIOR, "generated hook adapters")


def check_php_runs(directory: Path, files: list[str], expected: dict[str, object], subject: str) -> None:
    """Run PHP on `files` in `directory` (the runner, then its arguments) on the host and in each pinned image.

    Each run must exit 0, write the expected JSON, and write nothing to
    stderr, where every PHP notice, warning, or error goes.
    """
    php = ["php", "-d", "error_reporting=-1", "-d", "display_errors=stderr"]
    runs = [("host php", [*php, *(str(directory / name) for name in files)])]
    for image in php_images():
        # docker run writes its own pull progress to stderr when the image is
        # not cached yet. Pull it here and refuse to pull below, so the run's
        # stderr holds only what PHP wrote.
        if subprocess.run(["docker", "image", "inspect", image], capture_output=True, check=False).returncode != 0:
            subprocess.run(["bash", str(PACKAGE.parents[1] / "scripts/ci/fetch.sh"), "docker", "pull", "--quiet", image], stdout=subprocess.DEVNULL, check=True)
        runs.append(
            (
                image,
                [
                    "docker", "run", "--rm", "--network", "none", "--pull", "never",
                    "--mount", f"type=bind,src={directory},dst=/work,readonly",
                    image, *php, *(f"/work/{name}" for name in files),
                ],
            )
        )  # fmt: skip
    for label, command in runs:
        executed = subprocess.run(command, text=True, capture_output=True, check=False)
        try:
            observed = json.loads(executed.stdout)
        except json.JSONDecodeError:
            observed = None
        if executed.returncode != 0 or executed.stderr or observed != expected:
            differing = sorted(key for key in expected if observed is None or observed.get(key) != expected[key])
            raise SystemExit(
                f"{label}: {subject} behaved unexpectedly\n"
                f"exit code: {executed.returncode}\n"
                f"differing keys: {differing if observed is not None else 'stdout is not JSON'}\n"
                f"stderr:\n{executed.stderr}\n"
                f"stdout:\n{executed.stdout}"
            )


REST_ADAPTER_RUNNER = r"""<?php
declare(strict_types=1);

namespace {
    // Like WordPress 7.0 for a GET request, get_param() prefers the query
    // string to the matched path; get_url_params() returns only the path.
    // A request with a body has the raw body and its content type.
    class WP_REST_Request
    {
        /** @var array<string, mixed> */
        private $url;
        /** @var array<string, mixed> */
        private $query;
        /** @var string|null */
        private $body;
        /** @var string */
        private $contentType;

        /**
         * @param array<string, mixed> $url
         * @param array<string, mixed> $query
         */
        public function __construct(array $url, array $query = array(), ?string $body = null, string $contentType = '')
        {
            $this->url = $url;
            $this->query = $query;
            $this->body = $body;
            $this->contentType = $contentType;
        }

        public function is_json_content_type(): bool
        {
            return 'application/json' === $this->contentType;
        }

        /** @return string|null */
        public function get_body()
        {
            return $this->body;
        }

        /** @return mixed */
        public function get_param(string $key)
        {
            return $this->query[$key] ?? $this->url[$key] ?? null;
        }

        /** @return array<string, mixed> */
        public function get_url_params(): array
        {
            return $this->url;
        }

        /** @return array<string, mixed> */
        public function get_query_params(): array
        {
            return $this->query;
        }

        // Like WordPress: the JSON body decoded to arrays, or null; a form body's fields.
        /** @return mixed */
        public function get_json_params()
        {
            return $this->is_json_content_type() && null !== $this->body ? json_decode($this->body, true) : null;
        }

        /** @return array<string, mixed> */
        public function get_body_params(): array
        {
            $params = array();
            if ('application/x-www-form-urlencoded' === $this->contentType && null !== $this->body) {
                parse_str($this->body, $params);
            }
            return $params;
        }
    }

    class WP_REST_Response
    {
        /** @var mixed */
        public $data;
        /** @var int */
        public $status;

        /** @param mixed $data */
        public function __construct($data = null, int $status = 200)
        {
            $this->data = $data;
            $this->status = $status;
        }
    }

    class WP_Error
    {
        /** @var string */
        public $code;
        /** @var string */
        public $message;
        /** @var mixed */
        public $data;

        /** @param mixed $data */
        public function __construct(string $code = '', string $message = '', $data = '')
        {
            $this->code = $code;
            $this->message = $message;
            $this->data = $data;
        }
    }

    /** @var list<string> */
    $checked = array();

    function wp_is_valid_utf8(string $bytes): bool
    {
        return preg_match('//u', $bytes) === 1;
    }

    function current_user_can(string $capability): bool
    {
        global $checked;
        $checked[] = $capability;
        return $capability === 'edit_posts';
    }
}

namespace Acme\Probe\Runtime {
    // Like the private runtime's Haxe Array: the items are in the public $arr list.
    final class Array_hx
    {
        /** @var list<mixed> */
        public $arr;

        /** @param list<mixed> $arr */
        public function __construct(array $arr)
        {
            $this->arr = $arr;
        }

        /** @param list<mixed> $arr */
        public static function wrap(array $arr): self
        {
            return new self($arr);
        }
    }

    // Like the private runtime's anonymous structure: one property per field.
    final class HxAnon extends \stdClass
    {
        /** @param array<string, mixed> $fields */
        public function __construct(array $fields)
        {
            foreach ($fields as $name => $value) {
                $this->{$name} = $value;
            }
        }
    }

    /**
     * A runtime value as the Haxe code sees it: a record as its fields and an
     * Array as its items, each under the name of its runtime class.
     *
     * @param mixed $value
     * @return mixed
     */
    function seen($value)
    {
        if ($value instanceof HxAnon) {
            return array('HxAnon' => array_map(__NAMESPACE__ . '\\seen', get_object_vars($value)));
        }
        if ($value instanceof Array_hx) {
            return array('Array_hx' => array_map(__NAMESPACE__ . '\\seen', $value->arr));
        }
        return $value;
    }

    final class Notes
    {
        /** @var list<string> */
        public static $calls = array();
        /** @var mixed */
        public static $next;

        /** @return mixed */
        public static function show($id)
        {
            self::$calls[] = 'show(' . var_export($id, true) . ')';
            return self::$next;
        }

        /** @return object */
        public static function status()
        {
            self::$calls[] = 'status()';
            return (object) array('ok' => true);
        }

        /** @return object */
        public static function greet($name)
        {
            self::$calls[] = 'greet(' . var_export($name, true) . ')';
            return (object) array('message' => 'Hello, ' . $name . '!');
        }

        /** @return mixed */
        public static function find($id)
        {
            self::$calls[] = 'find(' . var_export($id, true) . ')';
            return self::$next;
        }

        /** @return mixed */
        public static function recent()
        {
            self::$calls[] = 'recent()';
            return self::$next;
        }

        /** @return mixed */
        public static function summary()
        {
            self::$calls[] = 'summary()';
            return self::$next;
        }

        /** @return mixed */
        public static function palette()
        {
            self::$calls[] = 'palette()';
            return self::$next;
        }

        /** @return object */
        public static function create($body)
        {
            self::$calls[] = 'create(' . json_encode(seen($body)) . ')';
            return (object) array('id' => 1);
        }

        /** @return object */
        public static function move($id, $body)
        {
            self::$calls[] = 'move(' . var_export($id, true) . ', ' . json_encode(seen($body)) . ')';
            return (object) array('id' => $id);
        }

        /** @return object */
        public static function filter($query)
        {
            self::$calls[] = 'filter(' . json_encode(seen($query)) . ')';
            return (object) array('id' => 1);
        }

        /** @return object */
        public static function purge($id, $query)
        {
            self::$calls[] = 'purge(' . var_export($id, true) . ', ' . json_encode(seen($query)) . ')';
            return (object) array('id' => $id);
        }

        /** @return object */
        public static function edit($id, $query, $body)
        {
            self::$calls[] = 'edit(' . var_export($id, true) . ', ' . json_encode(seen($query)) . ', ' . json_encode(seen($body)) . ')';
            return (object) array('id' => $id);
        }
    }
}

namespace {
    require $argv[1];

    $describe = static function ($value): array {
        if ($value instanceof \WP_REST_Response) {
            return array('response' => $value->status, 'data' => $value->data);
        }
        if ($value instanceof \WP_Error) {
            return array('error' => $value->code, 'data' => $value->data);
        }
        return array('unexpected' => gettype($value));
    };
    $results = array();
    \Acme\Probe\Runtime\Notes::$next = (object) array('id' => 7, 'title' => 'Note 7', 'done' => false, 'secret' => 'not declared');
    $results['record'] = $describe(\Acme\Probe\PrivateBridge::show(new \WP_REST_Request(array('id' => 7), array('id' => 99))));
    $results['textId'] = $describe(\Acme\Probe\PrivateBridge::show(new \WP_REST_Request(array('id' => '7'))));
    // Another plugin can change the request; a PHP int outside Haxe's 32-bit Int range is not an Int.
    $results['wideId'] = $describe(\Acme\Probe\PrivateBridge::show(new \WP_REST_Request(array('id' => 4294967301))));
    \Acme\Probe\Runtime\Notes::$next = null;
    $results['nullRecord'] = $describe(\Acme\Probe\PrivateBridge::show(new \WP_REST_Request(array('id' => 8))));
    \Acme\Probe\Runtime\Notes::$next = (object) array('id' => 9, 'title' => 9, 'done' => true);
    $results['wrongField'] = $describe(\Acme\Probe\PrivateBridge::show(new \WP_REST_Request(array('id' => 9))));
    \Acme\Probe\Runtime\Notes::$next = (object) array('id' => 4294967301, 'title' => 'Wide', 'done' => false);
    $results['wideField'] = $describe(\Acme\Probe\PrivateBridge::show(new \WP_REST_Request(array('id' => 10))));
    $results['noParameters'] = $describe(\Acme\Probe\PrivateBridge::status(new \WP_REST_Request(array())));
    $results['pathString'] = $describe(\Acme\Probe\PrivateBridge::greet(new \WP_REST_Request(array('name' => 'ada'), array('name' => 'mallory'))));
    $results['invalidUtf8'] = $describe(\Acme\Probe\PrivateBridge::greet(new \WP_REST_Request(array('name' => "\xFF"))));
    // A handler that returns Null<Record>: null is 404, a record is 200, a wrong record is still 500.
    \Acme\Probe\Runtime\Notes::$next = null;
    $results['foundNull'] = $describe(\Acme\Probe\PrivateBridge::find(new \WP_REST_Request(array('id' => 11))));
    \Acme\Probe\Runtime\Notes::$next = (object) array('id' => 12, 'title' => 'Note 12');
    $results['foundRecord'] = $describe(\Acme\Probe\PrivateBridge::find(new \WP_REST_Request(array('id' => 12))));
    \Acme\Probe\Runtime\Notes::$next = (object) array('id' => 13, 'title' => false);
    $results['foundWrongField'] = $describe(\Acme\Probe\PrivateBridge::find(new \WP_REST_Request(array('id' => 13))));
    $results['foundTextId'] = $describe(\Acme\Probe\PrivateBridge::find(new \WP_REST_Request(array('id' => '14'))));
    // Array<{id:Int, tags:Array<String>}>: each item and each tag is checked; undeclared fields are dropped.
    $list = static function (array $items): \Acme\Probe\Runtime\Array_hx {
        return new \Acme\Probe\Runtime\Array_hx($items);
    };
    \Acme\Probe\Runtime\Notes::$next = $list(array(
        (object) array('id' => 1, 'tags' => $list(array('soup', 'quick')), 'secret' => 'not declared'),
        (object) array('id' => 2, 'tags' => $list(array())),
    ));
    $results['recentRecords'] = $describe(\Acme\Probe\PrivateBridge::recent(new \WP_REST_Request(array())));
    \Acme\Probe\Runtime\Notes::$next = $list(array());
    $results['recentEmpty'] = $describe(\Acme\Probe\PrivateBridge::recent(new \WP_REST_Request(array())));
    // The handler's own Array result is read through haxe_items too: null or a PHP array answers 500.
    \Acme\Probe\Runtime\Notes::$next = null;
    $results['recentNull'] = $describe(\Acme\Probe\PrivateBridge::recent(new \WP_REST_Request(array())));
    \Acme\Probe\Runtime\Notes::$next = array((object) array('id' => 1, 'tags' => $list(array())));
    $results['recentPhpArray'] = $describe(\Acme\Probe\PrivateBridge::recent(new \WP_REST_Request(array())));
    \Acme\Probe\Runtime\Notes::$next = $list(array((object) array('id' => 3, 'tags' => $list(array(5)))));
    $results['recentWrongTag'] = $describe(\Acme\Probe\PrivateBridge::recent(new \WP_REST_Request(array())));
    \Acme\Probe\Runtime\Notes::$next = $list(array((object) array('id' => 4294967301, 'tags' => $list(array()))));
    $results['recentWideId'] = $describe(\Acme\Probe\PrivateBridge::recent(new \WP_REST_Request(array())));
    \Acme\Probe\Runtime\Notes::$next = $list(array((object) array('id' => 5, 'tags' => array('soup'))));
    $results['recentTagsNotHaxe'] = $describe(\Acme\Probe\PrivateBridge::recent(new \WP_REST_Request(array())));
    // {site:String, author:{name:String, posts:Int}, counts:Array<Int>}.
    \Acme\Probe\Runtime\Notes::$next = (object) array(
        'site' => 'Kitchen',
        'author' => (object) array('name' => 'Ada', 'posts' => 3, 'secret' => 'not declared'),
        'counts' => $list(array(1, 2)),
    );
    $results['summaryRecord'] = $describe(\Acme\Probe\PrivateBridge::summary(new \WP_REST_Request(array())));
    \Acme\Probe\Runtime\Notes::$next = (object) array('site' => 'Kitchen', 'author' => null, 'counts' => $list(array()));
    $results['summaryNoAuthor'] = $describe(\Acme\Probe\PrivateBridge::summary(new \WP_REST_Request(array())));
    \Acme\Probe\Runtime\Notes::$next = (object) array('site' => 'Kitchen', 'author' => (object) array('name' => 'Ada', 'posts' => 3), 'counts' => null);
    $results['summaryNoCounts'] = $describe(\Acme\Probe\PrivateBridge::summary(new \WP_REST_Request(array())));
    \Acme\Probe\Runtime\Notes::$next = (object) array(
        'site' => 'Kitchen',
        'author' => (object) array('name' => 'Ada', 'posts' => 3),
        'counts' => $list(array('1')),
    );
    $results['summaryTextCount'] = $describe(\Acme\Probe\PrivateBridge::summary(new \WP_REST_Request(array())));
    // {shade:Shade, ranks:Array<Rank>, owner:{name:String, rank:Rank}}: Shade's constants are
    // 'light', 'dark' and "o'clock", Rank's -1 and 2. Each case changes one value of $palette.
    $palette = static function (array $changes) use ($list): object {
        $values = array_merge(array('shade' => 'dark', 'ranks' => array(-1, 2), 'rank' => 2), $changes);
        return (object) array(
            'shade' => $values['shade'],
            'ranks' => $list($values['ranks']),
            'owner' => (object) array('name' => 'Ada', 'rank' => $values['rank']),
        );
    };
    $paletteCases = array(
        'paletteRecord' => array(),
        'paletteQuoted' => array('shade' => "o'clock"),
        'paletteNoRanks' => array('ranks' => array()),
        'paletteOtherShade' => array('shade' => 'purple'),
        'paletteShadeCase' => array('shade' => 'Dark'),
        // Loose comparison would admit these: in PHP 7.4, 0 == 'dark' and true == 'dark'.
        'paletteShadeZero' => array('shade' => 0),
        'paletteShadeTrue' => array('shade' => true),
        'paletteShadeNull' => array('shade' => null),
        'paletteOtherRank' => array('ranks' => array(-1, 3)),
        'paletteRankText' => array('ranks' => array('2')),
        'paletteRankFloat' => array('ranks' => array(2.0)),
        'paletteRankTrue' => array('ranks' => array(true)),
        'paletteOwnerRank' => array('rank' => 0),
        'paletteOwnerRankText' => array('rank' => '-1'),
    );
    foreach ($paletteCases as $label => $changes) {
        \Acme\Probe\Runtime\Notes::$next = $palette($changes);
        $results[$label] = $describe(\Acme\Probe\PrivateBridge::palette(new \WP_REST_Request(array())));
    }
    // A JSON body: the raw body with its content type. Each create case
    // changes one field of a body that matches.
    $bodyError = static function ($value) use ($describe): array {
        return $value instanceof \WP_Error ? array('error' => $value->code, 'message' => $value->message, 'data' => $value->data) : $describe($value);
    };
    $json = static function (string $body): \WP_REST_Request {
        return new \WP_REST_Request(array(), array(), $body, 'application/json');
    };
    $note = array(
        'title' => 'Soup',
        'tags' => array('quick', 'warm'),
        'shade' => 'dark',
        'owner' => array('name' => 'Ada', 'rank' => -1),
        'labels' => array(array('text' => 'lunch')),
    );
    $createCases = array(
        'createBody' => $note,
        'createNullOptionals' => array_merge($note, array('note' => null, 'labels' => null)),
        'createNote' => array_merge($note, array('note' => 'Salt last', 'labels' => array())),
        'createUnknownField' => array_merge($note, array('colour' => 'red', 'size' => 2)),
        'createTitleNumber' => array_merge($note, array('title' => 5)),
        'createTitleNull' => array_merge($note, array('title' => null)),
        'createNoteNumber' => array_merge($note, array('note' => 5)),
        'createTagsObject' => array_merge($note, array('tags' => array('first' => 'quick'))),
        'createTagNumber' => array_merge($note, array('tags' => array('quick', 5))),
        'createShadeOther' => array_merge($note, array('shade' => 'purple')),
        'createShadeCase' => array_merge($note, array('shade' => 'Dark')),
        'createOwnerExtra' => array_merge($note, array('owner' => array('name' => 'Ada', 'rank' => -1, 'admin' => true))),
        'createOwnerNoRank' => array_merge($note, array('owner' => array('name' => 'Ada'))),
        'createOwnerRankText' => array_merge($note, array('owner' => array('name' => 'Ada', 'rank' => '2'))),
        'createOwnerList' => array_merge($note, array('owner' => array('Ada', -1))),
        'createLabelWithoutText' => array_merge($note, array('labels' => array(array('name' => 'lunch')))),
        'createLabelsText' => array_merge($note, array('labels' => 'lunch')),
    );
    foreach ($createCases as $label => $body) {
        $results[$label] = $bodyError(\Acme\Probe\PrivateBridge::create($json((string) json_encode($body))));
    }
    // JSON that json_encode does not write from these PHP values: a number with a fraction.
    $results['createRankFraction'] = $bodyError(\Acme\Probe\PrivateBridge::create($json(
        '{"title":"Soup","tags":[],"shade":"dark","owner":{"name":"Ada","rank":2.0}}'
    )));
    // A JSON object is not an Array, and a JSON array is not a record, though PHP would decode
    // {} and {"0":"a"} to the same lists as [] and ["a"].
    $results['createTagsNumbered'] = $bodyError(\Acme\Probe\PrivateBridge::create($json(
        '{"title":"Soup","tags":{"0":"quick","1":"warm"},"shade":"dark","owner":{"name":"Ada","rank":-1}}'
    )));
    $results['createTagsEmptyObject'] = $bodyError(\Acme\Probe\PrivateBridge::create($json(
        '{"title":"Soup","tags":{},"shade":"dark","owner":{"name":"Ada","rank":-1}}'
    )));
    $results['createOwnerEmptyList'] = $bodyError(\Acme\Probe\PrivateBridge::create($json(
        '{"title":"Soup","tags":[],"shade":"dark","owner":[]}'
    )));
    $results['createJsonArray'] = $bodyError(\Acme\Probe\PrivateBridge::create($json('["title"]')));
    $results['createMissing'] = $bodyError(\Acme\Probe\PrivateBridge::create($json('{"tags":[],"shade":"dark"}')));
    $results['createEmptyObject'] = $bodyError(\Acme\Probe\PrivateBridge::create($json('{}')));
    $results['createJsonText'] = $bodyError(\Acme\Probe\PrivateBridge::create($json('"Soup"')));
    $results['createJsonNull'] = $bodyError(\Acme\Probe\PrivateBridge::create($json('null')));
    $results['createEmptyBody'] = $bodyError(\Acme\Probe\PrivateBridge::create($json('')));
    $results['createNoBody'] = $bodyError(\Acme\Probe\PrivateBridge::create(new \WP_REST_Request(array(), array(), null, 'application/json')));
    // A form or a text body is not JSON, whatever it holds.
    $results['createFormBody'] = $bodyError(\Acme\Probe\PrivateBridge::create(new \WP_REST_Request(
        array(),
        array(),
        'title=Soup&shade=dark',
        'application/x-www-form-urlencoded'
    )));
    $results['createTextBody'] = $bodyError(\Acme\Probe\PrivateBridge::create(new \WP_REST_Request(
        array(),
        array(),
        (string) json_encode($note),
        'text/plain'
    )));
    // A body whose fields are all optional, after a path value.
    $results['moveEmpty'] = $bodyError(\Acme\Probe\PrivateBridge::move(new \WP_REST_Request(array('id' => 5), array(), '{}', 'application/json')));
    $results['moveFields'] = $bodyError(\Acme\Probe\PrivateBridge::move(new \WP_REST_Request(
        array('id' => 6),
        array(),
        '{"shelf":"Top","position":-2147483648,"done":false}',
        'application/json'
    )));
    $results['moveNulls'] = $bodyError(\Acme\Probe\PrivateBridge::move(new \WP_REST_Request(
        array('id' => 7),
        array(),
        '{"shelf":null,"position":null,"done":null}',
        'application/json'
    )));
    $results['moveEmptyList'] = $bodyError(\Acme\Probe\PrivateBridge::move(new \WP_REST_Request(array('id' => 11), array(), '[]', 'application/json')));
    // An Array of Arrays: each level is a JSON array, each item an Int.
    $results['moveGrid'] = $bodyError(\Acme\Probe\PrivateBridge::move(new \WP_REST_Request(
        array('id' => 12),
        array(),
        '{"grid":[[1,2],[]]}',
        'application/json'
    )));
    $results['moveGridFlat'] = $bodyError(\Acme\Probe\PrivateBridge::move(new \WP_REST_Request(array('id' => 13), array(), '{"grid":[1]}', 'application/json')));
    $results['moveGridObject'] = $bodyError(\Acme\Probe\PrivateBridge::move(new \WP_REST_Request(
        array('id' => 14),
        array(),
        '{"grid":{"0":[1]}}',
        'application/json'
    )));
    $results['moveWidePosition'] = $bodyError(\Acme\Probe\PrivateBridge::move(new \WP_REST_Request(
        array('id' => 8),
        array(),
        '{"position":2147483648}',
        'application/json'
    )));
    $results['moveDoneText'] = $bodyError(\Acme\Probe\PrivateBridge::move(new \WP_REST_Request(array('id' => 9), array(), '{"done":"true"}', 'application/json')));
    $results['moveTextId'] = $bodyError(\Acme\Probe\PrivateBridge::move(new \WP_REST_Request(array('id' => '10'), array(), '{}', 'application/json')));
    // Query values as WordPress hands them over after its args schema has
    // converted them: ints and bools, not the query string's text. Each
    // filter case changes one value of a query that matches.
    $search = array('text' => 'soup', 'level' => 2, 'page' => 3, 'done' => false, 'shade' => 'light', 'open' => false, 'scope' => 'mine', 'limit' => 10);
    $filterCases = array(
        'filterAll' => $search,
        'filterDefaults' => array('text' => 'soup', 'level' => -1),
        // Names the route does not declare, such as the ones WordPress reads itself, are not read.
        'filterOthers' => array('text' => 'soup', 'level' => -1, 'rest_route' => '/probe/v1/filter', '_fields' => 'id', 'colour' => 'red'),
        // A null value is a value left out, as for WordPress's own required check.
        'filterNulls' => array_merge($search, array('done' => null, 'limit' => null, 'page' => null)),
        'filterMissing' => array(),
        'filterMissingLevel' => array('text' => 'soup'),
        'filterNullText' => array_merge($search, array('text' => null)),
        'filterTextNumber' => array_merge($search, array('text' => 5)),
        'filterTextList' => array_merge($search, array('text' => array('soup'))),
        'filterTextBytes' => array_merge($search, array('text' => "\xff")),
        'filterLevelText' => array_merge($search, array('level' => '2')),
        'filterLevelOther' => array_merge($search, array('level' => 1)),
        'filterPageText' => array_merge($search, array('page' => '3')),
        'filterPageWide' => array_merge($search, array('page' => 2147483648)),
        'filterDoneText' => array_merge($search, array('done' => 'true')),
        'filterShadeCase' => array_merge($search, array('shade' => 'Dark')),
        'filterOpenNumber' => array_merge($search, array('open' => 1)),
        'filterScopeNumber' => array_merge($search, array('scope' => 7)),
        'filterLimitFloat' => array_merge($search, array('limit' => 10.0)),
    );
    foreach ($filterCases as $label => $query) {
        $results[$label] = $bodyError(\Acme\Probe\PrivateBridge::filter(new \WP_REST_Request(array(), $query)));
    }
    // A query value sent in a JSON or form body: WordPress checks it against the
    // query value's schema, and the handler, which takes no body, would not read it.
    $results['filterTextInJson'] = $bodyError(\Acme\Probe\PrivateBridge::filter(new \WP_REST_Request(array(), $search, '{"text":"soup","colour":"red"}', 'application/json')));
    $results['purgeForceInJson'] = $bodyError(\Acme\Probe\PrivateBridge::purge(new \WP_REST_Request(array('id' => 13), array(), '{"force":true}', 'application/json')));
    $results['purgeForceInForm'] = $bodyError(\Acme\Probe\PrivateBridge::purge(new \WP_REST_Request(array('id' => 14), array(), 'force=1', 'application/x-www-form-urlencoded')));
    // Other names in a body, and a JSON body that is not an object, are not query values.
    $results['purgeOtherJson'] = $bodyError(\Acme\Probe\PrivateBridge::purge(new \WP_REST_Request(array('id' => 15), array('force' => true), '{"forced":1}', 'application/json')));
    $results['purgeJsonText'] = $bodyError(\Acme\Probe\PrivateBridge::purge(new \WP_REST_Request(array('id' => 16), array(), '"force"', 'application/json')));
    // DELETE /notes/{id}?force=true, and without force.
    $results['purgeForce'] = $bodyError(\Acme\Probe\PrivateBridge::purge(new \WP_REST_Request(array('id' => 5), array('force' => true))));
    $results['purgeDefault'] = $bodyError(\Acme\Probe\PrivateBridge::purge(new \WP_REST_Request(array('id' => 6), array())));
    $results['purgeForceText'] = $bodyError(\Acme\Probe\PrivateBridge::purge(new \WP_REST_Request(array('id' => 7), array('force' => 'true'))));
    $results['purgeTextId'] = $bodyError(\Acme\Probe\PrivateBridge::purge(new \WP_REST_Request(array('id' => '8'), array('force' => true))));
    // A path value, the query values and the body: the query is checked before the body.
    $results['editAll'] = $bodyError(\Acme\Probe\PrivateBridge::edit(new \WP_REST_Request(array('id' => 9), array('notify' => true), '{"title":"Soup"}', 'application/json')));
    $results['editNoNotify'] = $bodyError(\Acme\Probe\PrivateBridge::edit(new \WP_REST_Request(array('id' => 10), array(), '{"title":"Stew"}', 'application/json')));
    $results['editNotifyText'] = $bodyError(\Acme\Probe\PrivateBridge::edit(new \WP_REST_Request(array('id' => 11), array('notify' => 'yes'), '{}', 'application/json')));
    $results['editNoTitle'] = $bodyError(\Acme\Probe\PrivateBridge::edit(new \WP_REST_Request(array('id' => 12), array('notify' => false), '{}', 'application/json')));
    $results['permission'] = \Acme\Probe\PrivateBridge::can_edit_posts(new \WP_REST_Request(array()));
    echo json_encode(array('calls' => \Acme\Probe\Runtime\Notes::$calls, 'checked' => $checked, 'results' => $results)), "\n";
}
"""

# Hand-written: an exact record becomes the response with only its declared
# fields; each parameter comes from the matched path even when the query string
# has the same name; a path value of another type or invalid UTF-8 answers 400
# without calling Haxe (an int outside -2147483648..2147483647 is another type);
# a result that is null or has a wrongly typed field, including such an int,
# answers 500. A handler that returns Null<Record> answers 404 for null, and
# 200 or 500 for a record as the others do. Arrays and nested records are
# rebuilt as PHP lists and arrays with only their declared fields; an item, a
# nested field, or a list that is not the runtime's Array_hx (a PHP array or
# null), at the top or nested, answers 500. An enum abstract's value passes
# only when it is one of the constants, compared strictly: another string, a
# different case, an int, a bool, null, or a numeric string or float for an
# Int constant answers 500, in a field, an array item, or a nested record.
#
# A JSON body reaches Haxe as the runtime's values, a record as HxAnon with
# exactly its declared fields in declaration order and an Array as Array_hx
# (an Array of Arrays as Array_hx of Array_hx), and an optional field that is
# missing or null as null. Anything but a JSON object with a JSON content
# type, a JSON array included, answers 400 rest_invalid_json, before any
# field is read. A JSON object is never an Array, also {} and {"0":...}, and
# a JSON array is never a record, also []. Undeclared fields answer rest_invalid_param that names them
# all, and missing required fields rest_missing_callback_param that names
# them all, in declaration order. A field of another type at any depth
# answers rest_invalid_param that names the field of the body: a present
# null for a required field, a number for a string, an object for a list, a
# list for a record, a string for a list, an extra or missing field of a
# nested record, a value outside an enum's constants, a numeric string or
# a number with a fraction for an Int, and an int beyond 32 bits. Haxe is
# not called for any of them, nor for a path value of another type after a
# body that matches.
CREATED = 'create({"HxAnon":{"title":"Soup","note":%s,"tags":{"Array_hx":["quick","warm"]},"shade":"dark","owner":{"HxAnon":{"name":"Ada","rank":-1}},"labels":%s}})'


def body_refused(code: str, message: str) -> dict[str, object]:
    return {"error": code, "message": message, "data": {"status": 400}}


def invalid_field(field: str) -> dict[str, object]:
    return body_refused("rest_invalid_param", "Invalid parameter(s): " + field)


NOT_AN_OBJECT = body_refused("rest_invalid_json", "The request body is not a JSON object.")

# Query values reach Haxe as one record, HxAnon, with exactly the declared
# fields in declaration order: the value sent, the default for a defaulted
# field left out or null, and null for an optional field left out or null.
# Other names in the query string are not read. A required value left out
# or null answers rest_missing_callback_param that names every one, in
# declaration order. A value that WordPress's args schema did not convert,
# such as the text '2' for an Int or 'true' for a Bool, or another type,
# answers rest_invalid_param that names it: a number or a list for a String,
# a String that is not valid UTF-8, an Int outside an enum's constants or the
# 32-bit range, a float for an Int, and an int for a Bool. Haxe is not called
# for any of them; the query values are checked before the body and the path.
# A handler without a body refuses a JSON or form body that holds a declared
# query name, which WordPress checks against the query value's schema and
# which the handler would never read; other names in a body are not read.
def query_missing(*names: str) -> dict[str, object]:
    return {
        "error": "rest_missing_callback_param",
        "message": "Missing parameter(s): " + ", ".join(names),
        "data": {"status": 400, "params": list(names)},
    }


def in_body(*names: str) -> dict[str, object]:
    return body_refused("rest_invalid_param", "Query value(s) sent in the request body: " + ", ".join(names) + ". Send them in the query string.")


FILTERED = 'filter({"HxAnon":{"text":%s,"level":%s,"page":%s,"done":%s,"shade":%s,"open":%s,"scope":%s,"limit":%s}})'

REST_ADAPTER_BEHAVIOR = {
    "calls": [
        "show(7)",
        "show(8)",
        "show(9)",
        "show(10)",
        "status()",
        "greet('ada')",
        "find(11)",
        "find(12)",
        "find(13)",
        *(["recent()"] * 7),
        *(["summary()"] * 4),
        *(["palette()"] * 14),
        CREATED % ("null", '{"Array_hx":[{"HxAnon":{"text":"lunch"}}]}'),
        CREATED % ("null", "null"),
        CREATED % ('"Salt last"', '{"Array_hx":[]}'),
        'move(5, {"HxAnon":{"shelf":null,"position":null,"done":null,"grid":null}})',
        'move(6, {"HxAnon":{"shelf":"Top","position":-2147483648,"done":false,"grid":null}})',
        'move(7, {"HxAnon":{"shelf":null,"position":null,"done":null,"grid":null}})',
        'move(12, {"HxAnon":{"shelf":null,"position":null,"done":null,"grid":{"Array_hx":[{"Array_hx":[1,2]},{"Array_hx":[]}]}}})',
        FILTERED % ('"soup"', 2, 3, "false", '"light"', "false", '"mine"', 10),
        FILTERED % ('"soup"', -1, 1, "null", '"dark"', "true", '"o\'clock"', "null"),
        FILTERED % ('"soup"', -1, 1, "null", '"dark"', "true", '"o\'clock"', "null"),
        FILTERED % ('"soup"', 2, 1, "null", '"light"', "false", '"mine"', "null"),
        'purge(15, {"HxAnon":{"force":true}})',
        'purge(16, {"HxAnon":{"force":false}})',
        'purge(5, {"HxAnon":{"force":true}})',
        'purge(6, {"HxAnon":{"force":false}})',
        'edit(9, {"HxAnon":{"notify":true}}, {"HxAnon":{"title":"Soup"}})',
        'edit(10, {"HxAnon":{"notify":null}}, {"HxAnon":{"title":"Stew"}})',
    ],
    "checked": ["edit_posts"],
    "results": {
        "record": {"response": 200, "data": {"id": 7, "title": "Note 7", "done": False}},
        "textId": {"error": "rest_invalid_param", "data": {"status": 400}},
        "wideId": {"error": "rest_invalid_param", "data": {"status": 400}},
        "nullRecord": {"error": "wordpresshx_invalid_response", "data": {"status": 500}},
        "wrongField": {"error": "wordpresshx_invalid_response", "data": {"status": 500}},
        "wideField": {"error": "wordpresshx_invalid_response", "data": {"status": 500}},
        "noParameters": {"response": 200, "data": {"ok": True}},
        "pathString": {"response": 200, "data": {"message": "Hello, ada!"}},
        "invalidUtf8": {"error": "rest_invalid_param", "data": {"status": 400}},
        "foundNull": {"error": "wordpresshx_not_found", "data": {"status": 404}},
        "foundRecord": {"response": 200, "data": {"id": 12, "title": "Note 12"}},
        "foundWrongField": {"error": "wordpresshx_invalid_response", "data": {"status": 500}},
        "foundTextId": {"error": "rest_invalid_param", "data": {"status": 400}},
        "recentRecords": {"response": 200, "data": [{"id": 1, "tags": ["soup", "quick"]}, {"id": 2, "tags": []}]},
        "recentEmpty": {"response": 200, "data": []},
        "recentNull": {"error": "wordpresshx_invalid_response", "data": {"status": 500}},
        "recentPhpArray": {"error": "wordpresshx_invalid_response", "data": {"status": 500}},
        "recentWrongTag": {"error": "wordpresshx_invalid_response", "data": {"status": 500}},
        "recentWideId": {"error": "wordpresshx_invalid_response", "data": {"status": 500}},
        "recentTagsNotHaxe": {"error": "wordpresshx_invalid_response", "data": {"status": 500}},
        "summaryRecord": {"response": 200, "data": {"site": "Kitchen", "author": {"name": "Ada", "posts": 3}, "counts": [1, 2]}},
        "summaryNoAuthor": {"error": "wordpresshx_invalid_response", "data": {"status": 500}},
        "summaryNoCounts": {"error": "wordpresshx_invalid_response", "data": {"status": 500}},
        "summaryTextCount": {"error": "wordpresshx_invalid_response", "data": {"status": 500}},
        "paletteRecord": {"response": 200, "data": {"shade": "dark", "ranks": [-1, 2], "owner": {"name": "Ada", "rank": 2}}},
        "paletteQuoted": {"response": 200, "data": {"shade": "o'clock", "ranks": [-1, 2], "owner": {"name": "Ada", "rank": 2}}},
        "paletteNoRanks": {"response": 200, "data": {"shade": "dark", "ranks": [], "owner": {"name": "Ada", "rank": 2}}},
        "paletteOtherShade": {"error": "wordpresshx_invalid_response", "data": {"status": 500}},
        "paletteShadeCase": {"error": "wordpresshx_invalid_response", "data": {"status": 500}},
        "paletteShadeZero": {"error": "wordpresshx_invalid_response", "data": {"status": 500}},
        "paletteShadeTrue": {"error": "wordpresshx_invalid_response", "data": {"status": 500}},
        "paletteShadeNull": {"error": "wordpresshx_invalid_response", "data": {"status": 500}},
        "paletteOtherRank": {"error": "wordpresshx_invalid_response", "data": {"status": 500}},
        "paletteRankText": {"error": "wordpresshx_invalid_response", "data": {"status": 500}},
        "paletteRankFloat": {"error": "wordpresshx_invalid_response", "data": {"status": 500}},
        "paletteRankTrue": {"error": "wordpresshx_invalid_response", "data": {"status": 500}},
        "paletteOwnerRank": {"error": "wordpresshx_invalid_response", "data": {"status": 500}},
        "paletteOwnerRankText": {"error": "wordpresshx_invalid_response", "data": {"status": 500}},
        "createBody": {"response": 200, "data": {"id": 1}},
        "createNullOptionals": {"response": 200, "data": {"id": 1}},
        "createNote": {"response": 200, "data": {"id": 1}},
        "createUnknownField": invalid_field("colour, size"),
        "createTitleNumber": invalid_field("title"),
        "createTitleNull": invalid_field("title"),
        "createNoteNumber": invalid_field("note"),
        "createTagsObject": invalid_field("tags"),
        "createTagNumber": invalid_field("tags"),
        "createShadeOther": invalid_field("shade"),
        "createShadeCase": invalid_field("shade"),
        "createOwnerExtra": invalid_field("owner"),
        "createOwnerNoRank": invalid_field("owner"),
        "createOwnerRankText": invalid_field("owner"),
        "createOwnerList": invalid_field("owner"),
        "createLabelWithoutText": invalid_field("labels"),
        "createLabelsText": invalid_field("labels"),
        "createRankFraction": invalid_field("owner"),
        "createTagsNumbered": invalid_field("tags"),
        "createTagsEmptyObject": invalid_field("tags"),
        "createOwnerEmptyList": invalid_field("owner"),
        "createJsonArray": NOT_AN_OBJECT,
        "createMissing": body_refused("rest_missing_callback_param", "Missing parameter(s): title, owner"),
        "createEmptyObject": body_refused("rest_missing_callback_param", "Missing parameter(s): title, tags, shade, owner"),
        "createJsonText": NOT_AN_OBJECT,
        "createJsonNull": NOT_AN_OBJECT,
        "createEmptyBody": NOT_AN_OBJECT,
        "createNoBody": NOT_AN_OBJECT,
        "createFormBody": NOT_AN_OBJECT,
        "createTextBody": NOT_AN_OBJECT,
        "moveEmpty": {"response": 200, "data": {"id": 5}},
        "moveFields": {"response": 200, "data": {"id": 6}},
        "moveNulls": {"response": 200, "data": {"id": 7}},
        "moveEmptyList": NOT_AN_OBJECT,
        "moveGrid": {"response": 200, "data": {"id": 12}},
        "moveGridFlat": invalid_field("grid"),
        "moveGridObject": invalid_field("grid"),
        "moveWidePosition": invalid_field("position"),
        "moveDoneText": invalid_field("done"),
        "moveTextId": {"error": "rest_invalid_param", "message": "Invalid parameter(s): id", "data": {"status": 400}},
        "filterAll": {"response": 200, "data": {"id": 1}},
        "filterDefaults": {"response": 200, "data": {"id": 1}},
        "filterOthers": {"response": 200, "data": {"id": 1}},
        "filterNulls": {"response": 200, "data": {"id": 1}},
        "filterMissing": query_missing("text", "level"),
        "filterMissingLevel": query_missing("level"),
        "filterNullText": query_missing("text"),
        "filterTextNumber": invalid_field("text"),
        "filterTextList": invalid_field("text"),
        "filterTextBytes": invalid_field("text"),
        "filterLevelText": invalid_field("level"),
        "filterLevelOther": invalid_field("level"),
        "filterPageText": invalid_field("page"),
        "filterPageWide": invalid_field("page"),
        "filterDoneText": invalid_field("done"),
        "filterShadeCase": invalid_field("shade"),
        "filterOpenNumber": invalid_field("open"),
        "filterScopeNumber": invalid_field("scope"),
        "filterLimitFloat": invalid_field("limit"),
        "filterTextInJson": in_body("text"),
        "purgeForceInJson": in_body("force"),
        "purgeForceInForm": in_body("force"),
        "purgeOtherJson": {"response": 200, "data": {"id": 15}},
        "purgeJsonText": {"response": 200, "data": {"id": 16}},
        "purgeForce": {"response": 200, "data": {"id": 5}},
        "purgeDefault": {"response": 200, "data": {"id": 6}},
        "purgeForceText": invalid_field("force"),
        "purgeTextId": invalid_field("id"),
        "editAll": {"response": 200, "data": {"id": 9}},
        "editNoNotify": {"response": 200, "data": {"id": 10}},
        "editNotifyText": invalid_field("notify"),
        "editNoTitle": body_refused("rest_missing_callback_param", "Missing parameter(s): title"),
        "permission": True,
    },
}


def check_rest_adapter_shapes(scratch: Path) -> None:
    printed = subprocess.run(
        [
            "haxe",
            "-cp",
            str(PACKAGE / "src"),
            *API_PATHS,
            "-cp",
            str(REPOSITORY / "compiler/reflaxe.php/src"),
            "-cp",
            str(REPOSITORY / "compiler/wordpress/src"),
            "-cp",
            str(REPOSITORY / "packages/hxx/src"),
            "-cp",
            str(PACKAGE / "test/rest-adapter/src"),
            "-main",
            "restadapter.PrintRestAdapters",
            "--interp",
        ],
        text=True,
        capture_output=True,
        check=False,
    )
    expected = (PACKAGE / "test/rest-adapter/expected/PrivateBridge.php.txt").read_text(encoding="utf-8")
    if printed.returncode != 0 or printed.stdout != expected:
        raise SystemExit(f"generated REST adapters differ from the hand-written PHP:\n{printed.stdout}{printed.stderr}")
    adapters = scratch / "rest-adapters"
    adapters.mkdir()
    (adapters / "PrivateBridge.php").write_text(printed.stdout, encoding="utf-8")
    (adapters / "run-rest-adapters.php").write_text(REST_ADAPTER_RUNNER, encoding="utf-8")
    check_php_runs(adapters, ["run-rest-adapters.php", "PrivateBridge.php"], REST_ADAPTER_BEHAVIOR, "generated REST adapters")


LOADER_ADAPTER_RUNNER = r"""<?php
declare(strict_types=1);

namespace Acme\Probe\Runtime {
    // Stands in for the stock-Haxe Array of the private runtime.
    final class Array_hx
    {
        /** @var array<int, mixed> */
        public $arr;

        /** @param array<int, mixed> $arr */
        public function __construct(array $arr)
        {
            $this->arr = $arr;
        }
    }

    // The attributes class in the private runtime: the @:structInit constructor
    // takes the fields in declaration order, natively typed.
    final class Shelf
    {
        /** @var int */
        public $size;
        /** @var string */
        public $label;

        public function __construct(int $size, string $label)
        {
            $this->size = $size;
            $this->label = $label;
        }
    }

    final class ShelfContext
    {
        public $postId;
        public $featured;

        public function __construct(int $postId, bool $featured)
        {
            $this->postId = $postId;
            $this->featured = $featured;
        }
    }

    // The loaders: each returns what the scenario in $mode asks for, as stock
    // Haxe would hand it over (an Array_hx of anonymous objects), or a value
    // that breaks the declared type.
    final class Shelves
    {
        /** @var string */
        public static $mode = 'ok';
        /** @var list<string> */
        public static $calls = array();

        /** @return mixed */
        public static function inContext(Shelf $shelf, ShelfContext $context)
        {
            self::$calls[] = 'context(' . $context->postId . ',' . ($context->featured ? 'yes' : 'no') . ')';
            return self::newest($shelf);
        }

        /** @return mixed */
        public static function newest(Shelf $shelf)
        {
            self::$calls[] = 'newest(' . $shelf->size . ',' . $shelf->label . ')';
            $post = static function (array $fields): object {
                return (object) $fields;
            };
            switch (self::$mode) {
                case 'ok':
                    return new Array_hx(array(
                        $post(array('id' => 7, 'title' => '<script>alert(1)</script> & "x"', 'status' => 'publish', 'secret' => 'not copied')),
                        $post(array('id' => 2147483647, 'title' => '', 'status' => 'draft')),
                    ));
                case 'empty':
                    return new Array_hx(array());
                case 'null':
                    return null;
                case 'plain-array':
                    return array($post(array('id' => 1, 'title' => 'a', 'status' => 'publish')));
                case 'null-item':
                    return new Array_hx(array(null));
                case 'wide-int':
                    return new Array_hx(array($post(array('id' => 2147483648, 'title' => 'a', 'status' => 'publish'))));
                case 'numeric-string':
                    return new Array_hx(array($post(array('id' => '7', 'title' => 'a', 'status' => 'publish'))));
                case 'missing-title':
                    return new Array_hx(array($post(array('id' => 1, 'status' => 'publish'))));
                case 'other-status':
                    return new Array_hx(array($post(array('id' => 1, 'title' => 'a', 'status' => 'trash'))));
                case 'markup-status':
                    return new Array_hx(array($post(array('id' => 1, 'title' => 'a', 'status' => '<b>publish</b>'))));
                default:
                    return 'not a list';
            }
        }

        /** @return mixed */
        public static function note()
        {
            self::$calls[] = 'note()';
            return self::$mode === 'ok' ? (object) array('done' => true, 'title' => '<b>Note</b>', 'extra' => 1) : (object) array('title' => 'Note', 'done' => 'yes');
        }

        /** @var mixed */
        public static $link = '';
        /** @var mixed */
        public static $image = '';

        /** @return mixed */
        public static function links()
        {
            return new Array_hx(array((object) array('title' => 'first', 'link' => self::$link, 'image' => self::$image), (object) array('title' => 'second', 'link' => '/second', 'image' => self::$image)));
        }

        /** @return mixed */
        public static function titles()
        {
            $lists = array('ok' => array('<b>One</b>', ''), 'empty' => array(), 'null-item' => array('One', null), 'number' => array('One', 2), 'markup-object' => array((object) array('html' => '<b>One</b>')));
            return 'plain-array' === self::$mode ? array('One') : new Array_hx($lists[self::$mode]);
        }
    }
}

namespace Acme\Probe\Markup {
    // Stand in for the reflaxe.php markup classes: one root element whose text
    // reports what they received. A shelf labelled "Text" returns text without a
    // tag, which only a changed build could produce; a note that is not shown
    // returns Markup.empty(), the empty markup.
    final class ShelfView
    {
        /**
         * @param array<string, mixed> $shelf
         * @param array<int, mixed> $posts
         */
        public static function render(array $shelf, array $posts): string
        {
            $text = htmlspecialchars((string) json_encode(array('shelf' => $shelf, 'posts' => $posts), JSON_UNESCAPED_SLASHES), ENT_QUOTES);
            return 'Text' === $shelf['label'] ? $text : '<ul class="shelf" data-kind="posts">' . $text . '</ul>';
        }

        /**
         * The framed shelf: the attributes, the context record, the inner content and the loader's
         * posts, in the order the adapter passes them, each reported as it arrived.
         *
         * @param array<string, mixed> $shelf
         * @param array<string, mixed> $context
         * @param array<int, mixed> $posts
         */
        public static function framed(array $shelf, array $context, string $content, array $posts): string
        {
            $text = json_encode(array('shelf' => $shelf, 'context' => $context, 'content' => $content, 'posts' => count($posts)), JSON_UNESCAPED_SLASHES);
            return '<section class="framed">' . htmlspecialchars((string) $text, ENT_QUOTES) . '</section>';
        }
    }

    final class TitlesView
    {
        /**
         * @param array<string, mixed> $noted
         * @param array<int, mixed> $titles
         */
        public static function render(array $noted, array $titles): string
        {
            return '<p>' . htmlspecialchars((string) json_encode($titles, JSON_UNESCAPED_SLASHES), ENT_QUOTES) . '</p>';
        }
    }

    // Keeps the records that it got, for the bytes that JSON cannot hold.
    final class LinksView
    {
        /** @var array<int, array<string, mixed>>|null */
        public static $posts = null;

        /**
         * @param array<string, mixed> $noted
         * @param array<int, array<string, mixed>> $posts
         */
        public static function render(array $noted, array $posts): string
        {
            self::$posts = $posts;
            return '<p></p>';
        }
    }

    final class NoteView
    {
        /**
         * @param array<string, mixed> $noted
         * @param array<string, mixed> $note
         */
        public static function render(array $noted, array $note): string
        {
            $text = htmlspecialchars((string) json_encode(array('noted' => $noted, 'note' => $note), JSON_UNESCAPED_SLASHES), ENT_QUOTES);
            return $noted['shown'] ? '<p style="color:red;">' . $text . '</p>' : '';
        }
    }
}

namespace {
    /** @var list<string> $reports */
    $reports = array();
    /** @var list<array<string, string>> $wrapperExtras */
    $wrapperExtras = array();

    function esc_html(string $text): string
    {
        return htmlspecialchars($text, ENT_QUOTES);
    }

    // Stands in for the WP_Block that WordPress passes a render callback third: its context
    // holds the values that block.json's usesContext lists.
    class WP_Block
    {
        /** @var array<string, mixed> */
        public $context;

        /** @param array<string, mixed> $context */
        public function __construct(array $context)
        {
            $this->context = $context;
        }
    }

    // Core's record of the block it renders, which WP_Block::render() sets.
    final class WP_Block_Supports
    {
        /** @var array<string, mixed>|null */
        public static $block_to_render = array('blockName' => 'probe-plugin/shelf');
    }

    // A stand-in for WordPress's HTML API, only as much as the wrapper helper
    // uses, for simple markup: it finds the first tag (double-quoted values),
    // reads and sets its attributes, and writes that tag back. The lanes run
    // the helper with WordPress's own WP_HTML_Tag_Processor.
    final class WP_HTML_Tag_Processor
    {
        /** @var string */
        private $html;
        /** @var int */
        private $start = -1;
        /** @var int */
        private $end = -1;
        /** @var string */
        private $name = '';
        /** @var array<string, string|true> */
        private $attributes = array();

        public function __construct(string $html)
        {
            $this->html = $html;
        }

        public function next_tag(): bool
        {
            if (1 !== preg_match('/<([a-z][a-z0-9-]*)((?:\s+[a-z-]+(?:="[^"]*")?)*)\s*>/i', $this->html, $match, PREG_OFFSET_CAPTURE)) {
                return false;
            }
            $this->start = $match[0][1];
            $this->end = $match[0][1] + strlen($match[0][0]);
            $this->name = $match[1][0];
            preg_match_all('/([a-z-]+)(?:="([^"]*)")?/i', $match[2][0], $pairs, PREG_SET_ORDER);
            foreach ($pairs as $pair) {
                $this->attributes[strtolower($pair[1])] = isset($pair[2]) ? html_entity_decode($pair[2], ENT_QUOTES) : true;
            }
            return true;
        }

        /** @return string|true|null */
        public function get_attribute(string $name)
        {
            return $this->attributes[strtolower($name)] ?? null;
        }

        /** @return list<string>|null */
        public function get_attribute_names_with_prefix(string $prefix): ?array
        {
            return $this->start < 0 ? null : array_keys($this->attributes);
        }

        // A new attribute goes right after the tag name, as WordPress writes it.
        public function set_attribute(string $name, string $value): bool
        {
            $key = strtolower($name);
            if (array_key_exists($key, $this->attributes)) {
                $this->attributes[$key] = $value;
            } else {
                $this->attributes = array($key => $value) + $this->attributes;
            }
            return true;
        }

        public function get_updated_html(): string
        {
            if ($this->start < 0) {
                return $this->html;
            }
            $tag = '<' . $this->name;
            foreach ($this->attributes as $name => $value) {
                $tag .= true === $value ? ' ' . $name : ' ' . $name . '="' . htmlspecialchars($value, ENT_QUOTES) . '"';
            }
            return substr($this->html, 0, $this->start) . $tag . '>' . substr($this->html, $this->end);
        }
    }

    // Stands in for core only to test the wiring: which of the root's values
    // reach core, and that core's attributes land on the root. It does not merge
    // as core does (WordPress 7.0 puts the supports' style first, joins with ";"
    // and lets the root's id replace the anchor); the blocks lane compares the
    // merge with core's own in WordPress.
    /** @param array<string, string> $extra */
    function get_block_wrapper_attributes(array $extra = array()): string
    {
        $GLOBALS['wrapperExtras'][] = $extra;
        $style = isset($extra['style']) ? $extra['style'] . ' padding:1px;' : 'padding:1px;';
        $class = isset($extra['class']) ? $extra['class'] . ' wp-block-probe is-picked' : 'wp-block-probe is-picked';
        return 'style="' . htmlspecialchars($style, ENT_QUOTES) . '" class="' . htmlspecialchars($class, ENT_QUOTES) . '"';
    }

    function _doing_it_wrong(string $function, string $message, string $version): void
    {
        $GLOBALS['reports'][] = $function . ' ' . $version . ': ' . $message;
    }

    require $argv[1];

    $result = array();
    foreach (array('ok', 'empty', 'null', 'plain-array', 'null-item', 'wide-int', 'numeric-string', 'missing-title', 'other-status', 'markup-status') as $mode) {
        \Acme\Probe\Runtime\Shelves::$mode = $mode;
        \Acme\Probe\Runtime\Shelves::$calls = array();
        $GLOBALS['reports'] = array();
        $html = \Acme\Probe\PrivateBridge::renderShelf(array('size' => 2, 'label' => 'Top'));
        $result[$mode] = array('html' => $html, 'calls' => \Acme\Probe\Runtime\Shelves::$calls, 'reports' => count($GLOBALS['reports']));
    }
    // Attributes that do not match: the loader is not called.
    \Acme\Probe\Runtime\Shelves::$mode = 'ok';
    \Acme\Probe\Runtime\Shelves::$calls = array();
    $GLOBALS['reports'] = array();
    $html = \Acme\Probe\PrivateBridge::renderShelf(array('size' => '2'));
    $result['attributes'] = array('html' => $html, 'calls' => \Acme\Probe\Runtime\Shelves::$calls, 'reports' => $GLOBALS['reports']);
    // A missing attribute takes its block.json default.
    \Acme\Probe\Runtime\Shelves::$calls = array();
    \Acme\Probe\PrivateBridge::renderShelf(array());
    $result['defaults'] = \Acme\Probe\Runtime\Shelves::$calls;
    // A closed set (Low, Top): one of its words is taken as it is; anything else is the default, before the loader runs.
    foreach (array('word' => 'Low', 'default' => 'Top', 'unknown' => 'Text', 'case' => 'low', 'int' => 0, 'true' => true, 'null' => null, 'list' => array('Low')) as $name => $label) {
        \Acme\Probe\Runtime\Shelves::$calls = array();
        $GLOBALS['reports'] = array();
        $html = \Acme\Probe\PrivateBridge::renderPickedShelf(array('size' => 2, 'label' => $label));
        $result['picked'][$name] = array(false !== strpos($html, '&quot;label&quot;:&quot;Low&quot;'), \Acme\Probe\Runtime\Shelves::$calls, $GLOBALS['reports']);
    }
    // The report of a loader whose result does not match.
    \Acme\Probe\Runtime\Shelves::$mode = 'null';
    $GLOBALS['reports'] = array();
    \Acme\Probe\PrivateBridge::renderShelf(array());
    $result['loaderReport'] = $GLOBALS['reports'];
    // A loader without parameters that returns one record.
    \Acme\Probe\Runtime\Shelves::$mode = 'ok';
    $result['note'] = \Acme\Probe\PrivateBridge::renderNote(array());
    \Acme\Probe\Runtime\Shelves::$mode = 'bad';
    $result['noteMismatch'] = \Acme\Probe\PrivateBridge::renderNote(array('shown' => false));
    // The wrapper helper: the root's own class and style go to core, an empty
    // render stays empty without calling core, and markup without a tag is
    // printed as it is and reported once.
    \Acme\Probe\Runtime\Shelves::$mode = 'ok';
    $GLOBALS['wrapperExtras'] = array();
    $GLOBALS['reports'] = array();
    $result['noteEmpty'] = \Acme\Probe\PrivateBridge::renderNote(array('shown' => false));
    $result['noteEmptyCore'] = array('extras' => $GLOBALS['wrapperExtras'], 'reports' => $GLOBALS['reports']);
    \Acme\Probe\PrivateBridge::renderNote(array());
    \Acme\Probe\PrivateBridge::renderShelf(array('size' => 1, 'label' => 'Top'));
    $result['wrapperExtras'] = $GLOBALS['wrapperExtras'];
    $GLOBALS['wrapperExtras'] = array();
    $result['noRoot'] = \Acme\Probe\PrivateBridge::renderShelf(array('size' => 1, 'label' => 'Text'));
    $result['noRootCore'] = array('extras' => $GLOBALS['wrapperExtras'], 'reports' => $GLOBALS['reports']);
    // Outside a block render core names no block: the markup is returned as it is, without calling core.
    \WP_Block_Supports::$block_to_render = null;
    $GLOBALS['wrapperExtras'] = array();
    $GLOBALS['reports'] = array();
    $result['outsideRender'] = \Acme\Probe\PrivateBridge::renderNote(array());
    $result['outsideRenderCore'] = array('extras' => $GLOBALS['wrapperExtras'], 'reports' => $GLOBALS['reports']);
    // A loader that returns a list of strings; still outside a block render.
    foreach (array('ok', 'empty', 'null-item', 'number', 'markup-object', 'plain-array') as $mode) {
        \Acme\Probe\Runtime\Shelves::$mode = $mode;
        $GLOBALS['reports'] = array();
        $result['titles'][$mode] = array('html' => \Acme\Probe\PrivateBridge::renderTitles(array()), 'reports' => count($GLOBALS['reports']));
    }
    // What markup gets for each URL of the file as the first record's link, as hex: the URL, or "" in a record
    // that still has its title, before a second record that is whole. A value that is no string refuses the list.
    // The reports of refused links, which come once for each field, are kept apart.
    $refusals = array();
    $linked = static function ($link) use (&$refusals): string {
        \Acme\Probe\Runtime\Shelves::$link = $link;
        \Acme\Probe\Markup\LinksView::$posts = null;
        $GLOBALS['reports'] = array();
        \Acme\Probe\PrivateBridge::renderLinks(array());
        $posts = \Acme\Probe\Markup\LinksView::$posts;
        if (null === $posts) {
            return 'nothing, ' . count($GLOBALS['reports']) . ' report';
        }
        $refusals = array_merge($refusals, $GLOBALS['reports']);
        if (array('first', array('title' => 'second', 'link' => '/second', 'image' => '')) !== array($posts[0]['title'], $posts[1])) {
            return 'mixed';
        }
        return 'u' . bin2hex($posts[0]['link']);
    };
    $linked('');
    $linked('/x');
    $result['linkReports'] = array('allowed' => $refusals);
    $result['links'] = array();
    foreach (file($argv[2], FILE_IGNORE_NEW_LINES) as $line) {
        $result['links'][] = $linked((string) hex2bin(substr($line, 1)));
    }
    $result['linkReports']['links'] = $refusals;
    \Acme\Probe\Runtime\Shelves::$image = 'javascript:alert(1)';
    $refusals = array();
    $linked('//other.test/x');
    $linked('//other.test/x');
    $result['linkReports']['images'] = $refusals;
    \Acme\Probe\Runtime\Shelves::$image = '';
    $result['linksNotStrings'] = array($linked(null), $linked(false), $linked(7), $linked(array('/x')));
    \Acme\Probe\Runtime\Shelves::$mode = 'ok';
    // A block with a context, inner content and a loader, still outside a block render: WordPress's
    // three arguments, the context's defaults without a WP_Block, and mismatches before the loader runs.
    $framed = array(
        'framedGiven' => array(
            array('size' => 2, 'label' => 'Top'),
            '<p>Inner</p>',
            new \WP_Block(array('postId' => 42, 'probe-plugin/featured' => true, 'featured' => false, 'other' => 'x'))
        ),
        'framedDefaults' => array(array(), '', null),
        'framedMistyped' => array(array(), '', new \WP_Block(array('postId' => '42'))),
        'framedWrongFlag' => array(array(), '', new \WP_Block(array('probe-plugin/featured' => 'true', 'featured' => true))),
        'framedContentNotString' => array(array(), array('not', 'content'), null),
    );
    foreach ($framed as $name => $arguments) {
        \Acme\Probe\Runtime\Shelves::$calls = array();
        $GLOBALS['reports'] = array();
        $html = \Acme\Probe\PrivateBridge::renderFramedShelf(...$arguments);
        $result[$name] = array('html' => $html, 'calls' => \Acme\Probe\Runtime\Shelves::$calls, 'reports' => $GLOBALS['reports']);
    }
    echo json_encode($result, JSON_UNESCAPED_SLASHES), "\n";
}
"""

# What the runner prints, written by hand from the loader methods' rules: only
# declared fields are copied, in declaration order; a value of another type, an
# int outside Haxe's 32-bit range, a numeric string, a missing field, a string
# that is none of the enum's constants, null for the Array or an item, and a
# PHP array that is not the runtime's Array_hx are each a mismatch, after which
# the block renders "" and reports once. The markup stand-in shows that the
# render function gets the attributes array and the rebuilt list; it would
# escape the title itself (server HXX), so the title arrives as stored.
FRAMED_MISMATCH = (
    "Acme\\Probe\\PrivateBridge::renderFramedShelf 1.0.0: Probe Plugin (probe-plugin): block probe-plugin/framed-shelf received "
    "attributes that do not match (int $size, string $label), or a context that does not match (int postId, bool featured), or "
    "inner content that is not a string; it rendered nothing."
)


def wrapped_shelf(text: str) -> str:
    """The shelf stand-in's root after the wrapper helper: the stand-in core's style, inserted after the tag name, then the class it returned, then the root's own attribute."""
    return '<ul style="padding:1px;" class="shelf wp-block-probe is-picked" data-kind="posts">' + html.escape(text) + "</ul>"


def link_report(field: str) -> str:
    return (
        "Acme\\Probe\\PrivateBridge::checked_url 1.0.0: Probe Plugin (probe-plugin): the loader gave a text that is not an allowed link for "
        f"the field {field} of block probe-plugin/links; the link is empty. An allowed link starts with https://, http://, mailto:, "
        "tel:, sms:, one /, ? or #, or is a PHP file such as index.php, and has no line break or double quote in it."
    )


LOADER_ADAPTER_BEHAVIOR = {
    "ok": {
        "html": wrapped_shelf(
            '{"shelf":{"size":2,"label":"Top"},"posts":[{"id":7,"title":"<script>alert(1)</script> & \\"x\\"","status":"publish"},'
            '{"id":2147483647,"title":"","status":"draft"}]}'
        ),
        "calls": ["newest(2,Top)"],
        "reports": 0,
    },
    "empty": {"html": wrapped_shelf('{"shelf":{"size":2,"label":"Top"},"posts":[]}'), "calls": ["newest(2,Top)"], "reports": 0},
    "null": {"html": "", "calls": ["newest(2,Top)"], "reports": 1},
    "plain-array": {"html": "", "calls": ["newest(2,Top)"], "reports": 1},
    "null-item": {"html": "", "calls": ["newest(2,Top)"], "reports": 1},
    "wide-int": {"html": "", "calls": ["newest(2,Top)"], "reports": 1},
    "numeric-string": {"html": "", "calls": ["newest(2,Top)"], "reports": 1},
    "missing-title": {"html": "", "calls": ["newest(2,Top)"], "reports": 1},
    "other-status": {"html": "", "calls": ["newest(2,Top)"], "reports": 1},
    "markup-status": {"html": "", "calls": ["newest(2,Top)"], "reports": 1},
    "attributes": {
        "html": "",
        "calls": [],
        "reports": [
            "Acme\\Probe\\PrivateBridge::renderShelf 1.0.0: Probe Plugin (probe-plugin): block probe-plugin/shelf received attributes that do "
            "not match (int $size, string $label); it rendered nothing."
        ],
    },
    "defaults": ["newest(3,Shelf)"],
    "picked": {
        name: [name == "word", ["newest(2,Low)" if name == "word" else "newest(2,Top)"], []]
        for name in ("word", "default", "unknown", "case", "int", "true", "null", "list")
    },
    "loaderReport": [
        "Acme\\Probe\\PrivateBridge::renderShelf 1.0.0: Probe Plugin (probe-plugin): block probe-plugin/shelf received a value from its "
        # No angle brackets: WordPress passes the message through wp_kses.
        'loader probe.Shelves.newest that does not match a list of {id:Int,status:String in ["publish","draft"],title:String}; it rendered nothing.'
    ],
    # Only the declared fields, in declaration order; "yes" is no bool. The
    # style is what the stand-in core returned for the root's own style.
    "note": '<p class="wp-block-probe is-picked" style="color:red; padding:1px;">'
    + html.escape('{"noted":{"shown":true},"note":{"title":"<b>Note</b>","done":true}}')
    + "</p>",
    "noteMismatch": "",
    "noteEmpty": "",
    "noteEmptyCore": {"extras": [], "reports": []},
    "wrapperExtras": [{"style": "color:red;"}, {"class": "shelf"}],
    "noRoot": html.escape('{"shelf":{"size":1,"label":"Text"},"posts":[{"id":7,"title":"<script>alert(1)</script> & \\"x\\"","status":"publish"},'
    '{"id":2147483647,"title":"","status":"draft"}]}'),
    "outsideRender": '<p style="color:red;">'
    + html.escape('{"noted":{"shown":true},"note":{"title":"<b>Note</b>","done":true}}')
    + "</p>",
    "outsideRenderCore": {"extras": [], "reports": []},
    # A list of strings arrives as it is; any other item refuses the whole list.
    "titles": {
        "ok": {"html": "<p>" + html.escape('["<b>One</b>",""]') + "</p>", "reports": 0},
        "empty": {"html": "<p>[]</p>", "reports": 0},
        **{mode: {"html": "", "reports": 1} for mode in ("null-item", "number", "markup-object", "plain-array")},
    },
    "links": url_results(),
    # An allowed link and "" give no report. All the refused links of one field give one report, without their text; two
    # items of a list whose images are refused give one for that field.
    "linkReports": {"allowed": [], "links": [link_report("link")], "images": [link_report("image")]},
    "linksNotStrings": ["nothing, 1 report"] * 4,
    # The framed shelf gets the attributes, then the context record with only its declared fields,
    # then the inner content as it is, then the loader's result; its own markup escapes them.
    "framedGiven": {
        "html": '<section class="framed">'
        + html.escape('{"shelf":{"size":2,"label":"Top"},"context":{"postId":42,"featured":true},"content":"<p>Inner</p>","posts":2}')
        + "</section>",
        "calls": ["context(42,yes)", "newest(2,Top)"],
        "reports": [],
    },
    # No WP_Block: each context value takes its default.
    "framedDefaults": {
        "html": '<section class="framed">'
        + html.escape('{"shelf":{"size":3,"label":"Shelf"},"context":{"postId":0,"featured":false},"content":"","posts":2}')
        + "</section>",
        "calls": ["context(0,no)", "newest(3,Shelf)"],
        "reports": [],
    },
    # A mistyped context value or inner content renders nothing, before the loader runs, and is reported.
    "framedMistyped": {"html": "", "calls": [], "reports": [FRAMED_MISMATCH]},
    "framedWrongFlag": {"html": "", "calls": [], "reports": [FRAMED_MISMATCH]},
    "framedContentNotString": {"html": "", "calls": [], "reports": [FRAMED_MISMATCH]},
    "noRootCore": {
        "extras": [],
        "reports": [
            "Acme\\Probe\\PrivateBridge::block_wrapper 1.0.0: Probe Plugin (probe-plugin): block probe-plugin/shelf rendered markup "
            "without a root element, so it has no block wrapper attributes; it was printed as it is."
        ],
    },
}


def check_loader_adapter_shapes(scratch: Path) -> None:
    printed = subprocess.run(
        [
            "haxe",
            "-cp",
            str(PACKAGE / "src"),
            *API_PATHS,
            "-cp",
            str(REPOSITORY / "compiler/reflaxe.php/src"),
            "-cp",
            str(REPOSITORY / "compiler/wordpress/src"),
            "-cp",
            str(REPOSITORY / "packages/hxx/src"),
            "-cp",
            str(PACKAGE / "test/loader-adapter/src"),
            "-main",
            "loaderadapter.PrintLoaderAdapters",
            "--interp",
        ],
        text=True,
        capture_output=True,
        check=False,
    )
    expected = (PACKAGE / "test/loader-adapter/expected/PrivateBridge.php.txt").read_text(encoding="utf-8")
    if printed.returncode != 0 or printed.stdout != expected:
        raise SystemExit(f"generated loader adapters differ from the hand-reviewed PHP:\n{printed.stdout}{printed.stderr}")
    adapters = scratch / "loader-adapters"
    adapters.mkdir()
    (adapters / "PrivateBridge.php").write_text(printed.stdout, encoding="utf-8")
    (adapters / "run-loader-adapters.php").write_text(LOADER_ADAPTER_RUNNER, encoding="utf-8")
    write_url_cases(adapters)
    check_php_runs(adapters, ["run-loader-adapters.php", "PrivateBridge.php", "urls.hex"], LOADER_ADAPTER_BEHAVIOR, "generated loader adapters")


SETTINGS_RUNNER = r"""<?php
declare(strict_types=1);

namespace Private\probe {
    final class Greeting
    {
        /** @var list<string> */
        public static $calls = array();

        public static function cleanText(string $value): string
        {
            self::$calls[] = 'cleanText(' . $value . ')';
            return trim($value);
        }

        public static function keepShout(bool $value): bool
        {
            self::$calls[] = 'keepShout(' . ($value ? 'true' : 'false') . ')';
            return $value;
        }
    }

    // Stands in for the stock-Haxe class of a settings class: the @:structInit
    // constructor takes the fields in declaration order. The runner declares
    // strict_types and native types, so a value of another type, or null,
    // would be a TypeError here.
    final class GreetingSettings
    {
        /** @var string */
        public $greeting;
        /** @var bool */
        public $shout;

        public function __construct(string $greeting, bool $shout)
        {
            $this->greeting = $greeting;
            $this->shout = $shout;
        }
    }

    final class Site
    {
        /** @var list<string> */
        public static $calls = array();

        public static function sign(string $title, GreetingSettings $settings): string
        {
            self::$calls[] = 'sign(' . $title . ',' . $settings->greeting . ',' . ($settings->shout ? 'true' : 'false') . ')';
            return $title . ' - ' . $settings->greeting . ($settings->shout ? '!' : '');
        }

        public static function announce(GreetingSettings $settings): void
        {
            self::$calls[] = 'announce(' . $settings->greeting . ',' . ($settings->shout ? 'true' : 'false') . ')';
        }
    }

    final class RecentSettings
    {
        /** @var string */
        public $heading;

        public function __construct(string $heading)
        {
            $this->heading = $heading;
        }
    }

    // The intro loader: returns what the scenario in $mode asks for, as stock
    // Haxe would hand it over (an Array_hx of anonymous objects), or a value
    // that breaks the declared type.
    final class Notes
    {
        /** @var string */
        public static $mode = 'ok';
        /** @var list<string> */
        public static $calls = array();

        /** @return mixed */
        public static function recent(RecentSettings $settings)
        {
            self::$calls[] = 'recent(' . $settings->heading . ')';
            switch (self::$mode) {
                case 'ok':
                    return new \Private\Array_hx(array(
                        (object) array('title' => '<b>Soup</b>', 'status' => 'publish', 'secret' => 'not copied'),
                        (object) array('status' => 'draft', 'title' => ''),
                    ));
                case 'empty':
                    return new \Private\Array_hx(array());
                case 'null':
                    return null;
                case 'plain-array':
                    return array((object) array('title' => 'a', 'status' => 'publish'));
                case 'other-status':
                    return new \Private\Array_hx(array((object) array('title' => 'a', 'status' => 'trash')));
                default:
                    return new \Private\Array_hx(array((object) array('title' => 7, 'status' => 'publish')));
            }
        }
    }
}

// Stands in for the stock-Haxe Array of the private runtime.
namespace Private {
    final class Array_hx
    {
        /** @var array<int, mixed> */
        public $arr;

        /** @param array<int, mixed> $arr */
        public function __construct(array $arr)
        {
            $this->arr = $arr;
        }
    }
}

// Stands in for the reflaxe.php class of the markup-package intro, which takes
// the page's settings object as a record: an array with exactly the fields.
namespace Acme\Probe\Markup {
    final class WelcomeIntro
    {
        /** @param array{welcome: string, loud: bool} $settings */
        public static function render(array $settings): string
        {
            if (array_keys($settings) !== array('welcome', 'loud') || !is_string($settings['welcome']) || !is_bool($settings['loud'])) {
                throw new \TypeError('the intro record does not have exactly its fields and types');
            }
            return '[intro:' . $settings['welcome'] . ':' . ($settings['loud'] ? 'loud' : 'quiet') . ']';
        }
    }

    // The intro with a loader takes the settings record, then the rebuilt list:
    // plain arrays with exactly the declared fields, in declaration order.
    final class RecentIntro
    {
        /**
         * @param array{heading: string} $settings
         * @param array<int, array{title: string, status: string}> $notes
         */
        public static function render(array $settings, array $notes): string
        {
            if (array_keys($settings) !== array('heading') || !is_string($settings['heading']) || ($notes !== array() && array_keys($notes) !== range(0, count($notes) - 1))) {
                throw new \TypeError('the intro arguments do not have exactly their fields and types');
            }
            foreach ($notes as $note) {
                if (!is_array($note) || array_keys($note) !== array('title', 'status') || !is_string($note['title']) || !is_string($note['status'])) {
                    throw new \TypeError('a note does not have exactly its fields and types');
                }
            }
            return '[recent:' . $settings['heading'] . ':' . json_encode($notes, JSON_UNESCAPED_SLASHES) . ']';
        }
    }
}

namespace {
    $options = array();
    $errors = array();
    $wrong = array();
    $lastMessage = null;
    $can = false;

    function _doing_it_wrong(string $function, string $message, string $version): void
    {
        global $wrong, $lastMessage;
        $wrong[] = $function;
        $lastMessage = $message;
    }

    function get_option(string $name, $default = false)
    {
        global $options;
        return array_key_exists($name, $options) ? $options[$name] : $default;
    }

    // Outside wp-admin, WordPress has not loaded add_settings_error.
    if ('with-errors' === $argv[2]) {
        function add_settings_error(string $setting, string $code, string $message): void
        {
            global $errors;
            $errors[] = $setting;
        }
    }

    function current_user_can(string $capability): bool
    {
        global $can;
        return $can && 'manage_options' === $capability;
    }

    function esc_attr(string $value): string
    {
        return '[esc_attr:' . $value . ']';
    }

    function esc_html(string $value): string
    {
        return '[esc_html:' . $value . ']';
    }

    // A site language whose translation is the text itself.
    function __(string $text, string $domain): string
    {
        return $text;
    }

    function get_admin_page_title(): string
    {
        return 'Greeting settings';
    }

    function settings_fields(string $group): void
    {
        echo '[settings_fields:' . $group . ']';
    }

    function do_settings_sections(string $page): void
    {
        echo '[do_settings_sections:' . $page . ']';
    }

    function submit_button(): void
    {
        echo '[submit_button]';
    }

    function capture(callable $callback): string
    {
        ob_start();
        $callback();
        return (string) ob_get_clean();
    }

    require $argv[1];
    $bridge = '\\Acme\\Probe\\PrivateBridge';
    $results = array();
    // A setting with a sanitize method: only text reaches it.
    $results['textValid'] = $bridge::sanitize_probe_plugin_greeting('  hello  ');
    $options['probe_plugin_greeting'] = 'kept';
    $results['textArray'] = $bridge::sanitize_probe_plugin_greeting(array('x'));
    $results['textNull'] = $bridge::sanitize_probe_plugin_greeting(null);
    $results['textInt'] = $bridge::sanitize_probe_plugin_greeting(7);
    $results['textBool'] = $bridge::sanitize_probe_plugin_greeting(true);
    $results['textObject'] = $bridge::sanitize_probe_plugin_greeting(new \stdClass());
    $options['probe_plugin_greeting'] = 7;
    $results['textArrayOverInvalidStored'] = $bridge::sanitize_probe_plugin_greeting(array('x'));
    $results['boxUnchecked'] = $bridge::sanitize_probe_plugin_shout(null);
    $results['boxChecked'] = $bridge::sanitize_probe_plugin_shout('1');
    $results['boxEmpty'] = $bridge::sanitize_probe_plugin_shout('');
    $results['boxZero'] = $bridge::sanitize_probe_plugin_shout('0');
    $results['boxFalse'] = $bridge::sanitize_probe_plugin_shout(false);
    $results['boxTrue'] = $bridge::sanitize_probe_plugin_shout(true);
    $options['probe_plugin_shout'] = '1';
    $results['boxOther'] = $bridge::sanitize_probe_plugin_shout('yes');
    $results['boxInt'] = $bridge::sanitize_probe_plugin_shout(1);
    $results['boxObject'] = $bridge::sanitize_probe_plugin_shout(new \stdClass());
    // Settings without a sanitize method store a value of their type as it is,
    // and still refuse another type: a form submits footer[]=x as an array.
    $results['plainText'] = $bridge::sanitize_probe_plugin_welcome('  <b>Hi</b>  ');
    $options['probe_plugin_welcome'] = 'kept';
    $results['plainTextArray'] = $bridge::sanitize_probe_plugin_welcome(array('x'));
    $results['plainBoxUnchecked'] = $bridge::sanitize_probe_plugin_loud(null);
    $results['plainBoxChecked'] = $bridge::sanitize_probe_plugin_loud('1');
    $options['probe_plugin_loud'] = '';
    $results['plainBoxOther'] = $bridge::sanitize_probe_plugin_loud(array('1'));
    unset($options['probe_plugin_welcome'], $options['probe_plugin_loud']);
    $options['probe_plugin_greeting'] = '"><script>alert(1)</script>';
    $results['textField'] = capture(array($bridge, 'field_probe_plugin_greeting'));
    $options['probe_plugin_greeting'] = false;
    $results['textFieldNotString'] = capture(array($bridge, 'field_probe_plugin_greeting'));
    $results['boxFieldStored'] = capture(array($bridge, 'field_probe_plugin_shout'));
    $options['probe_plugin_shout'] = '';
    $results['boxFieldEmpty'] = capture(array($bridge, 'field_probe_plugin_shout'));
    $results['pageWithoutCapability'] = capture(array($bridge, 'render_probe_plugin'));
    $results['introPageWithoutCapability'] = capture(array($bridge, 'render_probe_plugin_welcome'));
    $results['recentPageWithoutCapability'] = capture(array($bridge, 'render_probe_plugin_recent'));
    $can = true;
    $results['pageWithCapability'] = capture(array($bridge, 'render_probe_plugin'));
    $results['introPageDefaults'] = capture(array($bridge, 'render_probe_plugin_welcome'));
    $options['probe_plugin_welcome'] = '"><script>alert(1)</script>';
    $options['probe_plugin_loud'] = '';
    $results['introPageStored'] = capture(array($bridge, 'render_probe_plugin_welcome'));
    $options['probe_plugin_welcome'] = array('x');
    $options['probe_plugin_loud'] = 'yes';
    $results['introPageOtherTypes'] = capture(array($bridge, 'render_probe_plugin_welcome'));
    $options['probe_plugin_loud'] = '0';
    $results['introPageUncheckedZero'] = capture(array($bridge, 'render_probe_plugin_welcome'));
    $options['probe_plugin_loud'] = false;
    $results['introPageUncheckedInRequest'] = capture(array($bridge, 'render_probe_plugin_welcome'));
    // An intro with a loader: the loader gets the page's settings object, and the
    // intro the settings record and the rebuilt list, or nothing on a mismatch.
    $results['recentPageDefaults'] = capture(array($bridge, 'render_probe_plugin_recent'));
    $options['probe_plugin_heading'] = '"><b>';
    \Private\probe\Notes::$mode = 'empty';
    $results['recentPageEmpty'] = capture(array($bridge, 'render_probe_plugin_recent'));
    unset($options['probe_plugin_heading']);
    foreach (array('null', 'plain-array', 'other-status', 'int-title') as $mode) {
        \Private\probe\Notes::$mode = $mode;
        $lastMessage = null;
        $results['recentPage-' . $mode] = capture(array($bridge, 'render_probe_plugin_recent'));
        $results['recentMessage-' . $mode] = $lastMessage;
    }
    // A filter callback with a settings object: WordPress passes the title only,
    // and the adapter builds the object from each setting as its field shows it.
    $options['probe_plugin_greeting'] = 'Hello there';
    $options['probe_plugin_shout'] = '1';
    $results['signStored'] = $bridge::sign('Title');
    $options['probe_plugin_greeting'] = array('x');
    $options['probe_plugin_shout'] = 'yes';
    $results['signOtherTypes'] = $bridge::sign('Title');
    $results['signMismatch'] = $bridge::sign(null);
    // An int stored without the sanitizer, as get_option returns it in the request
    // that stored it; then a missing text with a checkbox checked in that request.
    $options['probe_plugin_greeting'] = 42;
    $options['probe_plugin_shout'] = 1;
    $results['signIntegers'] = $bridge::sign('Title');
    unset($options['probe_plugin_greeting']);
    $options['probe_plugin_shout'] = true;
    $results['signMissingTextChecked'] = $bridge::sign('Title');
    unset($options['probe_plugin_shout']);
    $results['signMissing'] = $bridge::sign('Title');
    $results['settingMethodPrivate'] = (new \ReflectionMethod($bridge, 'setting_probe_plugin_greeting'))->isPrivate();
    // An action that takes only a settings object: WordPress passes nothing (accepted_args 0).
    $options['probe_plugin_shout'] = '1';
    $results['announceChecked'] = $bridge::announce();
    $options['probe_plugin_shout'] = 'yes';
    $results['announceOther'] = $bridge::announce();
    echo json_encode(array(
        'calls' => \Private\probe\Greeting::$calls,
        'errors' => $errors,
        'noteCalls' => \Private\probe\Notes::$calls,
        'results' => $results,
        'siteCalls' => \Private\probe\Site::$calls,
        'wrong' => $wrong,
    )), "\n";
}
"""

# Hand-written: only values of the setting's type reach the typed methods, or
# are stored as they are when the setting has none; any other value keeps the
# stored value and reports one settings error where WordPress has loaded
# add_settings_error. A checkbox reads null, false, "" and "0" as unchecked
# and true and "1" as checked. Reading a setting back gives the stored value
# when it has the field's PHP type and the default otherwise: greeting
# "Hello", shout false, welcome "Welcome!", loud true.
SETTINGS_ERRORS = ["probe_plugin_greeting"] * 6 + ["probe_plugin_shout"] * 3 + ["probe_plugin_welcome", "probe_plugin_loud"]
INTRO_PAGE = (
    '<div class="wrap"><h1>[esc_html:Greeting settings]</h1>{intro}'
    '<form action="options.php" method="post">[settings_fields:probe-plugin-welcome]'
    "[do_settings_sections:probe-plugin-welcome][submit_button]</form></div>"
)
RECENT_PAGE = (
    '<div class="wrap"><h1>[esc_html:Greeting settings]</h1>{intro}'
    '<form action="options.php" method="post">[settings_fields:probe-plugin-recent]'
    "[do_settings_sections:probe-plugin-recent][submit_button]</form></div>"
)
# No angle brackets in the type: WordPress passes the message through wp_kses.
RECENT_MISMATCH = (
    "Probe Plugin (probe-plugin): the intro of the settings page probe-plugin-recent received a value from its loader "
    'probe.Notes.recent that does not match a list of {status:String in ["publish","draft"],title:String}; '
    "the page shows no intro."
)
SETTINGS_BEHAVIOR = {
    "calls": [
        "cleanText(  hello  )",
        "keepShout(false)",
        "keepShout(true)",
        "keepShout(false)",
        "keepShout(false)",
        "keepShout(false)",
        "keepShout(true)",
    ],
    "results": {
        "textValid": "hello",
        "textArray": "kept",
        "textNull": "kept",
        "textInt": "kept",
        "textBool": "kept",
        "textObject": "kept",
        # The stored 7 is not a string, so the kept value is the default.
        "textArrayOverInvalidStored": "Hello",
        "boxUnchecked": False,
        "boxChecked": True,
        "boxEmpty": False,
        "boxZero": False,
        "boxFalse": False,
        "boxTrue": True,
        "boxOther": True,
        "boxInt": True,
        "boxObject": True,
        "plainText": "  <b>Hi</b>  ",
        "plainTextArray": "kept",
        "plainBoxUnchecked": False,
        "plainBoxChecked": True,
        "plainBoxOther": False,
        "textField": '<input type="text" id="probe_plugin_greeting" name="probe_plugin_greeting" '
        'value="[esc_attr:"><script>alert(1)</script>]" class="regular-text">',
        "textFieldNotString": '<input type="text" id="probe_plugin_greeting" name="probe_plugin_greeting" '
        'value="[esc_attr:Hello]" class="regular-text">',
        "boxFieldStored": '<input type="checkbox" id="probe_plugin_shout" name="probe_plugin_shout" value="1" checked>',
        "boxFieldEmpty": '<input type="checkbox" id="probe_plugin_shout" name="probe_plugin_shout" value="1">',
        "pageWithoutCapability": "",
        "pageWithCapability": '<div class="wrap"><h1>[esc_html:Greeting settings]</h1>'
        '<form action="options.php" method="post">[settings_fields:probe-plugin]'
        "[do_settings_sections:probe-plugin][submit_button]</form></div>",
        # The intro page prints the markup class's result between the heading
        # and the native form, given the settings record of its page.
        "introPageWithoutCapability": "",
        "introPageDefaults": INTRO_PAGE.format(intro="[intro:Welcome!:loud]"),
        "introPageStored": INTRO_PAGE.format(intro='[intro:"><script>alert(1)</script>:quiet]'),
        "introPageOtherTypes": INTRO_PAGE.format(intro="[intro:Welcome!:loud]"),
        "introPageUncheckedZero": INTRO_PAGE.format(intro="[intro:Welcome!:quiet]"),
        "introPageUncheckedInRequest": INTRO_PAGE.format(intro="[intro:Welcome!:quiet]"),
        # Without the capability the page prints nothing and never calls the loader.
        "recentPageWithoutCapability": "",
        # Only the declared fields, in declaration order, whatever order the object had.
        "recentPageDefaults": RECENT_PAGE.format(
            intro='[recent:Recent:[{"title":"<b>Soup</b>","status":"publish"},{"title":"","status":"draft"}]]'
        ),
        "recentPageEmpty": RECENT_PAGE.format(intro='[recent:"><b>:[]]'),
        # A result that does not match prints no intro, still prints the form, and reports once.
        "recentPage-null": RECENT_PAGE.format(intro=""),
        "recentMessage-null": RECENT_MISMATCH,
        "recentPage-plain-array": RECENT_PAGE.format(intro=""),
        "recentMessage-plain-array": RECENT_MISMATCH,
        "recentPage-other-status": RECENT_PAGE.format(intro=""),
        "recentMessage-other-status": RECENT_MISMATCH,
        "recentPage-int-title": RECENT_PAGE.format(intro=""),
        "recentMessage-int-title": RECENT_MISMATCH,
        # The filter gets the settings object by the same rule: a stored array
        # is the default text and "yes" the default checkbox, never a TypeError
        # in the strictly typed callback. A null title skips it and returns null.
        "signStored": "Title - Hello there!",
        "signOtherTypes": "Title - Hello",
        "signMismatch": None,
        "signIntegers": "Title - Hello",
        "signMissingTextChecked": "Title - Hello!",
        "signMissing": "Title - Hello",
        "settingMethodPrivate": True,
        "announceChecked": None,
        "announceOther": None,
    },
    "siteCalls": [
        "sign(Title,Hello there,true)",
        "sign(Title,Hello,false)",
        "sign(Title,Hello,false)",
        "sign(Title,Hello,true)",
        "sign(Title,Hello,false)",
        "announce(Hello,true)",
        "announce(Hello,false)",
    ],
    "noteCalls": ["recent(Recent)", 'recent("><b>)'] + ["recent(Recent)"] * 4,
    "wrong": ["Acme\\Probe\\PrivateBridge::render_probe_plugin_recent"] * 4 + ["Acme\\Probe\\PrivateBridge::sign"],
}


# Runs the generated post type methods against recording stand-ins for the
# WordPress functions they call, and for the private runtime's class of the
# sanitize methods, in a namespace that PHP 7.4 accepts (`Private` is a
# keyword there). argv: the printed PrivateBridge.php. The
# stand-in user_can lets user 1 edit posts 10 and 11 and gives it
# manage_options, lets user 2 edit post 10 only, and user 3 nothing.
CONTENT_RUNNER = r"""<?php
declare(strict_types=1);

namespace Stock\probe {
    final class Tasks
    {
        /** @var list<string> */
        public static $calls = array();

        public static function cleanDue(string $value): string
        {
            self::$calls[] = 'cleanDue(' . $value . ')';
            return trim($value);
        }

        // A constant of a closed set is its word; for one of them, this gives a text that is no word of the set.
        public static function cleanShelf(string $value): string
        {
            self::$calls[] = 'cleanShelf(' . $value . ')';
            return $value === 'non-fiction' ? 'Non-Fiction' : $value;
        }

        public static function keepDone(bool $value): bool
        {
            self::$calls[] = 'keepDone(' . ($value ? 'true' : 'false') . ')';
            return $value;
        }

        // Stock Haxe does not keep an Int within 32 bits on PHP, and declares
        // it in a doc comment only: twice the value, which can leave Haxe's
        // range, a float for 5, and for 6 one that no int can hold.
        /** @return int */
        public static function scorePoints(int $value)
        {
            self::$calls[] = 'scorePoints(' . $value . ')';
            return $value === 5 ? 2.5 : ($value === 6 ? 1.0e30 : $value * 2);
        }
    }
}

namespace {
    $GLOBALS['wphx_events'] = array();
    $GLOBALS['wphx_reports'] = array();
    $GLOBALS['wphx_checks'] = array();
    $GLOBALS['wphx_report_mode'] = 'record';
    $GLOBALS['wphx_nested'] = array();

    function __(string $text, string $domain): string
    {
        return $domain === 'probe-plugin' ? $text : 'wrong text domain';
    }

    /** @param array<string, mixed> $args */
    function register_post_type(string $name, array $args): void
    {
        $GLOBALS['wphx_events'][] = array(
            'register_post_type' => $name,
            'public' => $args['public'],
            'show_in_rest' => $args['show_in_rest'],
            'hierarchical' => $args['hierarchical'],
            'has_archive' => $args['has_archive'],
            'rewrite' => $args['rewrite'],
            'supports' => $args['supports'],
            'menu_icon' => $args['menu_icon'] ?? null,
            'labels' => count($args['labels']),
            'name' => $args['labels']['name'],
            'parent_item_colon' => $args['labels']['parent_item_colon'] ?? null,
        );
    }

    /** @param array<string, mixed> $args */
    function register_post_meta(string $post_type, string $key, array $args): void
    {
        $GLOBALS['wphx_events'][] = array(
            'register_post_meta' => $post_type . ' ' . $key,
            'type' => $args['type'],
            'label' => $args['label'],
            'single' => $args['single'],
            'default' => $args['default'],
            'show_in_rest' => $args['show_in_rest'],
            'sanitize_callback' => $args['sanitize_callback'][1],
            'auth_callback' => $args['auth_callback'][1],
            'callable' => is_callable($args['sanitize_callback']) && is_callable($args['auth_callback']),
        );
    }

    function unregister_post_type(string $name): void
    {
        $GLOBALS['wphx_events'][] = array('unregister_post_type' => $name);
    }

    /**
     * @param list<string> $post_types
     * @param array<string, mixed> $args
     */
    function register_taxonomy(string $name, array $post_types, array $args): void
    {
        $GLOBALS['wphx_events'][] = array(
            'register_taxonomy' => $name,
            'post_types' => $post_types,
            'public' => $args['public'],
            'hierarchical' => $args['hierarchical'],
            'show_in_rest' => $args['show_in_rest'],
            'show_admin_column' => $args['show_admin_column'],
            'rewrite' => $args['rewrite'],
            'labels' => count($args['labels']),
            'name' => $args['labels']['name'],
            'parent_item' => $args['labels']['parent_item'] ?? null,
            'separate_items_with_commas' => $args['labels']['separate_items_with_commas'] ?? null,
        );
    }

    function unregister_taxonomy(string $name): void
    {
        $GLOBALS['wphx_events'][] = array('unregister_taxonomy' => $name);
    }

    function flush_rewrite_rules(): void
    {
        $GLOBALS['wphx_events'][] = array('flush_rewrite_rules' => true);
    }

    /** @param mixed ...$args */
    function user_can(int $user, string $capability, ...$args): bool
    {
        $GLOBALS['wphx_checks'][] = $user . ':' . $capability . (count($args) > 0 ? ':' . implode(',', $args) : '');
        $editable = array(1 => array(10, 11), 2 => array(10));
        if ($capability === 'edit_post') {
            return in_array($args[0] ?? 0, $editable[$user] ?? array(), true);
        }
        return $capability === 'manage_options' && $user === 1;
    }

    final class WP_Error
    {
    }

    final class WP_REST_Request
    {
        /** @var array<string, mixed> */
        public $params;

        /** @param array<string, mixed> $params */
        public function __construct(array $params)
        {
            $this->params = $params;
        }

        /** @return mixed */
        public function get_param(string $key)
        {
            return $this->params[$key] ?? null;
        }

        /** @param mixed $value */
        public function set_param(string $key, $value): void
        {
            $GLOBALS['wphx_checks'][] = 'set_param:' . $key;
            $this->params[$key] = $value;
        }
    }

    // For the REST update filter: the meta keys of post 10 that the current
    // user may write, and the post's stored rows by key.
    $GLOBALS['wphx_writable'] = array();
    $GLOBALS['wphx_rows'] = array();
    $GLOBALS['wphx_reads'] = array();
    $GLOBALS['wphx_schemas'] = array();

    /** @param mixed ...$args */
    function current_user_can(string $capability, ...$args): bool
    {
        $GLOBALS['wphx_checks'][] = $capability . ':' . implode(',', $args);
        return $capability === 'edit_post_meta' && ($args[0] ?? 0) === 10 && in_array($args[1] ?? '', $GLOBALS['wphx_writable'], true);
    }

    /** @return mixed */
    function get_metadata_raw(string $meta_type, int $object_id, string $meta_key = '', bool $single = false)
    {
        $GLOBALS['wphx_checks'][] = 'get_metadata_raw:' . $meta_type . ',' . $object_id . ',' . $meta_key . ',' . ($single ? 'single' : 'all');
        return $GLOBALS['wphx_rows'][$meta_key] ?? null;
    }

    /** @return mixed */
    function get_post_meta(int $post_id, string $key = '', bool $single = false)
    {
        $GLOBALS['wphx_checks'][] = 'get_post_meta:' . $post_id . ',' . $key . ',' . ($single ? 'single' : 'all');
        // What a post without a row reads: the registered default, unless a
        // default_post_metadata filter of another plugin returns another value.
        $defaults = array(
            '_probe_plugin_estimate' => -1,
            '_probe_plugin_owner' => 'nobody',
            '_probe_plugin_approved' => true,
            '_probe_plugin_reviewer' => ' nobody ',
            '_probe_plugin_desk' => '',
        );
        return array_key_exists($key, $GLOBALS['wphx_reads']) ? $GLOBALS['wphx_reads'][$key] : $defaults[$key];
    }

    /**
     * WordPress runs the sanitize callback that register_post_meta registered for the key.
     *
     * @param mixed $meta_value
     * @return mixed
     */
    function sanitize_meta(string $meta_key, $meta_value, string $object_type, string $object_subtype = '')
    {
        $GLOBALS['wphx_checks'][] = 'sanitize_meta:' . $meta_key . ',' . $object_type . ',' . $object_subtype;
        $method = 'meta_sanitize_probe_task_' . substr($meta_key, strlen('_probe_plugin_'));
        return \Acme\Probe\PrivateBridge::$method($meta_value);
    }

    /**
     * As WordPress answers for the values below: the type, an integer's range, and a string's enum.
     *
     * @param mixed $value
     * @param array<string, mixed> $schema
     * @return true|WP_Error
     */
    function rest_validate_value_from_schema($value, array $schema, string $param = '')
    {
        $GLOBALS['wphx_schemas'][] = $schema;
        switch ($schema['type']) {
            case 'boolean':
                $valid = in_array($value, array(true, false, '1', '0', 'true', 'false', 1, 0), true);
                break;
            case 'integer':
                $valid = (is_int($value) || (is_string($value) && (string) (int) $value === $value))
                    && (int) $value >= $schema['minimum'] && (int) $value <= $schema['maximum'];
                break;
            default:
                $valid = is_string($value) && (!isset($schema['enum']) || in_array($value, $schema['enum'], true));
        }
        return $valid ? true : new WP_Error();
    }

    /**
     * @param mixed $value
     * @param array<string, mixed> $schema
     * @return mixed
     */
    function rest_sanitize_value_from_schema($value, array $schema, string $param = '')
    {
        switch ($schema['type']) {
            case 'boolean':
                return in_array($value, array(true, '1', 'true', 1), true);
            case 'integer':
                return (int) $value;
            default:
                return (string) $value;
        }
    }

    function _doing_it_wrong(string $function, string $message, string $version): void
    {
        $GLOBALS['wphx_reports'][] = $function . ' ' . $version;
        if ($GLOBALS['wphx_report_mode'] === 'reenter') {
            $GLOBALS['wphx_nested'][] = \Acme\Probe\PrivateBridge::meta_sanitize_probe_task_estimate('again');
        }
        if ($GLOBALS['wphx_report_mode'] === 'throw') {
            throw new \RuntimeException('report refused');
        }
    }

    require $argv[1];

    use Acme\Probe\PrivateBridge;

    $events = static function (callable $call): array {
        $GLOBALS['wphx_events'] = array();
        $call();
        return $GLOBALS['wphx_events'];
    };

    // run-taxonomies.php: the bridge of a plugin whose only content is a taxonomy.
    if (isset($wphx_taxonomies_only)) {
        echo json_encode(array(
            'registeredTaxonomies' => $events(static function (): void {
                PrivateBridge::register_taxonomies();
            }),
            'activated' => $events(static function (): void {
                PrivateBridge::activate_post_types();
            }),
            'deactivated' => $events(static function (): void {
                PrivateBridge::deactivate_post_types();
            }),
            'methods' => get_class_methods(PrivateBridge::class),
        ), JSON_UNESCAPED_SLASHES);
        exit(0);
    }

    $sanitize = static function (string $method, $value): array {
        $GLOBALS['wphx_reports'] = array();
        \Stock\probe\Tasks::$calls = array();
        $result = PrivateBridge::$method($value);
        return array('value' => $result, 'type' => gettype($result), 'reports' => count($GLOBALS['wphx_reports']), 'calls' => \Stock\probe\Tasks::$calls);
    };

    $cases = array(
        'dueText' => array('meta_sanitize_probe_task_due', '  soon '),
        'dueEmpty' => array('meta_sanitize_probe_task_due', ''),
        'dueArray' => array('meta_sanitize_probe_task_due', array('soon')),
        'dueInt' => array('meta_sanitize_probe_task_due', 5),
        'dueNull' => array('meta_sanitize_probe_task_due', null),
        'doneTrue' => array('meta_sanitize_probe_task_done', true),
        'doneStoredTrue' => array('meta_sanitize_probe_task_done', '1'),
        'doneOne' => array('meta_sanitize_probe_task_done', 1),
        'doneFalse' => array('meta_sanitize_probe_task_done', false),
        'doneStoredFalse' => array('meta_sanitize_probe_task_done', ''),
        'doneZeroText' => array('meta_sanitize_probe_task_done', '0'),
        'doneZero' => array('meta_sanitize_probe_task_done', 0),
        'doneYes' => array('meta_sanitize_probe_task_done', 'yes'),
        'doneTwo' => array('meta_sanitize_probe_task_done', 2),
        'doneNull' => array('meta_sanitize_probe_task_done', null),
        'estimateInt' => array('meta_sanitize_probe_task_estimate', 7),
        'estimateText' => array('meta_sanitize_probe_task_estimate', '42'),
        'estimateNegativeText' => array('meta_sanitize_probe_task_estimate', '-3'),
        'estimateLargest' => array('meta_sanitize_probe_task_estimate', 2147483647),
        'estimateSmallest' => array('meta_sanitize_probe_task_estimate', -2147483648),
        'estimateTooLarge' => array('meta_sanitize_probe_task_estimate', 2147483648),
        'estimateTooLargeText' => array('meta_sanitize_probe_task_estimate', '2147483648'),
        'estimatePadded' => array('meta_sanitize_probe_task_estimate', '007'),
        'estimateSpaced' => array('meta_sanitize_probe_task_estimate', ' 5'),
        'estimateExponent' => array('meta_sanitize_probe_task_estimate', '1e3'),
        'estimateFloat' => array('meta_sanitize_probe_task_estimate', 2.0),
        'estimateBool' => array('meta_sanitize_probe_task_estimate', true),
        'estimateEmpty' => array('meta_sanitize_probe_task_estimate', ''),
        'pointsInt' => array('meta_sanitize_probe_task_points', 7),
        'pointsText' => array('meta_sanitize_probe_task_points', '-4'),
        'pointsResultTooLarge' => array('meta_sanitize_probe_task_points', 1073741824),
        'pointsResultSmallest' => array('meta_sanitize_probe_task_points', -1073741824),
        'pointsResultFloat' => array('meta_sanitize_probe_task_points', 5),
        'pointsResultHugeFloat' => array('meta_sanitize_probe_task_points', 6),
        'pointsNull' => array('meta_sanitize_probe_task_points', null),
        'pointsArray' => array('meta_sanitize_probe_task_points', array(7)),
        'pointsBool' => array('meta_sanitize_probe_task_points', true),
        'pointsFloat' => array('meta_sanitize_probe_task_points', 7.0),
        'pointsNotInt' => array('meta_sanitize_probe_task_points', 'many'),
        'shelfWord' => array('meta_sanitize_probe_task_shelf', 'fiction'),
        'shelfResultNoWord' => array('meta_sanitize_probe_task_shelf', 'non-fiction'),
        'shelfOtherWord' => array('meta_sanitize_probe_task_shelf', 'poetry'),
        'shelfOtherCase' => array('meta_sanitize_probe_task_shelf', 'Fiction'),
        'shelfSpace' => array('meta_sanitize_probe_task_shelf', 'fiction '),
        'shelfEmpty' => array('meta_sanitize_probe_task_shelf', ''),
        'shelfNull' => array('meta_sanitize_probe_task_shelf', null),
        'shelfTrue' => array('meta_sanitize_probe_task_shelf', true),
        'shelfArray' => array('meta_sanitize_probe_task_shelf', array('fiction')),
        'deskWord' => array('meta_sanitize_probe_task_desk', 'north'),
        'deskEmpty' => array('meta_sanitize_probe_task_desk', ''),
        'deskOtherWord' => array('meta_sanitize_probe_task_desk', 'south'),
        'deskNull' => array('meta_sanitize_probe_task_desk', null),
        'deskZero' => array('meta_sanitize_probe_task_desk', 0),
        'deskArray' => array('meta_sanitize_probe_task_desk', array('north')),
    );
    $sanitized = array();
    foreach ($cases as $name => $case) {
        $sanitized[$name] = $sanitize($case[0], $case[1]);
    }
    // A listener of the report that writes another wrong value gets the
    // default without a second report; a report that throws leaves the
    // flag clear, so the next wrong value is reported again.
    $GLOBALS['wphx_report_mode'] = 'reenter';
    $reentered = $sanitize('meta_sanitize_probe_task_estimate', 'many');
    $reentered['nested'] = $GLOBALS['wphx_nested'];
    $GLOBALS['wphx_report_mode'] = 'throw';
    $thrown = null;
    try {
        $sanitize('meta_sanitize_probe_task_estimate', 'many');
    } catch (\RuntimeException $error) {
        $thrown = $error->getMessage();
    }
    $GLOBALS['wphx_report_mode'] = 'record';
    $afterThrow = $sanitize('meta_sanitize_probe_task_estimate', 'many');

    // WordPress passes $allowed, $meta_key, $object_id, $user_id, $cap and $caps.
    $auth = static function (string $method, $allowed, $post, $user): array {
        $GLOBALS['wphx_checks'] = array();
        $result = PrivateBridge::$method($allowed, '_probe_plugin_due', $post, $user, 'edit_post_meta', array('edit_posts'));
        return array('allowed' => $result, 'checks' => $GLOBALS['wphx_checks']);
    };
    $authorized = array(
        'dueAdministrator' => $auth('meta_auth_probe_task_due', false, 10, 1),
        'dueEditor' => $auth('meta_auth_probe_task_due', false, 10, 2),
        'dueEditorOtherPost' => $auth('meta_auth_probe_task_due', false, 11, 2),
        'dueStranger' => $auth('meta_auth_probe_task_due', false, 10, 3),
        'dueStrangerAllowedSoFar' => $auth('meta_auth_probe_task_due', true, 10, 3),
        'dueVisitor' => $auth('meta_auth_probe_task_due', false, 10, 0),
        'dueEditorAsText' => $auth('meta_auth_probe_task_due', false, '10', '2'),
        'estimateAdministrator' => $auth('meta_auth_probe_task_estimate', false, 10, 1),
        'estimateEditor' => $auth('meta_auth_probe_task_estimate', false, 10, 2),
        'estimateStranger' => $auth('meta_auth_probe_task_estimate', false, 10, 3),
        // Only a positive int, or its canonical text, names a user or a post;
        // PHP would read true, array(1) and '1x' as user 1, and 0 or null as
        // the current post.
        'dueUserTrue' => $auth('meta_auth_probe_task_due', true, 10, true),
        'dueUserArray' => $auth('meta_auth_probe_task_due', true, 10, array(1)),
        'dueUserNull' => $auth('meta_auth_probe_task_due', true, 10, null),
        'dueUserTrailingText' => $auth('meta_auth_probe_task_due', true, 10, '1x'),
        'dueUserPadded' => $auth('meta_auth_probe_task_due', true, 10, '01'),
        'dueUserNegative' => $auth('meta_auth_probe_task_due', true, 10, -1),
        'duePostZero' => $auth('meta_auth_probe_task_due', true, 0, 1),
        'duePostNull' => $auth('meta_auth_probe_task_due', true, null, 1),
        'duePostFloat' => $auth('meta_auth_probe_task_due', true, 10.0, 1),
    );

    // rest_pre_insert_probe_task passes the prepared post and the request.
    $unchanged = static function ($prepared, $request, array $writable = array(), array $rows = array(), array $reads = array()): array {
        $GLOBALS['wphx_checks'] = array();
        $GLOBALS['wphx_schemas'] = array();
        $GLOBALS['wphx_writable'] = $writable;
        $GLOBALS['wphx_rows'] = $rows;
        $GLOBALS['wphx_reads'] = $reads;
        \Stock\probe\Tasks::$calls = array();
        $result = PrivateBridge::meta_rest_unchanged_probe_task($prepared, $request);
        return array(
            'same' => $result === $prepared,
            'meta' => $request instanceof WP_REST_Request ? $request->get_param('meta') : null,
            'checks' => $GLOBALS['wphx_checks'],
            'schemas' => $GLOBALS['wphx_schemas'],
            'calls' => \Stock\probe\Tasks::$calls,
        );
    };
    $post = static function (int $id): \stdClass {
        $prepared = new \stdClass();
        $prepared->ID = $id;
        return $prepared;
    };
    $update = static function (array $meta): WP_REST_Request {
        return new WP_REST_Request(array('id' => 10, 'meta' => $meta));
    };
    // A create's prepared post has no ID yet.
    $created = new \stdClass();
    $created->post_title = 'New';
    $filtered = array(
        'estimateDefault' => $unchanged($post(10), $update(array('_probe_plugin_estimate' => -1))),
        'estimateDefaultText' => $unchanged($post(10), $update(array('_probe_plugin_estimate' => '-1'))),
        'estimateChanged' => $unchanged($post(10), $update(array('_probe_plugin_estimate' => 3))),
        'estimateOutOfRange' => $unchanged($post(10), $update(array('_probe_plugin_estimate' => 3000000000))),
        'estimateNotInt' => $unchanged($post(10), $update(array('_probe_plugin_estimate' => 'many'))),
        'estimateNull' => $unchanged($post(10), $update(array('_probe_plugin_estimate' => null))),
        'estimateStoredRow' => $unchanged($post(10), $update(array('_probe_plugin_estimate' => -1)), array(), array('_probe_plugin_estimate' => array('7'))),
        'estimateWritable' => $unchanged($post(10), $update(array('_probe_plugin_estimate' => -1)), array('_probe_plugin_estimate')),
        // Another plugin's default_post_metadata filter makes the post read 4, and -1 would change that.
        'estimateFilteredDefault' => $unchanged($post(10), $update(array('_probe_plugin_estimate' => -1)), array(), array(), array('_probe_plugin_estimate' => 4)),
        // The default's text form is not the default.
        'approvedReadAsText' => $unchanged($post(10), $update(array('_probe_plugin_approved' => true)), array(), array(), array('_probe_plugin_approved' => '1')),
        'ownerTrimmed' => $unchanged($post(10), $update(array('_probe_plugin_owner' => ' nobody '))),
        'ownerChanged' => $unchanged($post(10), $update(array('_probe_plugin_owner' => 'somebody'))),
        'approvedDefault' => $unchanged($post(10), $update(array('_probe_plugin_approved' => true))),
        'approvedDefaultText' => $unchanged($post(10), $update(array('_probe_plugin_approved' => '1'))),
        'approvedChanged' => $unchanged($post(10), $update(array('_probe_plugin_approved' => false))),
        // The default ' nobody ' is one that the Haxe method trims, so no value stores it.
        'reviewerDefault' => $unchanged($post(10), $update(array('_probe_plugin_reviewer' => ' nobody '))),
        'reviewerTrimmed' => $unchanged($post(10), $update(array('_probe_plugin_reviewer' => 'nobody'))),
        'deskDefault' => $unchanged($post(10), $update(array('_probe_plugin_desk' => ''))),
        'deskChanged' => $unchanged($post(10), $update(array('_probe_plugin_desk' => 'north'))),
        'deskOtherWord' => $unchanged($post(10), $update(array('_probe_plugin_desk' => 'south'))),
        'everyValue' => $unchanged($post(10), $update(array(
            '_probe_plugin_due' => 'soon',
            '_probe_plugin_done' => false,
            '_probe_plugin_estimate' => -1,
            '_probe_plugin_points' => 0,
            '_probe_plugin_owner' => 'nobody',
            '_probe_plugin_approved' => false,
        ))),
        'withoutCapability' => $unchanged($post(10), $update(array('_probe_plugin_due' => '', '_probe_plugin_points' => 0))),
        'withoutMeta' => $unchanged($post(10), new WP_REST_Request(array('id' => 10, 'title' => 'Renamed'))),
        'create' => $unchanged($created, new WP_REST_Request(array('meta' => array('_probe_plugin_estimate' => -1)))),
        'postZero' => $unchanged($post(0), $update(array('_probe_plugin_estimate' => -1))),
        'earlierError' => $unchanged(new WP_Error(), $update(array('_probe_plugin_estimate' => -1))),
        'notRequest' => $unchanged($post(10), array('meta' => array('_probe_plugin_estimate' => -1))),
    );

    echo json_encode(array(
        'registeredTaxonomies' => $events(static function (): void {
            PrivateBridge::register_taxonomies();
        }),
        'registered' => $events(static function (): void {
            PrivateBridge::register_post_types();
        }),
        'activated' => $events(static function (): void {
            PrivateBridge::activate_post_types();
        }),
        'deactivated' => $events(static function (): void {
            PrivateBridge::deactivate_post_types();
        }),
        'sanitized' => $sanitized,
        'reentered' => $reentered,
        'thrown' => $thrown,
        'afterThrow' => $afterThrow,
        'authorized' => $authorized,
        'filtered' => $filtered,
    ), JSON_UNESCAPED_SLASHES);
}
"""


def content_type(name: str, hierarchical: bool, has_archive: bool, slug: str, supports: list[str] | bool, icon: str | None, plural: str,
                 parent: str | None) -> dict[str, object]:
    return {
        "register_post_type": name,
        "public": True,
        "show_in_rest": True,
        "hierarchical": hierarchical,
        "has_archive": has_archive,
        "rewrite": {"slug": slug},
        "supports": supports,
        "menu_icon": icon,
        "labels": 26 if parent is not None else 25,
        "name": plural,
        "parent_item_colon": parent,
    }


def content_meta(key: str, meta_type: str, label: str, default: object, field: str, show_in_rest: object = True) -> dict[str, object]:
    return {
        "register_post_meta": "probe_task " + key,
        "type": meta_type,
        "label": label,
        "single": True,
        "default": default,
        "show_in_rest": show_in_rest,
        "sanitize_callback": "meta_sanitize_probe_task_" + field,
        "auth_callback": "meta_auth_probe_task_" + field,
        "callable": True,
    }


def sanitized(value: object, reports: int = 0, calls: list[str] | None = None) -> dict[str, object]:
    php_type = {bool: "boolean", int: "integer", str: "string"}[type(value)]
    return {"value": value, "type": php_type, "reports": reports, "calls": [] if calls is None else calls}


# Hand-written from the plan in PrintContent.hx and the rules in
# PluginContentAdapter: each post type with its labels (one more for a
# hierarchical type), then each of its meta values; activation registers and
# flushes, deactivation unregisters and flushes. A String takes only a string,
# a Bool true, '1', 1, false, '', '0' or 0, an Int an int or its canonical
# decimal text within Haxe's range; anything else is reported once and stored
# as the default (-1 for estimate), as is a Haxe method's Int result outside
# Haxe's range. A Bool is stored as '1' or '0', which WordPress's REST schema
# accepts. The auth callbacks answer from the post and the user only, and
# only for a positive integer ID of each.
CONTENT_REGISTRATIONS = [
    content_type("probe_task", False, True, "task", ["title", "editor", "custom-fields"], "dashicons-list-view", "Tasks", None),
    content_meta("_probe_plugin_due", "string", "Due date", "", "due"),
    content_meta("_probe_plugin_done", "boolean", "Done", False, "done"),
    content_meta("_probe_plugin_estimate", "integer", "Estimate", -1, "estimate", {"schema": {"minimum": -2147483648, "maximum": 2147483647}}),
    content_meta("_probe_plugin_points", "integer", "Points", 0, "points", {"schema": {"minimum": -2147483648, "maximum": 2147483647}}),
    content_meta("_probe_plugin_owner", "string", "Owner", "nobody", "owner"),
    content_meta("_probe_plugin_approved", "boolean", "Approved", True, "approved"),
    content_meta("_probe_plugin_reviewer", "string", "Reviewer", " nobody ", "reviewer"),
    content_meta("_probe_plugin_shelf", "string", "Shelf", "fiction", "shelf", {"schema": {"enum": ["fiction", "non-fiction"]}}),
    content_meta("_probe_plugin_desk", "string", "Desk", "", "desk", {"schema": {"enum": ["", "north"]}}),
    # No editor feature: false, because WordPress gives an empty array title and editor.
    content_type("probe_note", True, False, "field-note", False, None, "Field notes", "Parent Field note:"),
]
def content_taxonomy(name: str, post_types: list[str], hierarchical: bool, slug: str, plural: str, labels: int, parent: str | None,
                     separate: str | None) -> dict[str, object]:
    return {
        "register_taxonomy": name,
        "post_types": post_types,
        "public": True,
        "hierarchical": hierarchical,
        "show_in_rest": True,
        "show_admin_column": True,
        "rewrite": {"slug": slug},
        "labels": labels,
        "name": plural,
        "parent_item": parent,
        "separate_items_with_commas": separate,
    }


# Each taxonomy with the post types it is attached to and the labels of its
# kind: a hierarchical one has a parent and no "separate with commas" (18
# labels), a flat one the reverse (19).
CONTENT_TAXONOMIES = [
    content_taxonomy("probe_topic", ["probe_task", "post"], True, "topic", "Topics", 18, "Parent Topic", None),
    content_taxonomy("probe_label", ["probe_note"], False, "label", "Labels", 19, None, "Separate labels with commas"),
]
# A plugin with one taxonomy of core's posts and no post type: the
# registration of the taxonomy, activation and deactivation, and no other
# method.
TAXONOMY_ONLY_TOPIC = content_taxonomy("probe_topic", ["post"], True, "topic", "Topics", 18, "Parent Topic", None)
TAXONOMY_ONLY_BEHAVIOR = {
    "registeredTaxonomies": [TAXONOMY_ONLY_TOPIC],
    "activated": [TAXONOMY_ONLY_TOPIC, {"flush_rewrite_rules": True}],
    "deactivated": [{"unregister_taxonomy": "probe_topic"}, {"flush_rewrite_rules": True}],
    "methods": ["register_taxonomies", "activate_post_types", "deactivate_post_types"],
}
CONTENT_BEHAVIOR = {
    "registeredTaxonomies": CONTENT_TAXONOMIES,
    "registered": CONTENT_REGISTRATIONS,
    # Taxonomies before post types, then the flush.
    "activated": [*CONTENT_TAXONOMIES, *CONTENT_REGISTRATIONS, {"flush_rewrite_rules": True}],
    "deactivated": [
        {"unregister_post_type": "probe_task"},
        {"unregister_post_type": "probe_note"},
        {"unregister_taxonomy": "probe_topic"},
        {"unregister_taxonomy": "probe_label"},
        {"flush_rewrite_rules": True},
    ],
    "sanitized": {
        "dueText": sanitized("soon", calls=["cleanDue(  soon )"]),
        "dueEmpty": sanitized("", calls=["cleanDue()"]),
        "dueArray": sanitized("", 1),
        "dueInt": sanitized("", 1),
        "dueNull": sanitized("", 1),
        "doneTrue": sanitized("1", calls=["keepDone(true)"]),
        "doneStoredTrue": sanitized("1", calls=["keepDone(true)"]),
        "doneOne": sanitized("1", calls=["keepDone(true)"]),
        "doneFalse": sanitized("0", calls=["keepDone(false)"]),
        "doneStoredFalse": sanitized("0", calls=["keepDone(false)"]),
        "doneZeroText": sanitized("0", calls=["keepDone(false)"]),
        "doneZero": sanitized("0", calls=["keepDone(false)"]),
        "doneYes": sanitized("0", 1),
        "doneTwo": sanitized("0", 1),
        "doneNull": sanitized("0", 1),
        "estimateInt": sanitized(7),
        "estimateText": sanitized(42),
        "estimateNegativeText": sanitized(-3),
        "estimateLargest": sanitized(2147483647),
        "estimateSmallest": sanitized(-2147483648),
        "estimateTooLarge": sanitized(-1, 1),
        "estimateTooLargeText": sanitized(-1, 1),
        "estimatePadded": sanitized(-1, 1),
        "estimateSpaced": sanitized(-1, 1),
        "estimateExponent": sanitized(-1, 1),
        "estimateFloat": sanitized(-1, 1),
        "estimateBool": sanitized(-1, 1),
        "estimateEmpty": sanitized(-1, 1),
        "pointsInt": sanitized(14, calls=["scorePoints(7)"]),
        "pointsText": sanitized(-8, calls=["scorePoints(-4)"]),
        "pointsResultTooLarge": sanitized(0, 1, ["scorePoints(1073741824)"]),
        "pointsResultSmallest": sanitized(-2147483648, calls=["scorePoints(-1073741824)"]),
        "pointsResultFloat": sanitized(0, 1, ["scorePoints(5)"]),
        "pointsResultHugeFloat": sanitized(0, 1, ["scorePoints(6)"]),
        "pointsNull": sanitized(0, 1),
        "pointsArray": sanitized(0, 1),
        "pointsBool": sanitized(0, 1),
        "pointsFloat": sanitized(0, 1),
        "pointsNotInt": sanitized(0, 1),
        # A closed set takes exactly its words, in their letter case and without other spaces, from the plugin's method too.
        "shelfWord": sanitized("fiction", calls=["cleanShelf(fiction)"]),
        "shelfResultNoWord": sanitized("fiction", 1, ["cleanShelf(non-fiction)"]),
        "shelfOtherWord": sanitized("fiction", 1),
        "shelfOtherCase": sanitized("fiction", 1),
        "shelfSpace": sanitized("fiction", 1),
        "shelfEmpty": sanitized("fiction", 1),
        "shelfNull": sanitized("fiction", 1),
        "shelfTrue": sanitized("fiction", 1),
        "shelfArray": sanitized("fiction", 1),
        "deskWord": sanitized("north"),
        "deskEmpty": sanitized(""),
        "deskOtherWord": sanitized("", 1),
        "deskNull": sanitized("", 1),
        "deskZero": sanitized("", 1),
        "deskArray": sanitized("", 1),
    },
    "reentered": {**sanitized(-1, 1), "nested": [-1]},
    "thrown": "report refused",
    "afterThrow": sanitized(-1, 1),
    "authorized": {
        "dueAdministrator": {"allowed": True, "checks": ["1:edit_post:10"]},
        "dueEditor": {"allowed": True, "checks": ["2:edit_post:10"]},
        "dueEditorOtherPost": {"allowed": False, "checks": ["2:edit_post:11"]},
        "dueStranger": {"allowed": False, "checks": ["3:edit_post:10"]},
        "dueStrangerAllowedSoFar": {"allowed": False, "checks": ["3:edit_post:10"]},
        # A visitor is user 0, which names no user.
        "dueVisitor": {"allowed": False, "checks": []},
        "dueEditorAsText": {"allowed": True, "checks": ["2:edit_post:10"]},
        "estimateAdministrator": {"allowed": True, "checks": ["1:edit_post:10", "1:manage_options"]},
        "estimateEditor": {"allowed": False, "checks": ["2:edit_post:10", "2:manage_options"]},
        "estimateStranger": {"allowed": False, "checks": ["3:edit_post:10"]},
        "dueUserTrue": {"allowed": False, "checks": []},
        "dueUserArray": {"allowed": False, "checks": []},
        "dueUserNull": {"allowed": False, "checks": []},
        "dueUserTrailingText": {"allowed": False, "checks": []},
        "dueUserPadded": {"allowed": False, "checks": []},
        "dueUserNegative": {"allowed": False, "checks": []},
        "duePostZero": {"allowed": False, "checks": []},
        "duePostNull": {"allowed": False, "checks": []},
        "duePostFloat": {"allowed": False, "checks": []},
    },
}


INT_SCHEMA = {"type": "integer", "minimum": -2147483648, "maximum": 2147483647}


def kept(meta: object, checks: list[str], schemas: list[object] | None = None, calls: list[str] | None = None) -> dict[str, object]:
    """What the REST update filter leaves: the request's meta, the WordPress calls it made, the schemas it validated against, the Haxe sanitize calls."""
    return {"same": True, "meta": meta, "checks": checks, "schemas": [] if schemas is None else schemas, "calls": [] if calls is None else calls}


def asked(key: str) -> list[str]:
    """The checks of a value that needs a capability: whether the user may write it, then, when not, the post's stored rows."""
    return [f"edit_post_meta:10,{key}", f"get_metadata_raw:post,10,{key},all"]


def read(key: str) -> list[str]:
    """Without a row: what the post reads, which must be the registered default."""
    return asked(key) + [f"get_post_meta:10,{key},single"]


def compared(key: str) -> list[str]:
    """After those checks and a valid value: the value sanitized, as the REST API sanitizes it before it compares."""
    return read(key) + [f"sanitize_meta:{key},post,probe_task"]


ESTIMATE, OWNER, APPROVED, REVIEWER = "_probe_plugin_estimate", "_probe_plugin_owner", "_probe_plugin_approved", "_probe_plugin_reviewer"
DESK = "_probe_plugin_desk"
DESK_SCHEMA = {"type": "string", "enum": ["", "north"]}
LEFT_OUT = ["set_param:meta"]

# Hand-written from WordPress's rule for a REST meta update, which skips the
# auth check for a value that would store what the stored row holds: the
# value sanitized (rest_sanitize_value_from_schema, then the meta's sanitize
# callback) and as text, against the row's text
# (WP_REST_Meta_Fields::is_meta_value_same_as_stored_value). For a post
# without a row the REST API shows the registered default (get_value), and
# the filter of a post type's REST updates applies the same test with the
# default as a row would hold it ('1' or '0' for a Bool), not sanitized, as
# WordPress does not sanitize the row: so a default that the field's method
# changes is never left out. It does so only for a value that needs a
# capability the user lacks (edit_post_meta), when the post stores no row,
# when the post reads the registered default (another plugin's
# default_post_metadata filter could change what it reads), and when the
# field's REST schema accepts the value. Values that need no
# capability, a create (no post ID yet), an earlier filter's error and a
# request without meta are left as they are, without a check.
CONTENT_FILTERED = {
    "estimateDefault": kept([], compared(ESTIMATE) + LEFT_OUT, [INT_SCHEMA]),
    # The REST API reads "-1" as the integer -1.
    "estimateDefaultText": kept([], compared(ESTIMATE) + LEFT_OUT, [INT_SCHEMA]),
    "estimateChanged": kept({ESTIMATE: 3}, compared(ESTIMATE), [INT_SCHEMA]),
    # Values that the schema refuses stay, and the REST API answers 400 for them.
    "estimateOutOfRange": kept({ESTIMATE: 3000000000}, read(ESTIMATE), [INT_SCHEMA]),
    "estimateNotInt": kept({ESTIMATE: "many"}, read(ESTIMATE), [INT_SCHEMA]),
    # null deletes the row, which asks delete_post_meta.
    "estimateNull": kept({ESTIMATE: None}, read(ESTIMATE), [INT_SCHEMA]),
    # Over a stored row, WordPress's own rule decides.
    "estimateStoredRow": kept({ESTIMATE: -1}, asked(ESTIMATE)),
    "estimateWritable": kept({ESTIMATE: -1}, [f"edit_post_meta:10,{ESTIMATE}"]),
    # When the post reads anything but the registered default, the default is a change, and WordPress decides.
    "estimateFilteredDefault": kept({ESTIMATE: -1}, read(ESTIMATE)),
    "approvedReadAsText": kept({APPROVED: True}, read(APPROVED)),
    # The Haxe method trims the value to the default, which WordPress would not write over a row of it either.
    "ownerTrimmed": kept([], compared(OWNER) + LEFT_OUT, [{"type": "string"}], ["cleanDue( nobody )"]),
    "ownerChanged": kept({OWNER: "somebody"}, compared(OWNER), [{"type": "string"}], ["cleanDue(somebody)"]),
    # The post reads ' nobody ', which no value stores, as the method trims it:
    # 'nobody' is a change, and the default itself stays for WordPress to refuse.
    "reviewerDefault": kept({REVIEWER: " nobody "}, compared(REVIEWER), [{"type": "string"}], ["cleanDue( nobody )"]),
    "reviewerTrimmed": kept({REVIEWER: "nobody"}, compared(REVIEWER), [{"type": "string"}], ["cleanDue(nobody)"]),
    # A Bool is compared as WordPress stores it, '1' or '0'.
    "approvedDefault": kept([], compared(APPROVED) + LEFT_OUT, [{"type": "boolean"}]),
    "approvedDefaultText": kept([], compared(APPROVED) + LEFT_OUT, [{"type": "boolean"}]),
    "approvedChanged": kept({APPROVED: False}, compared(APPROVED), [{"type": "boolean"}]),
    # A closed set is checked against its words, so another word stays, and the REST API answers 400 for it.
    "deskDefault": kept([], compared(DESK) + LEFT_OUT, [DESK_SCHEMA]),
    "deskChanged": kept({DESK: "north"}, compared(DESK), [DESK_SCHEMA]),
    "deskOtherWord": kept({DESK: "south"}, read(DESK), [DESK_SCHEMA]),
    # Every value of the post, as the block editor sends them: only the unchanged values that need a capability are left out.
    "everyValue": kept(
        {"_probe_plugin_due": "soon", "_probe_plugin_done": False, "_probe_plugin_points": 0, APPROVED: False},
        compared(ESTIMATE) + compared(OWNER) + compared(APPROVED) + LEFT_OUT,
        [INT_SCHEMA, {"type": "string"}, {"type": "boolean"}],
        ["cleanDue(nobody)"],
    ),
    "withoutCapability": kept({"_probe_plugin_due": "", "_probe_plugin_points": 0}, []),
    "withoutMeta": kept(None, []),
    "create": kept({ESTIMATE: -1}, []),
    "postZero": kept({ESTIMATE: -1}, []),
    "earlierError": kept({ESTIMATE: -1}, []),
    "notRequest": kept(None, []),
}
CONTENT_BEHAVIOR["filtered"] = CONTENT_FILTERED


def check_content_adapter(scratch: Path) -> None:
    printed = subprocess.run(
        [
            "haxe",
            "-cp",
            str(PACKAGE / "src"),
            *API_PATHS,
            "-cp",
            str(REPOSITORY / "compiler/reflaxe.php/src"),
            "-cp",
            str(REPOSITORY / "compiler/wordpress/src"),
            "-cp",
            str(REPOSITORY / "packages/hxx/src"),
            "-cp",
            str(PACKAGE / "test/content-adapter/src"),
            "-main",
            "contentadapter.PrintContent",
            "--interp",
        ],
        text=True,
        capture_output=True,
        check=False,
    )
    expected = (PACKAGE / "test/content-adapter/expected/ContentAdapter.php.txt").read_text(encoding="utf-8")
    if printed.returncode != 0 or printed.stdout != expected:
        raise SystemExit(f"generated post type adapters differ from the reviewed PHP:\n{printed.stdout}{printed.stderr}")
    bridge_source, separator, rest = printed.stdout.partition("}\n<?php")
    if not separator:
        raise SystemExit("post type adapter output has no registration file")
    _, separator, taxonomy_only = rest.partition("// A plugin with a taxonomy and no post type\n\n")
    taxonomy_bridge, _, _registrations = taxonomy_only.partition("}\n<?php")
    if not separator:
        raise SystemExit("post type adapter output has no plugin with a taxonomy only")
    adapters = scratch / "content-adapters"
    adapters.mkdir()
    (adapters / "PrivateBridge.php").write_text(bridge_source + "}\n", encoding="utf-8")
    (adapters / "TaxonomyBridge.php").write_text(taxonomy_bridge + "}\n", encoding="utf-8")
    (adapters / "run-content.php").write_text(CONTENT_RUNNER, encoding="utf-8")
    (adapters / "run-taxonomies.php").write_text(
        "<?php\ndeclare(strict_types=1);\n$wphx_taxonomies_only = true;\nrequire __DIR__ . '/run-content.php';\n", encoding="utf-8"
    )
    check_php_runs(adapters, ["run-content.php", "PrivateBridge.php"], CONTENT_BEHAVIOR, "generated post type adapters")
    check_php_runs(adapters, ["run-taxonomies.php", "TaxonomyBridge.php"], TAXONOMY_ONLY_BEHAVIOR, "generated taxonomy adapters")


def check_settings_adapter(scratch: Path) -> None:
    printed = subprocess.run(
        [
            "haxe",
            "-cp",
            str(PACKAGE / "src"),
            *API_PATHS,
            "-cp",
            str(REPOSITORY / "compiler/reflaxe.php/src"),
            "-cp",
            str(REPOSITORY / "compiler/wordpress/src"),
            "-cp",
            str(REPOSITORY / "packages/hxx/src"),
            "-cp",
            str(PACKAGE / "test/settings-adapter/src"),
            "-main",
            "settingsadapter.PrintSettings",
            "--interp",
        ],
        text=True,
        capture_output=True,
        check=False,
    )
    expected = (PACKAGE / "test/settings-adapter/expected/SettingsAdapter.php.txt").read_text(encoding="utf-8")
    if printed.returncode != 0 or printed.stdout != expected:
        raise SystemExit(f"generated settings adapters differ from the hand-written PHP:\n{printed.stdout}{printed.stderr}")
    bridge_source, separator, _registrations = printed.stdout.partition("}\n<?php")
    if not separator:
        raise SystemExit("settings adapter output has no registration file")
    bridge = scratch / "SettingsBridge.php"
    bridge.write_text(bridge_source + "}\n", encoding="utf-8")
    runner = scratch / "run-settings.php"
    runner.write_text(SETTINGS_RUNNER, encoding="utf-8")
    for mode, errors in (("with-errors", SETTINGS_ERRORS), ("without-errors", [])):
        executed = subprocess.run(["php", str(runner), str(bridge), mode], text=True, capture_output=True, check=False)
        expected = {**SETTINGS_BEHAVIOR, "errors": errors}
        if executed.returncode != 0 or executed.stderr or json.loads(executed.stdout) != expected:
            raise SystemExit(f"generated settings adapters behaved unexpectedly ({mode}):\n{executed.stdout}{executed.stderr}")


# Runs the generated admin notice methods (test/settings-adapter/expected/NoticeAdapter.php.txt)
# against recording stand-ins for the WordPress functions they call, as WordPress fires
# admin_notices: each method in registration order. argv: the bridge file, then the scenario.
# The stand-in message functions record the settings they get and return the scenario's message.
NOTICE_RUNNER = r"""<?php
declare(strict_types=1);

namespace {
	$scenario = $argv[2];
	$GLOBALS['wphx_events'] = [];
	$GLOBALS['wphx_can'] = $scenario !== 'subscriber-dashboard';
	$GLOBALS['wphx_screen'] = [
		'administrator-dashboard' => 'dashboard',
		'subscriber-dashboard' => 'dashboard',
		'administrator-plugins' => 'plugins',
		'administrator-settings' => 'settings_page_probe-plugin',
		'no-screen' => null,
		'no-screen-api' => 'dashboard',
		'empty-messages' => 'dashboard',
		'option-not-string' => 'dashboard',
	][$scenario];
	$GLOBALS['wphx_options'] = ['probe_plugin_account' => $scenario === 'option-not-string' ? ['acme'] : 'acme'];
	$GLOBALS['wphx_messages'] = $scenario === 'empty-messages'
		? ['missingKey' => '', 'connected' => '', 'sync_ready' => null]
		: ['missingKey' => '<script>alert(1)</script> & "key"', 'connected' => '<strong>Ada</strong>', 'sync_ready' => 'Sync is ready.'];
	// Outside the admin WordPress has no screen API; the notice that names screens then shows nothing.
	if ($scenario !== 'no-screen-api') {
		function get_current_screen() {
			$id = $GLOBALS['wphx_screen'];
			return $id === null ? null : (object) ['id' => $id];
		}
	}
	function current_user_can(string $capability): bool {
		$GLOBALS['wphx_events'][] = 'can ' . $capability;
		return $GLOBALS['wphx_can'];
	}
	function get_option(string $name, $default) {
		return $GLOBALS['wphx_options'][$name] ?? $default;
	}
	function esc_html(string $text): string {
		return htmlspecialchars($text, ENT_QUOTES, 'UTF-8');
	}
	function wp_admin_notice(string $message, array $args): void {
		$GLOBALS['wphx_events'][] = ['notice', $message, $args];
	}
}

namespace Private\probe {
	final class SyncSettings {
		public $account;

		public function __construct($account) {
			$this->account = $account;
		}
	}

	final class Sync {
		public static function missingKey($settings) {
			$GLOBALS['wphx_events'][] = 'missingKey ' . $settings->account;
			return $GLOBALS['wphx_messages']['missingKey'];
		}

		public static function sync_ready() {
			$GLOBALS['wphx_events'][] = 'sync_ready';
			return $GLOBALS['wphx_messages']['sync_ready'];
		}
	}
}

namespace Acme\Probe\Markup {
	final class SyncNotice {
		public static function connected(array $settings): string {
			$GLOBALS['wphx_events'][] = 'connected ' . $settings['account'];
			return $GLOBALS['wphx_messages']['connected'];
		}
	}
}

namespace {
	require $argv[1];
	foreach (['notice_missing_key', 'notice_connected', 'notice_sync_ready'] as $method) {
		\Acme\Probe\PrivateBridge::$method();
	}
	echo json_encode($GLOBALS['wphx_events']);
}
"""

# Written by hand: the warning notice shows only to a user who can manage options on the
# Dashboard or the settings page, and its message function runs only then; text is escaped
# with esc_html, and the server HXX message is passed on as it is; an empty or null message
# shows nothing; a stored value of another type reads as the setting's default.
MISSING_KEY = ["notice", "&lt;script&gt;alert(1)&lt;/script&gt; &amp; &quot;key&quot;",
               {"type": "warning", "dismissible": True, "id": "probe-plugin-missing-key"}]
CONNECTED = ["notice", "<strong>Ada</strong>", {"type": "success", "dismissible": False, "id": "probe-plugin-connected"}]
SYNC_READY = ["notice", "Sync is ready.", {"type": "info", "dismissible": False, "id": "probe-plugin-sync-ready"}]
NOT_SHOWN_HERE = ["can manage_options", "connected acme", CONNECTED, "sync_ready", SYNC_READY]
NOTICE_BEHAVIOR = {
    "administrator-dashboard": ["can manage_options", "missingKey acme", MISSING_KEY, "connected acme", CONNECTED, "sync_ready", SYNC_READY],
    "administrator-settings": ["can manage_options", "missingKey acme", MISSING_KEY, "connected acme", CONNECTED, "sync_ready", SYNC_READY],
    "subscriber-dashboard": NOT_SHOWN_HERE,
    "administrator-plugins": NOT_SHOWN_HERE,
    "no-screen": NOT_SHOWN_HERE,
    "no-screen-api": NOT_SHOWN_HERE,
    "empty-messages": ["can manage_options", "missingKey acme", "connected acme", "sync_ready"],
    "option-not-string": ["can manage_options", "missingKey ", MISSING_KEY, "connected ", CONNECTED, "sync_ready", SYNC_READY],
}


def check_notice_adapter(scratch: Path) -> None:
    printed = subprocess.run(
        [
            "haxe",
            "-cp",
            str(PACKAGE / "src"),
            *API_PATHS,
            "-cp",
            str(REPOSITORY / "compiler/reflaxe.php/src"),
            "-cp",
            str(REPOSITORY / "compiler/wordpress/src"),
            "-cp",
            str(REPOSITORY / "packages/hxx/src"),
            "-cp",
            str(PACKAGE / "test/settings-adapter/src"),
            "-main",
            "settingsadapter.PrintNotices",
            "--interp",
        ],
        text=True,
        capture_output=True,
        check=False,
    )
    expected = (PACKAGE / "test/settings-adapter/expected/NoticeAdapter.php.txt").read_text(encoding="utf-8")
    if printed.returncode != 0 or printed.stdout != expected:
        raise SystemExit(f"generated admin notice methods differ from the hand-written PHP:\n{printed.stdout}{printed.stderr}")
    bridge_source, separator, _registrations = printed.stdout.partition("}\n<?php")
    if not separator:
        raise SystemExit("admin notice output has no registration file")
    bridge = scratch / "NoticeBridge.php"
    bridge.write_text(bridge_source + "}\n", encoding="utf-8")
    runner = scratch / "run-notices.php"
    runner.write_text(NOTICE_RUNNER, encoding="utf-8")
    for scenario, events in NOTICE_BEHAVIOR.items():
        executed = subprocess.run(["php", str(runner), str(bridge), scenario], text=True, capture_output=True, check=False)
        if executed.returncode != 0 or executed.stderr or json.loads(executed.stdout) != events:
            raise SystemExit(f"generated admin notice methods behaved unexpectedly ({scenario}):\n{executed.stdout}{executed.stderr}")


# Runs one generated uninstall.php against recording stand-ins for the
# WordPress functions it calls, as WordPress 7.0 uninstall_plugin() does:
# it defines WP_UNINSTALL_PLUGIN and includes the file inside a function.
# argv: the plugin directory, then the scenario. The stand-in runtime.php
# returns whether the private runtime starts; PrivateBridge::cleanup records
# the site it runs on and throws on site 3 in the "throws" scenario.
UNINSTALL_RUNNER = r"""<?php
declare(strict_types=1);

$plugin = $argv[1];
$scenario = $argv[2];
$GLOBALS['wphx_events'] = array();
$GLOBALS['wphx_site'] = 1;
$GLOBALS['wphx_depth'] = 0;
$GLOBALS['wphx_max_depth'] = 0;
$GLOBALS['wphx_page_requests'] = array();
$GLOBALS['wphx_runtime_starts'] = $scenario !== 'no-runtime';
$GLOBALS['wphx_throw_on'] = $scenario === 'throws' ? 3 : 0;
$network = array(
    'single' => array(), 'no-runtime' => array(), 'outside' => array(), 'copy' => array(),
    'network' => range(1, 201), 'throws' => range(1, 5), 'copy-on-site-2' => range(1, 3), 'part' => range(1, 3),
);
$GLOBALS['wphx_sites'] = $network[$scenario];
$log = tempnam(sys_get_temp_dir(), 'wphx-uninstall-log');
ini_set('error_log', $log);

function is_multisite(): bool
{
    return $GLOBALS['wphx_sites'] !== array();
}

/** @param array<string, mixed> $args */
function get_sites(array $args): array
{
    $GLOBALS['wphx_page_requests'][] = $args;
    return array_slice($GLOBALS['wphx_sites'], $args['offset'], $args['number']);
}

function switch_to_blog(int $site): bool
{
    $GLOBALS['wphx_events'][] = 'switch ' . $site;
    $GLOBALS['wphx_site'] = $site;
    $GLOBALS['wphx_depth']++;
    $GLOBALS['wphx_max_depth'] = max($GLOBALS['wphx_max_depth'], $GLOBALS['wphx_depth']);
    return true;
}

function restore_current_blog(): bool
{
    $GLOBALS['wphx_events'][] = 'restore';
    $GLOBALS['wphx_site'] = 1;
    $GLOBALS['wphx_depth']--;
    return true;
}

function plugin_basename(string $file): string
{
    return $GLOBALS['scenario'] === 'part' ? 'probe-plugin/includes/part' : 'probe-plugin';
}

/** @return array<string, array<string, string>> */
function get_plugins(): array
{
    return array('akismet/akismet.php' => array(), 'probe-plugin/probe-plugin.php' => array(), 'probe-plugin-1/probe-plugin.php' => array(), 'hello.php' => array());
}

/** Every plugin is active on every site, but the copy only as the scenario says. */
function is_plugin_active(string $plugin): bool
{
    return $plugin !== 'probe-plugin-1/probe-plugin.php'
        || $GLOBALS['scenario'] === 'copy'
        || ($GLOBALS['scenario'] === 'copy-on-site-2' && $GLOBALS['wphx_site'] === 2);
}

function delete_option(string $option): bool
{
    $GLOBALS['wphx_events'][] = 'delete ' . $option . '@' . $GLOBALS['wphx_site'];
    return true;
}

function wphx_uninstall(string $file): void
{
    include $file;
}

if ($scenario !== 'outside') {
    define('WP_UNINSTALL_PLUGIN', 'probe-plugin/probe-plugin.php');
}
$exception = null;
try {
    wphx_uninstall($plugin . '/uninstall.php');
} catch (\Throwable $error) {
    $exception = $error->getMessage();
}
$events = $GLOBALS['wphx_events'];
$sites = array();
foreach ($events as $event) {
    if (strpos($event, 'switch ') === 0) {
        $sites[] = (int) substr($event, 7);
    }
}
echo json_encode(array(
    // Sites visited in order; on a network, the events of the first and last visited site.
    'visited' => $sites,
    'events' => count($sites) > 5 ? array_merge(array_slice($events, 0, 6), array('...'), array_slice($events, -5)) : $events,
    'pageRequests' => $GLOBALS['wphx_page_requests'],
    'maxDepth' => $GLOBALS['wphx_max_depth'],
    'depthAfter' => $GLOBALS['wphx_depth'],
    'bridgeLoaded' => class_exists('Acme\\Probe\\PrivateBridge', false),
    'exception' => $exception,
    'log' => preg_replace('/^\[[^\]]*\] /m', '', trim((string) file_get_contents($log))),
), JSON_UNESCAPED_SLASHES), "\n";
"""

UNINSTALL_RUNTIME = "<?php\n$GLOBALS['wphx_events'][] = 'runtime';\nreturn $GLOBALS['wphx_runtime_starts'];\n"

UNINSTALL_BRIDGE = r"""<?php
declare(strict_types=1);

namespace Acme\Probe;

final class PrivateBridge
{
    public static function cleanup(): void
    {
        $GLOBALS['wphx_events'][] = 'cleanup@' . $GLOBALS['wphx_site'];
        if ($GLOBALS['wphx_site'] === $GLOBALS['wphx_throw_on']) {
            throw new \RuntimeException('cleanup failed on site 3');
        }
    }
}
"""

# get_sites() arguments of one page: every network, IDs only, 100 at a time.
def site_page(offset: int) -> dict[str, object]:
    return {"fields": "ids", "number": 100, "offset": offset, "network_id": 0, "update_site_meta_cache": False}


def site_events(site: int, cleanup: bool) -> list[str]:
    deletes = [f"delete probe_plugin_footer@{site}", f"delete probe_plugin_show_time@{site}"]
    return [f"switch {site}", *([f"cleanup@{site}"] if cleanup else []), *deletes, "restore"]


NO_RUNTIME_LOG = (
    "WPHX5207 Probe Plugin (probe-plugin) did not run its uninstall callback probe.Setup.cleanup: its Haxe runtime "
    "cannot start on this site. Its settings options are deleted all the same."
)

# (file printed first, second or third by PrintUninstall, scenario) -> hand-written behavior.
UNINSTALL_BEHAVIOR: dict[tuple[int, str], dict[str, object]] = {
    # A single site: the callback, then each option of the settings, on the current site.
    (0, "single"): {
        "visited": [],
        "events": ["runtime", "cleanup@1", "delete probe_plugin_footer@1", "delete probe_plugin_show_time@1"],
        "pageRequests": [],
        "maxDepth": 0,
        "depthAfter": 0,
        "bridgeLoaded": True,
        "exception": None,
        "log": "",
    },
    # 201 sites: three pages of IDs and an empty fourth; each site switched to and back.
    (0, "network"): {
        "visited": list(range(1, 202)),
        "events": ["runtime", *site_events(1, True), "...", *site_events(201, True)],
        "pageRequests": [site_page(0), site_page(100), site_page(200), site_page(300)],
        "maxDepth": 1,
        "depthAfter": 0,
        "bridgeLoaded": True,
        "exception": None,
        "log": "",
    },
    # The callback throws on site 3: the file switches back, and the exception stops the uninstall.
    (0, "throws"): {
        "visited": [1, 2, 3],
        "events": ["runtime", *site_events(1, True), *site_events(2, True), "switch 3", "cleanup@3", "restore"],
        "pageRequests": [site_page(0)],
        "maxDepth": 1,
        "depthAfter": 0,
        "bridgeLoaded": True,
        "exception": "cleanup failed on site 3",
        "log": "",
    },
    # The runtime cannot start: the options are deleted, the callback is skipped and logged.
    (0, "no-runtime"): {
        "visited": [],
        "events": ["runtime", "delete probe_plugin_footer@1", "delete probe_plugin_show_time@1"],
        "pageRequests": [],
        "maxDepth": 0,
        "depthAfter": 0,
        "bridgeLoaded": False,
        "exception": None,
        "log": NO_RUNTIME_LOG,
    },
    # Another copy of the plugin is active: its data stays, and its code, which is loaded, is not loaded again.
    (0, "copy"): {
        "visited": [],
        "events": [],
        "pageRequests": [],
        "maxDepth": 0,
        "depthAfter": 0,
        "bridgeLoaded": False,
        "exception": None,
        "log": "",
    },
    # Another copy is active on site 2 only: that site keeps its data.
    (0, "copy-on-site-2"): {
        "visited": [1, 2, 3],
        "events": ["runtime", *site_events(1, True), "switch 2", "restore", *site_events(3, True)],
        "pageRequests": [site_page(0), site_page(100)],
        "maxDepth": 1,
        "depthAfter": 0,
        "bridgeLoaded": True,
        "exception": None,
        "log": "",
    },
    # The plugin is a part of a plugin whose main file has the same name: that plugin is not another copy.
    (0, "part"): {
        "visited": [1, 2, 3],
        "events": ["runtime", *site_events(1, True), *site_events(2, True), *site_events(3, True)],
        "pageRequests": [site_page(0), site_page(100)],
        "maxDepth": 1,
        "depthAfter": 0,
        "bridgeLoaded": True,
        "exception": None,
        "log": "",
    },
    # Included outside uninstall_plugin(): nothing happens.
    (0, "outside"): {
        "visited": [],
        "events": [],
        "pageRequests": [],
        "maxDepth": 0,
        "depthAfter": 0,
        "bridgeLoaded": False,
        "exception": None,
        "log": "",
    },
    # Without an uninstall callback, the file never starts the runtime.
    (1, "single"): {
        "visited": [],
        "events": ["delete probe_plugin_footer@1", "delete probe_plugin_show_time@1"],
        "pageRequests": [],
        "maxDepth": 0,
        "depthAfter": 0,
        "bridgeLoaded": False,
        "exception": None,
        "log": "",
    },
    (1, "copy"): {
        "visited": [],
        "events": [],
        "pageRequests": [],
        "maxDepth": 0,
        "depthAfter": 0,
        "bridgeLoaded": False,
        "exception": None,
        "log": "",
    },
    # Keeping the data: only the callback runs, on each site.
    (2, "throws"): {
        "visited": [1, 2, 3],
        "events": ["runtime", "switch 1", "cleanup@1", "restore", "switch 2", "cleanup@2", "restore", "switch 3", "cleanup@3", "restore"],
        "pageRequests": [site_page(0)],
        "maxDepth": 1,
        "depthAfter": 0,
        "bridgeLoaded": True,
        "exception": "cleanup failed on site 3",
        "log": "",
    },
    (2, "no-runtime"): {
        "visited": [],
        "events": ["runtime"],
        "pageRequests": [],
        "maxDepth": 0,
        "depthAfter": 0,
        "bridgeLoaded": False,
        "exception": None,
        "log": "WPHX5207 Probe Plugin (probe-plugin) did not run its uninstall callback probe.Setup.cleanup: its Haxe "
        "runtime cannot start on this site.",
    },
}


def check_uninstall_adapter(scratch: Path) -> None:
    """The generated uninstall.php files are the hand-written ones and clean up as UNINSTALL_BEHAVIOR says."""
    printed = subprocess.run(
        [
            "haxe",
            "-cp",
            str(PACKAGE / "src"),
            *API_PATHS,
            "-cp",
            str(REPOSITORY / "compiler/reflaxe.php/src"),
            "-cp",
            str(REPOSITORY / "compiler/wordpress/src"),
            "-cp",
            str(REPOSITORY / "packages/hxx/src"),
            "-cp",
            str(PACKAGE / "test/uninstall-adapter/src"),
            "-main",
            "uninstalladapter.PrintUninstall",
            "--interp",
        ],
        text=True,
        capture_output=True,
        check=False,
    )
    expected = (PACKAGE / "test/uninstall-adapter/expected/uninstall.php.txt").read_text(encoding="utf-8")
    if printed.returncode != 0 or printed.stdout != expected:
        raise SystemExit(f"generated uninstall.php differs from the hand-written PHP:\n{printed.stdout}{printed.stderr}")
    files = ["<?php" + part.split("// no settings", 1)[0] for part in printed.stdout.split("<?php")[1:]]
    runner = scratch / "run-uninstall.php"
    runner.write_text(UNINSTALL_RUNNER, encoding="utf-8")
    for (index, scenario), behavior in UNINSTALL_BEHAVIOR.items():
        plugin = scratch / f"uninstall-{index}-{scenario}"
        (plugin / "includes").mkdir(parents=True)
        (plugin / "uninstall.php").write_text(files[index], encoding="utf-8")
        (plugin / "includes/runtime.php").write_text(UNINSTALL_RUNTIME, encoding="utf-8")
        (plugin / "includes/PrivateBridge.php").write_text(UNINSTALL_BRIDGE, encoding="utf-8")
        executed = subprocess.run(["php", str(runner), str(plugin), scenario], text=True, capture_output=True, check=False)
        if executed.returncode != 0 or executed.stderr or json.loads(executed.stdout) != behavior:
            raise SystemExit(f"uninstall.php {index} behaved unexpectedly ({scenario}):\n{executed.stdout}{executed.stderr}")


# A server module that uses a module of the editor package stubfix.editor; {0} uses {1}.
STUB_RULE = (
    "WPHX7601: `{0}` uses `{1}` of the editor package `stubfix.editor`, whose code runs in the browser. Fix: Move `{1}` "
    "out of `stubfix.editor`, next to the entry point class."
)

# The stub scan of WordPress.stubPackage, which stands in for Haxe's module
# resolution: test/project-api/stubs has two source roots, a and b. Each case:
# (module, line, token, message), with the error in a/stubfix/<module>.hx.
# The fixture compiles with -cp b -cp a: Haxe searches the last -cp first, so a.
STUB_SCAN_CASES = (
    # Views is in both roots; Haxe and the scan read a's, which declares alpha.
    ("UsesAlpha", 8, "Views.alpha", STUB_RULE.format("stubfix.UsesAlpha", "stubfix.editor.Views")),
    # b's Views declares beta; neither Haxe nor the scan read it, so Haxe reports the missing field.
    ("UsesBeta", 8, "beta", "Class<stubfix.editor.Views> has no field beta"),
    # a's Views names gamma only in a line comment, which the scan leaves out: Haxe reports the missing field.
    ("UsesGamma", 8, "gamma", "Class<stubfix.editor.Views> has no field gamma"),
    # A module in a sub-package of the editor package.
    ("UsesPanel", 8, "Panel.open", STUB_RULE.format("stubfix.UsesPanel", "stubfix.editor.parts.Panel")),
    # A module with only Only.js.hx is a module too.
    ("UsesOnly", 8, "Only.run", STUB_RULE.format("stubfix.UsesOnly", "stubfix.editor.Only")),
    # Both.hx and Both.js.hx: a server compile reads Both.hx, so the stub has fromPlain and not fromJs.
    ("UsesPlain", 8, "Both.fromPlain", STUB_RULE.format("stubfix.UsesPlain", "stubfix.editor.Both")),
    ("UsesJs", 8, "fromJs", "Class<stubfix.editor.Both> has no field fromJs"),
)


# The same uses with -cp a -cp b, where Haxe searches b first: b's Views is the stub.
STUB_ORDER_CASES = (
    ("UsesAlpha", 8, "alpha", "Class<stubfix.editor.Views> has no field alpha"),
    ("UsesBeta", 8, "Views.beta", STUB_RULE.format("stubfix.UsesBeta", "stubfix.editor.Views")),
)


def compile_stub_fixture(
    module: str, plan: Path, class_path: tuple[str, str] = ("b", "a"), stubs: bool = True
) -> subprocess.CompletedProcess[str]:
    # The source roots define is sorted, as wphx writes it; the -cp order alone decides.
    stub_macro = ["--macro", 'wordpresshx.WordPress.stubPackage("stubfix.editor")'] if stubs else []
    return subprocess.run(
        [
            "haxe",
            *API_PATHS,
            "-cp",
            class_path[0],
            "-cp",
            class_path[1],
            module,
            "-D",
            "wordpress-hx-project-id=hook-tracer",
            "-D",
            "wordpress-hx-profile=wp70-release",
            "-D",
            "wordpress-hx-source-roots=a,b",
            "-D",
            f"wordpress-hx-plan-output={plan}",
            *stub_macro,
            "--no-output",
        ],
        cwd=FIXTURES / "stubs",
        text=True,
        capture_output=True,
        check=False,
    )


def check_stub_scan(scratch: Path) -> None:
    """Every editor module imports by name, import.hx is not a module, and each use gets the error its file gives."""
    result = compile_stub_fixture("stubfix.Imports", scratch / "stub-imports.json")
    if result.returncode != 0:
        raise SystemExit(f"stubfix.Imports must compile with every editor module imported by name:\n{result.stderr}")
    # Haxe itself, without stubs, reads the Views of the root it searches first:
    # each Views imports a missing type, so the error names the file Haxe read.
    for class_path, read in ((("b", "a"), "a"), (("a", "b"), "b")):
        result = compile_stub_fixture("stubfix.UsesAlpha", scratch / "stub-haxe-order.json", class_path, stubs=False)
        views = [line.split(":")[0] for line in result.stderr.splitlines() if "/editor/Views.hx:3:" in line]
        if views != [f"{read}/stubfix/editor/Views.hx"]:
            raise SystemExit(f"Haxe with -cp {class_path[0]} -cp {class_path[1]} was expected to read {read}'s Views:\n{result.stderr}")
    cases = [(module, line, token, message, ("b", "a")) for module, line, token, message in STUB_SCAN_CASES]
    cases += [(module, line, token, message, ("a", "b")) for module, line, token, message in STUB_ORDER_CASES]
    for module, line, token, message, class_path in cases:
        result = compile_stub_fixture(f"stubfix.{module}", scratch / f"stub-{module}.json", class_path)
        first = result.stderr.strip().splitlines()[0] if result.stderr.strip() else ""
        match = ERROR.match(first)
        if result.returncode == 0 or match is None:
            raise SystemExit(f"stub scan {module}: a positioned error was expected:\n{result.stderr}")
        path = f"a/stubfix/{module}.hx"
        source_line = (FIXTURES / "stubs" / path).read_text(encoding="utf-8").splitlines()[line - 1]
        covered = source_line[int(match["start"]) - 1 : int(match["end"]) - 1] if match["start"] else ""
        if (match["path"], int(match["line"]), covered, match["message"]) != (path, line, token, message):
            raise SystemExit(f"stub scan {module} with -cp {class_path[0]} -cp {class_path[1]}: unexpected error:\n  actual:   {first}\n  expected: {path}:{line} {token!r} {message}")


# Hand-written: what test/i18n-fallback/src/i18nfallback/Main.hx prints on
# the Haxe interpreter, where tr and trn give the English text: values in
# place, a value named twice in both places, `%` and `$$` as written, and the
# English plural for counts other than 1 (0 included).
I18N_FALLBACK_OUTPUT = (
    "Vegetarian\n"
    "Tofu (recipe)\n"
    "100% of Tofu, again Tofu, $5\n"
    "50% off\n"
    "Ready in 1 minute\n"
    "3 books by Tofu\n"
    "No items\n"
    "Card for Fresh\n"
)


def check_i18n_fallback() -> None:
    """tr and trn on the Haxe interpreter give the English text as I18N_FALLBACK_OUTPUT says; compiled to JavaScript, tr writes __."""
    result = subprocess.run(
        ["haxe", *API_PATHS, "-cp", str(PACKAGE / "test/i18n-fallback/src"), "-main", "i18nfallback.Main", "--interp"],
        text=True,
        capture_output=True,
        check=False,
    )
    if result.returncode != 0 or result.stdout != I18N_FALLBACK_OUTPUT:
        raise SystemExit(f"tr and trn on the Haxe interpreter differ from the hand-written output:\n{result.stdout}{result.stderr}")
    # The editor package compiles to JavaScript: tr writes @wordpress/i18n's __ with the
    # literal text and the plugin's slug (the editor examples' checks extract it from the bundle).
    with tempfile.TemporaryDirectory(prefix="wordpresshx-i18n-js-") as scratch:
        output = Path(scratch) / "browser.js"
        browser = subprocess.run(
            ["haxe", *API_PATHS, "-cp", str(PACKAGE.parent / "gutenberg/src"), "-cp", str(PACKAGE / "test/i18n-fallback/src"),
             "-main", "i18nfallback.Browser", "-D", "wordpress-hx-project-id=hook-tracer", "-js", str(output)],
            text=True,
            capture_output=True,
            check=False,
        )
        generated = output.read_text() if output.exists() else ""
    if browser.returncode != 0 or '__("Vegetarian","hook-tracer")' not in generated:
        raise SystemExit(f"tr compiled to JavaScript did not write __ with the text and the slug:\n{browser.stderr}{generated}")


def check_error_codes() -> None:
    """The registry of codes and the README table (plugin-error-codes.py), then the wording of every coded expectation."""
    result = subprocess.run([sys.executable, str(PACKAGE / "scripts/plugin-error-codes.py")], text=True, capture_output=True, check=False)
    if result.returncode != 0:
        raise SystemExit(f"plugin-error-codes.py failed:\n{result.stdout}{result.stderr}")
    spec = importlib.util.spec_from_file_location("plugin_error_codes", PACKAGE / "scripts/plugin-error-codes.py")
    if spec is None or spec.loader is None:
        raise SystemExit("cannot load plugin-error-codes.py")
    codes = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(codes)
    expected = [message for _, _, message in NEGATIVE_CASES.values()]
    expected += [message for _, _, message, _ in GENERATED_NEGATIVES.values()]
    expected += [BLOCK_ROOT_MESSAGE.format(name=name, returned=returned) for name, returned in BLOCK_ROOT_RETURNED.items()]
    expected += [message for _, _, _, message in ADMIN_URL_NEGATIVE.values()]
    expected += [message for _, _, message in THEME_TRANSLATION_NEGATIVE.values()]
    for message in expected:
        text = message.pattern if isinstance(message, re.Pattern) else message
        coded = codes.CODED.match(text)
        word = None if coded is None else codes.jargon(coded.group(1), text)
        if word is not None:
            raise SystemExit(f"a coded message uses the internal word {word!r}: {text}")


def check_negative(
    scratch: Path, case: str, line: int, token: str, message: str | re.Pattern[str], root: Path = FIXTURES
) -> None:
    plan = scratch / f"{case}.json"
    result = compile_fixture(f"negative.{case}", plan, PROJECT_IDS.get(case, "hook-tracer"), root)
    if result.returncode == 0:
        raise SystemExit(f"{case}: compiled, but a positioned error was expected")
    first = result.stderr.strip().splitlines()[0] if result.stderr.strip() else ""
    match = ERROR.match(first)
    if match is None:
        raise SystemExit(f"{case}: error has no Haxe source position:\n{result.stderr}")
    if match["path"] != NEGATIVE_PATHS.get(case, f"src/negative/{case}.hx") or int(match["line"]) != line:
        raise SystemExit(f"{case}: error points at {match['path']}:{match['line']}, expected line {line}:\n{first}")
    if match["first"] is not None:
        covered = f"lines {match['first']}-{match['last']}"
    else:
        source_line = (root / match["path"]).read_text(encoding="utf-8").splitlines()[line - 1]
        covered = source_line[int(match["start"]) - 1 : int(match["end"]) - 1]
    if covered != token:
        raise SystemExit(f"{case}: error range covers {covered!r}, expected {token!r}:\n{first}")
    matches = message.fullmatch(match["message"]) is not None if isinstance(message, re.Pattern) else match["message"] == message
    if not matches:
        shown = message.pattern if isinstance(message, re.Pattern) else message
        raise SystemExit(f"{case}: unexpected message:\n  actual:   {match['message']}\n  expected: {shown}")


# The negative cases of the content part, by the start of their names; every
# other case is in the hooks part.
CONTENT_CASES = (
    "AfterSave",
    "Block",
    "Content",
    "Editor",
    "Find",
    "Intro",
    "Loader",
    "Markup",
    "Menu",
    "MetaPanel",
    "PluginAndTheme",
    "Read",
    "Render",
    "RestSaved",
    "Saved",
    "Taxonomy",
    "Template",
    "Terms",
    "Theme",
    "Tr",
)
PARTS = ("hooks", "content")


def part_of(case: str) -> str:
    return "content" if case.startswith(CONTENT_CASES) else "hooks"


def check_hooks(scratch: Path) -> str:
    """The hooks part: hooks, REST routes, settings, notices, lifecycle, admin URLs and the plugin plans."""
    positives = [
        ("fixture.hooks.Site", "hooks-plan.json"),
        ("fixture.rest.Site", "rest-plan.json"),
        ("fixture.settings.Site", "settings-plan.json"),
        ("fixture.lanes.Site", "markup-plan.json"),
        ("fixture.declared.Site", "declared-plan.json"),
        ("fixture.wpslug.Site", "wpslug-plan.json", "wp-probe"),
        ("fixture.core.Site", "core-plan.json"),
        ("fixture.lifecycle.Site", "lifecycle-plan.json"),
        ("fixture.blocks.Site", "blocks-plan.json"),
        ("fixture.extensions.Site", "extensions-plan.json"),
        ("fixture.content.Site", "content-plan.json"),
        ("fixture.notices.Site", "notices-plan.json"),
        ("fixture.admin.Site", "admin-plan.json"),
    ]
    admin_url_errors, *_ = run_checks(
        [
            lambda: check_admin_urls(scratch),
            check_error_codes,
            check_contract_table,
            check_core_contracts,
            lambda: check_adapter_shapes(scratch),
            lambda: check_rest_adapter_shapes(scratch),
            lambda: check_settings_adapter(scratch),
            lambda: check_notice_adapter(scratch),
            lambda: check_uninstall_adapter(scratch),
            *(lambda positive=positive: check_positive(scratch, *positive) for positive in positives),
            lambda: check_redeclared(scratch),
        ]
    )
    # It reads the thirteen plans that check_positive wrote.
    check_codec_round_trip(scratch)
    return (
        "contract table, hook, REST, settings, notice and uninstall adapter shapes, "
        f"{len(POSITIVE_PLANS)} positive plans read and written alike on Node and the Haxe interpreter, "
        f"{len(REDECLARED_WARNINGS)} positioned warnings of re-declared core hooks, "
        f"{admin_url_errors} refused admin URLs and {len(URL_RULE_CASES) + len(URL_RULE_BYTE_CASES)} admin_url results checked"
    )


def check_content(scratch: Path) -> str:
    """The content part: blocks, the editor, markup, themes, templates, post types, reads and translations."""
    check_loader_adapter_shapes(scratch)
    check_content_adapter(scratch)
    check_markup_loaded_control(scratch)
    check_fire_free_name(scratch)
    check_markup_inline_control(scratch)
    check_theme_renders_control(scratch)
    block_root_errors = check_block_wrapper_roots(scratch)
    theme_translation_errors = check_theme_translations(scratch)
    check_i18n_fallback()
    check_positive(scratch, "fixture.theme.Theme", "theme-plan.json", "quiet-press")
    check_positive(scratch, "fixture.theme.ExternalTheme", "theme-external-plan.json", "quiet-press")
    check_reads_fixture(scratch)
    updates = check_updates(scratch)
    check_sidebar_hint(scratch)
    check_stub_scan(scratch)
    check_warm_declarations(scratch)
    return (
        "loader and post type adapter shapes, two theme plans, "
        f"{len(WARM_STEPS)} edits checked alike on a compile server and without one, "
        f"{len(STUB_SCAN_CASES) + len(STUB_ORDER_CASES)} stub scan cases, "
        f"{updates} mistakes in a write of a post, each with a fix that compiles, "
        f"positioned warnings of a sidebar post type in quotes: {len(SIDEBAR_HINT_WARNINGS)}, "
        f"{len(BLOCK_ROOT_POSITIVE)} render functions with a block wrapper root and {block_root_errors} without, "
        f"{len(THEME_TRANSLATION_CALLS)} gettext calls of a theme template and {theme_translation_errors} refused values"
    )


def main() -> None:
    arguments = sys.argv[1:]
    if len(arguments) > 1 or (arguments and arguments[0] not in PARTS):
        raise SystemExit("usage: test-project-api.py [hooks|content]")
    parts = arguments or list(PARTS)
    version = subprocess.run(["haxe", "--version"], text=True, capture_output=True, check=True).stdout.strip()
    if version != "4.3.7":
        raise SystemExit(f"project API hook test requires Haxe 4.3.7, found {version}")
    fixtures = sorted(path.stem for path in (FIXTURES / "src/negative").glob("*.hx") if path.stem not in NEGATIVE_HELPERS)
    if fixtures != sorted(NEGATIVE_CASES):
        raise SystemExit(f"negative fixture files and expectations differ: {fixtures} vs {sorted(NEGATIVE_CASES)}")
    with tempfile.TemporaryDirectory(prefix="wordpresshx-project-api-") as raw:
        scratch = Path(raw)
        for part in parts:
            checked = check_hooks(scratch) if part == "hooks" else check_content(scratch)
            negatives = [(case, *expected, FIXTURES) for case, expected in NEGATIVE_CASES.items() if part_of(case) == part]
            # The generated fixtures' root holds them and a copy of the API's source root layout.
            generated = scratch / part / "generated"
            (generated / "src/negative").mkdir(parents=True)
            for case, (line, token, message, source) in GENERATED_NEGATIVES.items():
                if part_of(case) == part:
                    (generated / "src/negative" / f"{case}.hx").write_text(source, encoding="utf-8")
                    negatives.append((case, line, token, message, generated))
            run_checks([lambda negative=negative: check_negative(scratch, *negative) for negative in negatives])
            print(f"WordPressHx project API, {part} part, passed: {checked}, {len(negatives)} positioned compile errors")


if __name__ == "__main__":
    main()
    sys.exit(0)
