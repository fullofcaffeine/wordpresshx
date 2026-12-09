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
parameters, a String filter and an Int filter, and that PHP must call the
typed method on matching arguments and report _doing_it_wrong only on
mismatched ones. An Int argument may be an int or the canonical decimal
string of one; the Int filter gets every edge value from a hand-written
table, which must give the hand-written outcome on the host's PHP and in the
pinned PHP 7.4 and 8.4 images (docker/images.lock.json). The core hook type
recorder's rule (scripts/wordpress-hooks/type-matches.php) must accept
exactly the values the adapter passes on, in the same runs.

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
hook that the adapter's own _doing_it_wrong() report fires, a reference
initialized by a helper instead of the hook constructor, a callback that takes
more arguments than the contract, a setting parameter in the place of a
contract argument of the same name, a reviewed hook declared again, an argument type a callback cannot receive, an
unnamed argument, a filter that does not return its first argument's type, an
action that returns a value, a declaration without its contract type, a
declaration of the other kind, a callback that does not fit the contract, a
duplicate registration, one hook declared by two fields, and a hook reference
made without Hook.declareFilter, which the registration checks again.

Settings pages are checked the same way: the positive fixture must produce
test/project-api/expected/settings-plan.json, and the Settings API generator
must print test/settings-adapter/expected/SettingsAdapter.php.txt. That PHP,
run against recording stand-ins for the WordPress functions, must pass only
values of the setting's type to the typed sanitize method, keep the stored
value otherwise, route a stored text value through esc_attr, print the form
only for a user with the capability, and print a page's server HXX intro
between its heading and its form with each setting's value as its field shows
it. A filter whose callback takes settings after the title must get each one
from the setting's generated method, by the same rule, and only the title from
WordPress.

A hook callback, route handler, or render function parameter whose name starts
with the option prefix receives that setting: the positive settings fixture
must record such parameters in its plan, and the negative fixtures must fail
for an unknown setting, a setting of the other type, a setting before a
WordPress argument, a filter whose first parameter is named like a setting, a
route path group with the prefix, and a sanitize callback that asks for a
setting. The private compile's check must refuse a planned signature that
renames a WordPress argument to a setting, swaps two settings of one type, or
plans a Void result for a method that returns a value.

The plan's JSON comes from one definition, wordpresshx.plan.PluginPlanCodec,
which the macro runs in the Haxe interpreter to write a plan and wphx runs in
Node to read it. test/project-api/codec/PlanRoundTrip.hx reads each
hand-written plan and each plan the macro wrote, and writes it again; on both
targets the result must be the macro's exact bytes.
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[1]
REPOSITORY = PACKAGE.parents[1]
API = PACKAGE / "project-api"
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
    # do_action( 'save_post', $post_id, $post, $update ): the contract stops before WP_Post $post.
    "savePost save_post action (postId:Int) Void",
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

TITLE_CONTRACT = "`the_title` (title:String, postId:Int)"
ONE_CALL = "Each WordPress.plugin hooks entry must be exactly one Hook.action or Hook.filter call"
CONSTANT_PRIORITY = (
    "Hook priority must be a compile-time constant: an Int literal, Priority.Earliest, "
    "Priority.Default, Priority.Late, or Priority.of(<Int literal>)"
)

# case: (line, source text under the error range or "lines A-B", message)
NEGATIVE_CASES: dict[str, tuple[int, str, str]] = {
    # The Update URI header names the plugin's own update server. WordPress 5.8+
    # sends every installed plugin to the WordPress.org update check, and
    # WordPress.org skips a plugin whose Update URI is not its wordpress.org page.
    "UpdateUriNotHttps": (
        6,
        '"http://updates.example.com/hook-tracer/"',
        "WordPress.plugin updateUri must be an https URI with a host, such as https://updates.example.com/my-plugin/. "
        "Leave it out to emit `Update URI: false`, which stops WordPress.org from offering a plugin with the same slug "
        "as an update",
    ),
    "FilterWrongReturn": (
        6,
        "titleLength",
        "Hook.filter callback negative.FilterWrongReturn.titleLength returns Int, but `the_title` filters a String value",
    ),
    "FilterVoidReturn": (
        6,
        "logTitle",
        "Hook.filter callback negative.FilterVoidReturn.logTitle must return the filtered String value of `the_title`",
    ),
    "NullableFilterReturn": (
        6,
        "maybeTitle",
        "Hook.filter callback negative.NullableFilterReturn.maybeTitle return must not be nullable in this profile",
    ),
    "FilterWithoutValue": (
        6,
        "fixedTitle",
        "Hook.filter callback negative.FilterWithoutValue.fixedTitle must accept the filtered value `title:String` as its first parameter",
    ),
    "ActionReturnsValue": (
        6,
        "boot",
        "Hook.action callback negative.ActionReturnsValue.boot must return Void: "
        "WordPress ignores the return value of an action callback",
    ),
    "TooManyArguments": (
        6,
        "decorate",
        "Hook.filter callback negative.TooManyArguments.decorate accepts 3 arguments, "
        f"but WordPress passes at most 2 arguments to {TITLE_CONTRACT}",
    ),
    "ActionWithArguments": (
        6,
        "boot",
        "Hook.action callback negative.ActionWithArguments.boot accepts 1 argument, "
        "but WordPress passes at most 0 arguments to `init` ()",
    ),
    "WrongArgumentType": (
        6,
        "decorate",
        "Hook.filter callback negative.WrongArgumentType.decorate parameter postId has type String, "
        "but `the_title` passes postId:Int at position 2",
    ),
    "OptionalArgument": (
        6,
        "decorate",
        "Hook.filter callback negative.OptionalArgument.decorate parameter postId must be required; "
        "WordPress passes an exact prefix of the hook arguments",
    ),
    "DuplicateRegistration": (
        9,
        "Hook.filter(Hooks.theTitle, decorate, Priority.of(20))",
        "Duplicate hook registration: negative.DuplicateRegistration.decorate is already registered on "
        "`the_title` at priority 20; WordPress keeps one entry per callback and priority",
    ),
    "SharedAdapterName": (
        9,
        "NegativeTitles.decorate",
        "Hook callbacks negative.SharedAdapterName.decorate and negative.NegativeTitles.decorate would share "
        "one PHP adapter method name; PHP method names are case-insensitive, so rename one of them",
    ),
    "AnonymousCallback": (
        6,
        "(title:String) -> title",
        "Hook.filter callback must be a named public static method: WordPress removes a callback by its "
        "exact identity, which an anonymous function does not have",
    ),
    "PrivateCallback": (
        6,
        "decorate",
        "Hook.filter callback must be a public static method on a primary project class",
    ),
    "RuntimePriority": (8, "late", CONSTANT_PRIORITY),
    "KindMismatch": (6, "Hooks.theTitle", "`the_title` is a filter; register it with Hook.filter"),
    "StringHookName": (
        6,
        '"the_title"',
        "Hook.filter requires a hook reference: a field of wordpresshx.CoreHooks, such as CoreHooks.theContent, or a "
        "static field declared with Hook.declareFilter",
    ),
    # Declared contracts (Hook.declareAction, Hook.declareFilter): the field's
    # type is the contract, checked where it is declared.
    "DeclaredBadName": (
        6,
        '"Woo-Payment"',
        "Hook.declareAction hook name `Woo-Payment` must use lowercase letters, digits, and underscores, such as "
        '"woocommerce_payment_complete"',
    ),
    "DeclaredReviewed": (
        6,
        '"the_title"',
        "`the_title` has a reviewed contract; register Hooks.theTitle instead of declaring it",
    ),
    "DeclaredArgumentType": (
        6,
        'Hook.declareFilter("hook_tracer_price")',
        "Hook.declareFilter `hook_tracer_price` contract argument amount type Float has no native PHP type in this "
        "profile; use String, Int, or Bool",
    ),
    "DeclaredUnnamedArgument": (
        6,
        'Hook.declareFilter("hook_tracer_badge")',
        "Hook.declareFilter `hook_tracer_badge` contract argument 1 has no name; name each argument, as in "
        "(label:String, count:Int) -> String",
    ),
    "DeclaredFilterReturn": (
        6,
        'Hook.declareFilter("hook_tracer_badge")',
        "Hook.declareFilter `hook_tracer_badge` contract returns Int, but a filter returns its filtered value, the "
        "first argument label:String",
    ),
    "DeclaredActionReturn": (
        6,
        'Hook.declareAction("woocommerce_payment_complete")',
        "Hook.declareAction `woocommerce_payment_complete` contract returns Bool, but an action returns Void",
    ),
    "DeclaredWithoutType": (
        6,
        'Hook.declareFilter("hook_tracer_badge")',
        "Hook.declareFilter needs the hook's contract as the type of the field it initializes, as in public static "
        'final priceHtml:FilterHook<(html:String) -> String> = Hook.declareFilter("woocommerce_get_price_html")',
    ),
    "DeclaredKindMismatch": (
        6,
        'Hook.declareAction("hook_tracer_badge")',
        "Hook.declareAction makes an ActionHook, but the field is a FilterHook; use Hook.declareFilter",
    ),
    "DeclaredCallbackMismatch": (
        8,
        "decorate",
        "Hook.filter callback negative.DeclaredCallbackMismatch.decorate parameter count has type String, but "
        "`hook_tracer_badge` passes count:Int at position 2",
    ),
    "DeclaredDuplicateRegistration": (
        11,
        "Hook.filter(badge, NegativeTitles.decorate, Priority.Default)",
        "Duplicate hook registration: negative.NegativeTitles.decorate is already registered on `hook_tracer_badge` "
        "at priority 10; WordPress keeps one entry per callback and priority",
    ),
    "DeclaredTwice": (
        10,
        "sameBadge",
        "`hook_tracer_badge` is declared twice, by negative.DeclaredTwice.badge and negative.DeclaredTwice.sameBadge; "
        "declare a hook once and register each callback on that field",
    ),
    # Generated core contracts (wordpresshx.CoreHooks): a plugin may replace
    # one with its own declaration (fixture.redeclared.Site), but only as the
    # hook's own kind.
    "CoreDeclaredOtherKind": (
        6,
        '"save_post"',
        "`save_post` is a WordPress 7.0 action; declare it with Hook.declareAction",
    ),
    # allowed_block_types is fired with apply_filters_deprecated, so it has no
    # contract and may be declared, but only as the filter it is.
    "CoreUncontractedKind": (
        6,
        '"allowed_block_types"',
        "`allowed_block_types` is a WordPress 7.0 filter, and an action adapter would make apply_filters return null; "
        "declare it with Hook.declareFilter",
    ),
    # A filter whose value the docblock types as string[] is never a String,
    # Int or Bool, so no declaration of it can match.
    "CoreRefusedFilter": (
        6,
        '"body_class"',
        "`body_class` cannot be declared: WordPress 7.0 documents its filtered value as `string[]`, which is never a "
        "String, Int or Bool",
    ),
    "CoreTooManyArguments": (
        7,
        "saved",
        "Hook.action callback negative.CoreTooManyArguments.saved accepts 2 arguments, but the generated contract "
        "CoreHooks.savePost passes at most 1 argument to `save_post` (postId:Int); its documentation names the "
        "arguments it leaves out",
    ),
    "CoreKindMismatch": (7, "CoreHooks.theContent", "`the_content` is a filter; register it with Hook.filter"),
    "CoreWrongArgumentType": (
        7,
        "closed",
        "Hook.filter callback negative.CoreWrongArgumentType.closed parameter postId has type String, but "
        "`comments_open` passes postId:Int at position 2",
    ),
    # The adapter reports a mismatch with _doing_it_wrong(), which fires all,
    # doing_it_wrong_run and doing_it_wrong_trigger_error: a callback on one of
    # them would report into itself until PHP runs out of memory.
    "DeclaredUndeclarable": (
        7,
        '"doing_it_wrong_run"',
        "Hook.declareAction cannot declare `doing_it_wrong_run`: a generated adapter reports a mismatched call with "
        "_doing_it_wrong(), which fires `all`, `doing_it_wrong_run` and `doing_it_wrong_trigger_error`, so a callback on "
        "one of them would run inside its own report without end",
    ),
    # Only the hook type's constructor is read: a helper given "helper" could
    # return a reference to another hook.
    "DeclaredHelperInitializer": (
        7,
        'public static final probe:FilterHook<(label:String) -> String> = named("helper");',
        "Hook reference probe must be initialized with Hook.declareFilter and a literal hook name, such as "
        'Hook.declareFilter("woocommerce_get_price_html")',
    ),
    # A declared contract is the author's word, not WordPress's.
    "DeclaredTooManyArguments": (
        8,
        "decorate",
        "Hook.filter callback negative.DeclaredTooManyArguments.decorate accepts 2 arguments, but the contract declared by "
        "negative.DeclaredTooManyArguments.badge passes at most 1 argument to `hook_tracer_badge` (label:String)",
    ),
    # A parameter named like a setting receives the setting, so it may not take
    # the place of a contract argument of the same name.
    "DeclaredSettingNamedArgument": (
        10,
        "decorate",
        "Hook.filter callback negative.DeclaredSettingNamedArgument.decorate parameter hook_tracer_greeting receives the "
        "setting hook_tracer_greeting, but `hook_tracer_badge` passes an argument of that name at position 2; rename the "
        "parameter, or the argument in the contract: a parameter whose name starts with hook_tracer_ always receives a setting",
    ),
    # A reference made with @:privateAccess instead of Hook.declareFilter gets
    # the same checks where it is registered.
    "DeclaredBypass": (
        9,
        "price",
        "Hook.declareFilter `hook_tracer_price` contract argument amount type Float has no native PHP type in this "
        "profile; use String, Int, or Bool",
    ),
    "OutsidePlugin": (
        7,
        "Hook.action(Hooks.init, boot)",
        "Hook.action must be listed in WordPress.plugin({hooks: [...]})",
    ),
    "EntryNotRegistration": (8, "registrations", ONE_CALL),
    "LambdaEntry": (6, "() -> Hook.filter(Hooks.theTitle, decorate)", ONE_CALL),
    "TernaryEntry": (6, "false ? Hook.filter(Hooks.theTitle, decorate) : null", ONE_CALL),
    "BlockEntry": (8, "lines 8-11", ONE_CALL),
    "WrappedEntry": (6, "NegativeTitles.action(Hook.filter(Hooks.theTitle, decorate))", ONE_CALL),
    "SuperglobalParameter": (
        6,
        "decorate",
        "Hook.filter callback negative.SuperglobalParameter.decorate parameter _GET has the name of a PHP "
        "superglobal, which PHP does not allow as a parameter; rename it",
    ),
    "OutsideSourceRoot": (
        6,
        "StringTools.trim",
        "Hook.filter callback StringTools.trim must be declared in a project source root (src)",
    ),
    # REST routes: Rest.get(path, permission, handler). WordPress 5.5+ reports a
    # route without permission_callback; each {value} of the path template
    # reaches the handler parameter of the same name.
    "RouteMissingPermission": (
        7,
        'Rest.get("/todos/{id}", NegativeTodos.show)',
        "Rest.get route GET hook-tracer/v1/todos/{id} must declare a permission: WordPress requires a "
        "permission_callback for every route. Write Rest.get(path, permission, handler), with Public for a route "
        "anyone may call or UserCan(EditPosts) for users with that capability",
    ),
    "RouteObjectForm": (
        9,
        "lines 9-13",
        'Rest.get takes the path, the permission, and the handler, such as Rest.get("/todos/{id}", UserCan(EditPosts), '
        "Todos.show); the namespace is the plugin's restNamespace",
    ),
    "RouteParameterType": (
        7,
        "show",
        "Rest.get handler negative.RouteParameterType.show parameter id has type Float, which a route path "
        "cannot carry in this profile; use Int or String",
    ),
    # A template value without a handler parameter, and a handler parameter
    # without a template value, fail at the side that has the extra name.
    "RouteUnknownPathValue": (
        7,
        '"/todos/{id}/{slug}"',
        "Rest.get path /todos/{id}/{slug} names {slug}, but Rest.get handler negative.NegativeTodos.show has no "
        "parameter slug; its path values are id",
    ),
    "RouteParameterNotInPath": (
        7,
        "show",
        "Rest.get handler negative.RouteParameterNotInPath.show parameter todoId is not in the path /todos; add "
        "{todoId} to the path, or remove the parameter",
    ),
    "DuplicateRoute": (
        9,
        'Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show)',
        "Duplicate REST route GET hook-tracer/v1/todos/{id}: GET hook-tracer/v1/todos/{id} above matches the same "
        "requests, and WordPress would call only the handler registered first",
    ),
    # Two templates that differ only in the value's name match the same requests.
    "DuplicateRouteRenamed": (
        10,
        'Rest.get("/todos/{key}", Public, byKey)',
        "Duplicate REST route GET hook-tracer/v1/todos/{key}: GET hook-tracer/v1/todos/{id} above matches the same "
        "requests, and WordPress would call only the handler registered first",
    ),
    # WordPress calls the first route that matches: a later route that an
    # earlier template matches entirely never runs.
    "RouteShadowed": (
        10,
        'Rest.get("/todos/latest", Public, latest)',
        "Rest.get route GET hook-tracer/v1/todos/latest is unreachable: GET hook-tracer/v1/todos/{name} above matches every "
        "request it matches, and WordPress calls the first route that matches; declare it first",
    ),
    "RouteShadowedNumber": (
        10,
        'Rest.get("/todos/7", Public, seven)',
        "Rest.get route GET hook-tracer/v1/todos/7 is unreachable: GET hook-tracer/v1/todos/{id} above matches every "
        "request it matches, and WordPress calls the first route that matches; declare it first",
    ),
    "RouteUnencodableReturn": (
        7,
        "score",
        "Rest.get handler negative.RouteUnencodableReturn.score returns Float, which has no JSON encoding in this "
        "profile; return a record (an anonymous structure, usually a typedef) or an Array of String, Int, Bool, enum "
        "abstracts over String or Int, records, and Arrays",
    ),
    # A response is a record or an Array, which WordPress sends as an object or an array.
    "RouteScalarReturn": (
        7,
        "name",
        "Rest.get handler negative.RouteScalarReturn.name returns String; return a record (an anonymous structure, "
        "usually a typedef) or an Array, which WordPress sends as a JSON object or array",
    ),
    "RouteNullableArray": (
        8,
        "all",
        "Rest.get handler negative.RouteNullableArray.all returns Null<Array<negative.NegativeTodo>>, but only a record "
        "may be null, which answers 404; return the Array itself, which WordPress sends as [] when it is empty",
    ),
    "RouteNestedNullable": (
        7,
        "show",
        "Rest.get handler negative.RouteNestedNullable.show response field note must not be nullable; only the whole "
        "result may be null, as Null<Record>, which answers 404",
    ),
    "RouteNestedEmptyRecord": (
        7,
        "show",
        "Rest.get handler negative.RouteNestedEmptyRecord.show response field meta is a record without fields; WordPress "
        "would send an empty PHP array as [] instead of an object",
    ),
    "RouteArrayItemType": (
        7,
        "scores",
        "Rest.get handler negative.RouteArrayItemType.scores response item type Float has no JSON encoding in this "
        "profile; use String, Int, Bool, an enum abstract over String or Int, a record, or an Array of them",
    ),
    "RouteBoolEnumAbstract": (
        13,
        "show",
        "Rest.get handler negative.RouteBoolEnumAbstract.show response field power type negative.Switch is an enum "
        "abstract over Bool; a response sends an enum abstract over String or Int as its value",
    ),
    # A typedef that contains itself would expand without end.
    "RouteRecursiveType": (
        13,
        "tree",
        "Rest.get handler negative.RouteRecursiveType.tree answers negative.Node, which contains negative.Node at response "
        "field children item; a REST answer may not contain its own type",
    ),
    # Enum abstracts are admitted in responses only: path values and hook
    # arguments stay String, Int, and Bool.
    "RouteEnumParameter": (
        13,
        "show",
        "Rest.get handler negative.RouteEnumParameter.show parameter shade has type negative.Shade, which a route path "
        "cannot carry in this profile; use Int or String",
    ),
    "DeclaredEnumArgument": (
        12,
        'Hook.declareAction("hook_tracer_shade_changed")',
        "Hook.declareAction `hook_tracer_shade_changed` contract argument shade type negative.Shade has no native PHP "
        "type in this profile; use String, Int, or Bool",
    ),
    "RouteUnencodableField": (
        12,
        "score",
        "Rest.get handler negative.RouteUnencodableField.score response field value type Float has no JSON encoding "
        "in this profile; use String, Int, Bool, an enum abstract over String or Int, a record, or an Array of them",
    ),
    # Null<Record> answers 404 for null; a second Null has no meaning.
    "RouteNullableTwice": (
        9,
        "show",
        "Rest.get handler negative.RouteNullableTwice.show return may be nullable only once, as Null<Record>; a null "
        "result answers 404",
    ),
    "RouteOutsidePlugin": (
        7,
        'Rest.get("/todos/{id}", Public, NegativeTodos.show)',
        "Rest.get must be listed in WordPress.plugin({routes: [...]})",
    ),
    "RouteInvalidNamespace": (
        7,
        '"Todo"',
        "WordPress.plugin restNamespace `Todo` must be lowercase words joined by hyphens, a /, and a version such as v1, "
        'as in "recipe-cards/v1"; WordPress puts it before every route path',
    ),
    "RouteVersionlessNamespace": (
        7,
        '"recipes/latest"',
        "WordPress.plugin restNamespace `recipes/latest` must be lowercase words joined by hyphens, a /, and a version "
        'such as v1, as in "recipe-cards/v1"; WordPress puts it before every route path',
    ),
    "RouteCoreNamespace": (
        7,
        '"wp-site-health/v1"',
        "WordPress.plugin restNamespace `wp-site-health/v1` is a namespace in which WordPress 7.0 registers its own "
        "routes (wp, oembed, wp-site-health, wp-block-editor, wp-abilities, batch/v1); use one unique to the plugin, "
        "such as its slug and /v1",
    ),
    # Compiled as the plugins wp and oembed (PROJECT_IDS): the default namespace,
    # which the author did not write, is checked where the routes are.
    "RouteDefaultNamespaceWp": (
        8,
        '[Rest.get("/todos/{id}", Public, NegativeTodos.show)]',
        "WordPress.plugin routes would be in the REST namespace `wp/v1`, the plugin slug followed by /v1, but WordPress "
        '7.0 registers its own routes there; set restNamespace to one unique to the plugin, such as "wp-plugin/v1"',
    ),
    "RouteDefaultNamespaceOembed": (
        8,
        '[Rest.get("/todos/{id}", Public, NegativeTodos.show)]',
        "WordPress.plugin routes would be in the REST namespace `oembed/v1`, the plugin slug followed by /v1, but "
        "WordPress 7.0 registers its own routes there; set restNamespace to one unique to the plugin, such as "
        '"oembed-plugin/v1"',
    ),
    "RouteNamespaceWithoutRoutes": (
        7,
        '"todo/v1"',
        "WordPress.plugin restNamespace is the namespace of the plugin's routes, but it declares none; remove it or add routes",
    ),
    # Text outside braces is literal: a raw PCRE group or an optional value is refused.
    "RouteNamedGroupSyntax": (
        8,
        '"/todos/(?P<id>\\\\d+)"',
        "Rest.get path /todos/(?P<id>\\d+) has `(` outside braces; text outside braces is literal and uses letters, "
        "digits, /, -, _, . and ~, so write a pattern as {name:pattern}",
    ),
    "RouteOptionalGroup": (
        8,
        '"/todos/{id}?"',
        "Rest.get path /todos/{id}? has `?` outside braces; text outside braces is literal and uses letters, digits, "
        "/, -, _, . and ~, so write a pattern as {name:pattern}",
    ),
    "RoutePatternNamedGroup": (
        7,
        '"/todos/{id:(?P<digits>\\\\d+)}"',
        "Rest.get path /todos/{id:(?P<digits>\\d+)} gives {id} a pattern that names a group; the value is the group, "
        "so use (?:...) inside it",
    ),
    "RoutePatternUnbalanced": (
        8,
        '"/todos/{id:\\\\d+)(x}"',
        "Rest.get path /todos/{id:\\d+)(x} gives {id} a pattern that closes a group that it did not open, which would "
        "end the value early",
    ),
    "RouteDuplicateValue": (7, '"/todos/{id}/{id}"', "Rest.get path /todos/{id}/{id} names {id} twice"),
    "RouteUnbalancedPath": (7, '"/todos/{id"', "Rest.get path /todos/{id leaves {id open; close it with }"),
    "RoutePathTrailingSlash": (
        7,
        '"/todos/{id}/"',
        "Rest.get path /todos/{id}/ must not start with // or end with /; WordPress removes those slashes when it "
        "registers the route",
    ),
    "RouteReservedParameter": (
        7,
        "show",
        "Rest.get handler negative.RouteReservedParameter.show parameter request is a variable of the generated "
        "PHP adapter; rename it and its path value",
    ),
    # A capability is a Capability constant or Capability.custom with a literal name.
    "RouteCapabilityNotLiteral": (
        8,
        "capability",
        'UserCan needs a Capability written in place, such as UserCan(EditPosts) or UserCan(Capability.custom("manage_recipes"))',
    ),
    "RouteCustomCapabilityNotLiteral": (
        8,
        "name",
        'Capability.custom needs a literal capability name, such as Capability.custom("manage_recipes")',
    ),
    # exist makes a route public; an object capability always fails without its object ID.
    "RouteCapabilityExist": (
        7,
        'Capability.custom("exist")',
        'Capability.custom("exist") is refused: every user has it, so the route would be public; use Public',
    ),
    "RouteCapabilityObject": (
        9,
        'Capability.custom("edit_post")',
        'Capability.custom("edit_post") is refused: WordPress checks it for one object, whose ID a route\'s permission '
        "check does not pass, so the check always fails",
    ),
    "RouteMissingHandler": (
        7,
        'Rest.get("/todos/{id}", Public)',
        "Rest.get route GET hook-tracer/v1/todos/{id} needs a handler, a public static method that serves it: "
        "Rest.get(path, permission, handler)",
    ),
    "RouteNullableScalar": (
        7,
        "show",
        "Rest.get handler negative.RouteNullableScalar.show returns Null<Int>; return a record (an anonymous structure, "
        "usually a typedef) or an Array, which WordPress sends as a JSON object or array",
    ),
    "RouteCapabilityAlphabet": (
        8,
        'Capability.custom("Edit Posts")',
        "Capability.custom needs a WordPress capability name of lowercase letters, digits, and underscores, such as "
        '"manage_recipes", not `Edit Posts`',
    ),
    "RouteHandlerCollision": (
        8,
        "NegativeTodos.show",
        "negative.RouteHandlerCollision.show and REST handler negative.NegativeTodos.show would share one PHP "
        "adapter method name; PHP method names are case-insensitive, so rename one of them",
    ),
    "RoutePermissionCollision": (
        7,
        "can_read",
        "negative.RoutePermissionCollision.can_read would share the PHP adapter method name can_read with the "
        "generated permission check for the capability read; rename negative.RoutePermissionCollision.can_read",
    ),
    "RouteEmptyRecord": (
        7,
        "show",
        "Rest.get handler negative.RouteEmptyRecord.show returns a record without fields; WordPress would send an "
        "empty PHP array as [] instead of an object",
    ),
    "RouteOptionalField": (
        7,
        "show",
        "Rest.get handler negative.RouteOptionalField.show response field note must not be optional",
    ),
    # Server HXX: a hook callback in the markup package returns ServerMarkup,
    # which WordPress receives as the escaped string. A foreign PHP caller can
    # pass any string, so no callback may take ServerMarkup as a parameter.
    "MarkupParameter": (
        6,
        "fixture.markup.Badge.fromMarkup",
        "Hook.filter callback fixture.markup.Badge.fromMarkup parameter title cannot be ServerMarkup: WordPress and other "
        "plugins can pass any string to a hook, so the callback would trust unescaped HTML; take a String and let server HXX escape it",
    ),
    "MarkupOutsidePackage": (
        7,
        "render",
        "Hook.filter callback negative.MarkupOutsidePackage.render returns ServerMarkup, which only the markup package compiles: "
        "move it to fixture.markup",
    ),
    "MarkupPackageString": (
        6,
        "fixture.markup.Badge.plain",
        "Hook.filter callback fixture.markup.Badge.plain is in the markup package fixture.markup, so it must return ServerMarkup; "
        "move other callbacks out of fixture.markup",
    ),
    "MarkupRouteHandler": (
        7,
        "fixture.markup.Badge.respond",
        "Rest.get handler fixture.markup.Badge.respond is in the markup package fixture.markup, which reflaxe.php compiles for "
        "server HXX; a REST handler returns a record, so declare it outside fixture.markup",
    ),
    "MarkupCrossLane": (
        10,
        "Badge.plain",
        "negative.MarkupCrossLane uses fixture.markup.Badge, but the markup package fixture.markup is compiled by reflaxe.php into "
        "the plugin's public PHP; only a hook registration in WordPress.plugin and code inside fixture.markup may use it",
    ),
    # An inline markup function would copy its signature-only body into the
    # stock caller; the stock compile drops `inline` so the use is still found.
    "MarkupInlineCrossLane": (
        10,
        "Badge.label",
        "negative.MarkupInlineCrossLane uses fixture.markup.Badge, but the markup package fixture.markup is compiled by reflaxe.php "
        "into the plugin's public PHP; only a hook registration in WordPress.plugin and code inside fixture.markup may use it",
    ),
    # Extending a markup class, or using one from a static initializer, is a use too.
    # A sanitize callback is stock Haxe; the markup package compiles only through reflaxe.php.
    "MarkupSanitize": (
        13,
        "fixture.markup.Badge.plain",
        "Setting.field sanitize callback fixture.markup.Badge.plain is in the markup package fixture.markup, which reflaxe.php compiles "
        "for server HXX; a sanitize callback returns the value to store, so declare it outside fixture.markup",
    ),
    "MarkupSubclass": (
        5,
        "lines 5-7",
        "negative.MarkupSubclass uses fixture.markup.Base, but the markup package fixture.markup is compiled by reflaxe.php into "
        "the plugin's public PHP; only a hook registration in WordPress.plugin and code inside fixture.markup may use it",
    ),
    "MarkupInit": (
        9,
        "fixture.markup.Badge.plain",
        "negative.MarkupInit uses fixture.markup.Badge, but the markup package fixture.markup is compiled by reflaxe.php into "
        "the plugin's public PHP; only a hook registration in WordPress.plugin and code inside fixture.markup may use it",
    ),
    "RouteNullableParameter": (
        7,
        "show",
        "Rest.get handler negative.RouteNullableParameter.show parameter id must not be nullable in this profile",
    ),
    "SettingsMissingCapability": (
        8,
        "lines 8-13",
        "SettingsPage.options requires capability: the WordPress capability a user needs to open the page "
        "and save it, such as SettingsCapability.ManageOptions",
    ),
    "SettingsUnknownType": (
        13,
        "NegativeSettings.cleanCount",
        "Setting `hook_tracer_count` (from negative.NegativeSettings.cleanCount) has type Int, which is not a "
        "setting type in this profile; use String for a text field or Bool for a checkbox",
    ),
    "SettingsReturnType": (
        13,
        "NegativeSettings.isLong",
        "Setting.field sanitize callback negative.NegativeSettings.isLong accepts String but returns Bool; "
        "it must return the String value to store",
    ),
    "SettingsDuplicateSlug": (
        16,
        '"hook-tracer"',
        "Duplicate settings page slug `hook-tracer`: WordPress keeps one admin page and one settings group per slug",
    ),
    "SettingsDuplicateName": (
        21,
        '"hook_tracer_greeting"',
        "Duplicate setting `hook_tracer_greeting`: WordPress stores one option per name",
    ),
    "SettingsSlugPrefix": (
        9,
        '"general"',
        "SettingsPage.options slug `general` must be the plugin slug `hook-tracer` or start with `hook-tracer-`, "
        "in lowercase words joined by hyphens: WordPress asks plugins to prefix the names they own",
    ),
    "SettingsNamePrefix": (
        13,
        '"blogname"',
        "Setting.field name `blogname` must start with `hook_tracer_` (the plugin slug), use lowercase letters, "
        "digits, and underscores, and have at most 191 characters: WordPress asks plugins to prefix the options "
        "they own",
    ),
    "SettingsCapabilityString": (
        12,
        '"read"',
        "SettingsPage.options capability must be a SettingsCapability constant, such as SettingsCapability.ManageOptions, "
        "not a string: only reviewed capabilities are admitted",
    ),
    "SettingsMarkupLabel": (
        14,
        '"<b>Greeting</b>"',
        "Setting.field label is printed by WordPress as HTML; use 1 to 100 letters, digits, spaces, or "
        ". , : ; ! ? ( ) ' _ / -, with no leading or trailing space",
    ),
    "SettingsFieldOutsidePage": (
        7,
        'Setting.field("hook_tracer_greeting", "Greeting", NegativeSettings.cleanText)',
        "Setting.field must be listed in SettingsPage.options({settings: [...]})",
    ),
    "SettingsAdapterCollision": (
        7,
        "Register_Settings",
        "negative.SettingsAdapterCollision.Register_Settings has the name of the PHP adapter method "
        "register_settings that WordPressHx generates for a settings page; PHP method names are "
        "case-insensitive, so rename it",
    ),
    "SettingsEmpty": (13, "[]", "SettingsPage.options settings must list at least one Setting.field"),
    "SettingsRouteCollision": (
        7,
        "SettingsRouteCollision.render_hook_tracer",
        "negative.SettingsRouteCollision.render_hook_tracer has the name of the PHP adapter method render_hook_tracer "
        "that WordPressHx generates for a settings page; PHP method names are case-insensitive, so rename it",
    ),
    "SettingsCoreGroup": (
        9,
        '"media"',
        "SettingsPage.options slug `media` is a WordPress settings group; saving this page would also save every "
        "core option in that group, so use a longer slug such as `media-settings`",
    ),
    "SettingsMarkupMenuTitle": (
        11,
        '"Greeting & more"',
        "SettingsPage.options menuTitle is printed by WordPress as HTML; use 1 to 100 letters, digits, spaces, or "
        ". , : ; ! ? ( ) ' _ / -, with no leading or trailing space",
    ),
    "SettingsLongName": (
        14,
        '"hook_tracer_' + "x" * 180 + '"',
        "Setting.field name `hook_tracer_" + "x" * 180 + "` must start with `hook_tracer_` (the plugin slug), use "
        "lowercase letters, digits, and underscores, and have at most 191 characters: WordPress asks plugins to "
        "prefix the options they own",
    ),
    "SettingsNewlineName": (
        13,
        '"hook_tracer_greeting\\n"',
        "Setting.field name `hook_tracer_greeting\\n` must start with `hook_tracer_` (the plugin slug), use lowercase "
        "letters, digits, and underscores, and have at most 191 characters: WordPress asks plugins to prefix the "
        "options they own",
    ),
    "SettingsReservedSanitize": (
        13,
        "NegativeSettings.__trim",
        "Setting.field sanitize callback name __trim is reserved in the generated PHP adapter; rename the method",
    ),
    "SettingsNullable": (
        13,
        "NegativeSettings.maybeText",
        "Setting `hook_tracer_greeting` (from negative.NegativeSettings.maybeText) must not be nullable",
    ),
    # A settings page intro is server HXX that the page prints without escaping
    # it again: a markup-package function that returns exactly ServerMarkup and
    # takes the value of each setting, named after its option, in order.
    "SettingsIntroOutsidePackage": (
        15,
        "render",
        "SettingsPage.options intro negative.SettingsIntroOutsidePackage.render must be in the markup package fixture.markup: "
        "only that package compiles server HXX, which escapes every value the page prints",
    ),
    "SettingsIntroReturnType": (
        14,
        "fixture.markup.GreetingIntro.plain",
        "SettingsPage.options intro fixture.markup.GreetingIntro.plain returns String, but the page prints the intro as HTML "
        "without escaping it again, so it must return ServerMarkup: "
        "fixture.markup.GreetingIntro.plain(hook_tracer_greeting:String):ServerMarkup",
    ),
    "SettingsIntroNullable": (
        14,
        "fixture.markup.GreetingIntro.maybe",
        "SettingsPage.options intro fixture.markup.GreetingIntro.maybe returns Null<wordpress.hx.hxx.ServerMarkup>, but the page "
        "prints the intro as HTML without escaping it again, so it must return ServerMarkup: "
        "fixture.markup.GreetingIntro.maybe(hook_tracer_greeting:String):ServerMarkup",
    ),
    "SettingsIntroParameterType": (
        14,
        "fixture.markup.GreetingIntro.shout",
        "SettingsPage.options intro fixture.markup.GreetingIntro.shout takes (hook_tracer_greeting:Bool), but the page passes "
        "the value of each setting, named after its option, in the order the settings are listed: "
        "fixture.markup.GreetingIntro.shout(hook_tracer_greeting:String):ServerMarkup",
    ),
    "SettingsIntroParameterName": (
        14,
        "fixture.markup.GreetingIntro.renamed",
        "SettingsPage.options intro fixture.markup.GreetingIntro.renamed takes (greeting:String), but the page passes "
        "the value of each setting, named after its option, in the order the settings are listed: "
        "fixture.markup.GreetingIntro.renamed(hook_tracer_greeting:String):ServerMarkup",
    ),
    "SettingsIntroParameterCount": (
        14,
        "fixture.markup.GreetingIntro.none",
        "SettingsPage.options intro fixture.markup.GreetingIntro.none takes (), but the page passes "
        "the value of each setting, named after its option, in the order the settings are listed: "
        "fixture.markup.GreetingIntro.none(hook_tracer_greeting:String):ServerMarkup",
    ),
    # The macro, not the SettingsPageOptions typedef, admits fields: a misspelled
    # intro is refused rather than ignored.
    "SettingsUnknownField": (
        14,
        "fixture.markup.GreetingIntro.text",
        "Unknown SettingsPage.options field intros",
    ),
    "SettingsIntroParameterOrder": (
        17,
        "fixture.markup.GreetingIntro.reversed",
        "SettingsPage.options intro fixture.markup.GreetingIntro.reversed takes (hook_tracer_shout:Bool, "
        "hook_tracer_greeting:String), but the page passes the value of each setting, named after its option, in the order "
        "the settings are listed: fixture.markup.GreetingIntro.reversed(hook_tracer_greeting:String, "
        "hook_tracer_shout:Bool):ServerMarkup",
    ),
    # A hook callback, route handler, or render function parameter whose name
    # starts with the option prefix (hook_tracer_) receives that setting's
    # stored value; it must name a declared setting and have its type.
    "SettingsParameterUnknown": (
        8,
        "decorate",
        "Hook.filter callback negative.SettingsParameterUnknown.decorate parameter hook_tracer_greting starts with "
        "hook_tracer_, so it receives a setting, but the plugin has no setting hook_tracer_greting; its settings are "
        "hook_tracer_greeting:String, hook_tracer_shout:Bool",
    ),
    "SettingsParameterTextAsBool": (
        8,
        "decorate",
        "Hook.filter callback negative.SettingsParameterTextAsBool.decorate parameter hook_tracer_greeting receives the "
        "setting hook_tracer_greeting, which is a text field (String), but it is declared Bool",
    ),
    "SettingsParameterBoolAsText": (
        8,
        "show",
        "Rest.get handler negative.SettingsParameterBoolAsText.show parameter hook_tracer_shout receives the setting "
        "hook_tracer_shout, which is a checkbox (Bool), but it is declared String",
    ),
    # The split by name is never ambiguous: settings come after every WordPress value.
    "SettingsParameterBeforeArgument": (
        8,
        "decorate",
        "Hook.filter callback negative.SettingsParameterBeforeArgument.decorate parameter title follows the setting "
        "parameter hook_tracer_greeting; the hook's own arguments come first and the settings after them, because a "
        "parameter whose name starts with hook_tracer_ receives a setting",
    ),
    # A filter's first parameter named like a declared setting of the same type
    # fails; it is never silently filled with the setting instead of the title.
    "SettingsParameterFiltered": (
        14,
        "decorate",
        "Hook.filter callback negative.SettingsParameterFiltered.decorate parameter hook_tracer_greeting starts with "
        "hook_tracer_, so it receives a setting, but `the_title` passes the filtered value `title:String` first; name "
        "the first parameter without that prefix",
    ),
    "SettingsRouteGroup": (
        8,
        '"/todos/{hook_tracer_id}"',
        "Rest.get path /todos/{hook_tracer_id} names {hook_tracer_id}, but a handler parameter whose name starts with "
        "hook_tracer_ receives a setting, not a path value; rename the value",
    ),
    # options.php checks manage_options when it saves any settings page.
    "SettingsCapabilityNotManageOptions": (
        13,
        "Capability.EditPosts",
        "SettingsPage.options capability must be Capability.ManageOptions, not `edit_posts`: options.php, which saves "
        "every settings page, checks manage_options",
    ),
    # A sanitize callback is not a place that reads settings.
    "SettingsSanitizeParameter": (
        15,
        "cleanWith",
        "Setting.field sanitize callback negative.SettingsSanitizeParameter.cleanWith parameter hook_tracer_shout asks "
        "for a setting, but WordPress passes a sanitize callback only the submitted value; read settings in a hook "
        "callback, a route handler, or a dynamic block's render function",
    ),
    # The private stock compile checks the planned hook callbacks and route
    # handlers by name and type (WordPress.checkPrivateCallbacks), so a
    # rewritten plan cannot feed a setting into a WordPress argument or swap two
    # settings of one type. Compiled with the planned signature (FIXTURE_DEFINES).
    "PrivateArgumentRenamed": (
        10,
        "lines 10-12",
        "The plugin plan has the adapter call negative.PrivateArgumentRenamed.noteMenu(hook_tracer_greeting:String), but "
        "negative.PrivateArgumentRenamed.noteMenu is (context : String) -> Void; the adapter passes each value by the "
        "planned parameter's name (a setting for a name with the option prefix), so the parameters must match in name, "
        "type, and order",
    ),
    "PrivateSettingsSwap": (
        10,
        "lines 10-12",
        "The plugin plan has the adapter call negative.PrivateSettingsSwap.note(hook_tracer_signature:String, "
        "hook_tracer_greeting:String), but negative.PrivateSettingsSwap.note is (hook_tracer_greeting : String, "
        "hook_tracer_signature : String) -> Void; the adapter passes each value by the planned parameter's name (a "
        "setting for a name with the option prefix), so the parameters must match in name, type, and order",
    ),
    # A rewritten plan that turns a filter callback into an action plans a Void
    # result; the private compile compares it with the real method.
    "PrivateReturnChanged": (
        10,
        "lines 10-12",
        "The plugin plan has the adapter call negative.PrivateReturnChanged.decorate(title:String) for a Void result, but "
        "negative.PrivateReturnChanged.decorate is (title : String) -> String; a filter adapter returns the callback's "
        "result and an action adapter drops it, so the return type must match the plan",
    ),
    # A rewritten plan that changes a route's answer fails in the private compile, at the handler.
    "PrivateResponseChanged": (
        9,
        "lines 9-11",
        "The plugin plan has the REST adapter check negative.PrivateResponseChanged.all for the answer Array<String>, "
        "but negative.PrivateResponseChanged.all returns Array<{id:Int,title:String}>; the adapter checks each answer "
        "against the planned type, so it must be the type the method returns",
    ),
    # Compiled with wordpress-hx-block-renders naming render (see FIXTURE_DEFINES).
    "SettingsRenderUnknown": (
        25,
        "lines 25-27",
        "Render function negative.SettingsRenderUnknown.render (dynamic block hook-tracer/card) parameter "
        "hook_tracer_footer starts with hook_tracer_, so it receives a setting, but the plugin has no setting "
        "hook_tracer_footer; its settings are hook_tracer_greeting:String",
    ),
}

NEGATIVE_HELPERS = {"NegativeTitles", "NegativeTodo", "NegativeTodos", "NegativeSettings"}

# Negative fixtures compiled under another project identity (the default is hook-tracer).
PROJECT_IDS = {"SettingsCoreGroup": "media", "RouteDefaultNamespaceWp": "wp", "RouteDefaultNamespaceOembed": "oembed"}

# Negative fixtures that use cast, written by this script into a scratch
# source root at run time: the repository's weak-type guard refuses cast in
# every tracked Haxe file. (case: (line, token, message, source)).
GENERATED_NEGATIVES = {
    "RouteCapabilityCast": (
        7,
        'cast "edit_posts"',
        "Rest.get permission may not convert a value to a Capability, which would admit any capability name; write a "
        'Capability constant, such as UserCan(EditPosts), or UserCan(Capability.custom("manage_recipes"))',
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
    # An inline constant made with cast is not a Capability constant.
    "RouteCapabilityInlineCast": (
        8,
        "Everyone",
        'UserCan needs a Capability constant, such as UserCan(EditPosts), or Capability.custom("exist") for a capability '
        "that the constants do not list",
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

# Render functions the editor entry would name: wphx passes them to the stock
# compile as <block>=<class>.<method>(<attributes>), and the macro records the
# settings each one takes after the attributes.
FIXTURE_DEFINES = {
    "fixture.settings.Site": ["-D", "wordpress-hx-block-renders=hook-tracer/card=fixture.markup.Card.render(title:String,count:Int)"],
    "negative.SettingsRenderUnknown": [
        "-D",
        "wordpress-hx-block-renders=hook-tracer/card=negative.SettingsRenderUnknown.render(title:String)",
    ],
    "negative.PrivateArgumentRenamed": [
        "-D",
        "wordpress-hx-private-callbacks=negative.PrivateArgumentRenamed.noteMenu(hook_tracer_greeting:String)",
        "--macro",
        "wordpresshx.WordPress.checkPrivateCallbacks()",
    ],
    "negative.PrivateReturnChanged": [
        "-D",
        "wordpress-hx-private-callbacks=negative.PrivateReturnChanged.decorate(title:String):Void",
        "--macro",
        "wordpresshx.WordPress.checkPrivateCallbacks()",
    ],
    "negative.PrivateSettingsSwap": [
        "-D",
        "wordpress-hx-private-callbacks=negative.PrivateSettingsSwap.note(hook_tracer_signature:String,hook_tracer_greeting:String)",
        "--macro",
        "wordpresshx.WordPress.checkPrivateCallbacks()",
    ],
    "negative.PrivateResponseChanged": [
        "-D",
        "wordpress-hx-private-responses=negative.PrivateResponseChanged.all=Array<String>",
        "--macro",
        "wordpresshx.WordPress.checkPrivateCallbacks()",
    ],
}


def compile_fixture(
    module: str, plan: Path, project_id: str = "hook-tracer", root: Path = FIXTURES
) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [
            "haxe",
            "-cp",
            str(API),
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
            "--no-output",
            *FIXTURE_DEFINES.get(module, []),
        ],
        cwd=root,
        text=True,
        capture_output=True,
        check=False,
    )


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


POSITIVE_PLANS = ("hooks", "rest", "settings", "markup", "declared", "wpslug", "core")


def check_codec_round_trip(scratch: Path) -> None:
    """Both targets of the plan codec must read and write every plan as the macro wrote it."""
    arguments = ["-cp", str(PACKAGE / "src"), "-cp", str(API), "-cp", str(FIXTURES / "codec"), "-main", "PlanRoundTrip"]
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
        ["haxe", "-cp", str(API), "-cp", "src", "-main", "contracts.PrintCoreContracts", "--interp"],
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
        "Warning : `add_term_relationship` has a generated WordPress 7.0 contract, CoreHooks.addTermRelationship "
        "(objectId:Int, ttId:Int, taxonomy:String) -> Void; this declaration replaces it in this plugin",
    ),
    (
        8,
        '"dashboard_secondary_items"',
        "Warning : `dashboard_secondary_items` has no generated WordPress 7.0 contract, because "
        "scripts/wordpress-hooks/overrides.json removes it: documented as string $items, but "
        "wp-admin/includes/dashboard.php line 1617 passes the integer 3. This declaration is the plugin's own contract",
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


def check_contract_table() -> None:
    result = subprocess.run(
        ["haxe", "-cp", str(API), "-cp", "src", "-main", "contracts.PrintContracts", "--interp"],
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
    }
}

namespace {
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
    );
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
# also after a _doing_it_wrong that throws.
ADAPTER_BEHAVIOR = {
    "calls": ["onSave(7,true)", "onSave(7,true)", "shout(seed)"],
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
    "recorderOther": [True, False, True, False],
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
            "-cp",
            str(API),
            "-cp",
            str(REPOSITORY / "compiler/reflaxe.php/src"),
            "-cp",
            str(REPOSITORY / "compiler/wordpress/src"),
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
    bridge = adapters / "PrivateBridge.php"
    bridge.write_text(printed.stdout, encoding="utf-8")
    runner = adapters / "run-adapters.php"
    runner.write_text(ADAPTER_RUNNER, encoding="utf-8")
    matches = adapters / "type-matches.php"
    matches.write_bytes((REPOSITORY / "scripts/wordpress-hooks/type-matches.php").read_bytes())
    runs = [["php", "-d", "error_reporting=-1", str(runner), str(bridge), str(matches)]]
    for image in php_images():
        runs.append(
            [
                "docker", "run", "--rm", "--network", "none",
                "--mount", f"type=bind,src={adapters},dst=/work,readonly",
                image, "php", "-d", "error_reporting=-1", "/work/run-adapters.php", "/work/PrivateBridge.php", "/work/type-matches.php",
            ]
        )  # fmt: skip
    for command in runs:
        executed = subprocess.run(command, text=True, capture_output=True, check=False)
        label = "host php" if command[0] == "php" else command[-7]
        if executed.returncode != 0 or executed.stderr or json.loads(executed.stdout) != ADAPTER_BEHAVIOR:
            raise SystemExit(f"{label}: generated hook adapters behaved unexpectedly:\n{executed.stdout}{executed.stderr}")


REST_ADAPTER_RUNNER = r"""<?php
declare(strict_types=1);

namespace {
    // Like WordPress 7.0 for a GET request, get_param() prefers the query
    // string to the matched path; get_url_params() returns only the path.
    class WP_REST_Request
    {
        /** @var array<string, mixed> */
        private $url;
        /** @var array<string, mixed> */
        private $query;

        /**
         * @param array<string, mixed> $url
         * @param array<string, mixed> $query
         */
        public function __construct(array $url, array $query = array())
        {
            $this->url = $url;
            $this->query = $query;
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
        /** @var mixed */
        public $data;

        /** @param mixed $data */
        public function __construct(string $code = '', string $message = '', $data = '')
        {
            $this->code = $code;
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

namespace Private\Probe {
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
    \Private\Probe\Notes::$next = (object) array('id' => 7, 'title' => 'Note 7', 'done' => false, 'secret' => 'not declared');
    $results['record'] = $describe(\Acme\Probe\PrivateBridge::show(new \WP_REST_Request(array('id' => 7), array('id' => 99))));
    $results['textId'] = $describe(\Acme\Probe\PrivateBridge::show(new \WP_REST_Request(array('id' => '7'))));
    // Another plugin can change the request; a PHP int outside Haxe's 32-bit Int range is not an Int.
    $results['wideId'] = $describe(\Acme\Probe\PrivateBridge::show(new \WP_REST_Request(array('id' => 4294967301))));
    \Private\Probe\Notes::$next = null;
    $results['nullRecord'] = $describe(\Acme\Probe\PrivateBridge::show(new \WP_REST_Request(array('id' => 8))));
    \Private\Probe\Notes::$next = (object) array('id' => 9, 'title' => 9, 'done' => true);
    $results['wrongField'] = $describe(\Acme\Probe\PrivateBridge::show(new \WP_REST_Request(array('id' => 9))));
    \Private\Probe\Notes::$next = (object) array('id' => 4294967301, 'title' => 'Wide', 'done' => false);
    $results['wideField'] = $describe(\Acme\Probe\PrivateBridge::show(new \WP_REST_Request(array('id' => 10))));
    $results['noParameters'] = $describe(\Acme\Probe\PrivateBridge::status(new \WP_REST_Request(array())));
    $results['pathString'] = $describe(\Acme\Probe\PrivateBridge::greet(new \WP_REST_Request(array('name' => 'ada'), array('name' => 'mallory'))));
    $results['invalidUtf8'] = $describe(\Acme\Probe\PrivateBridge::greet(new \WP_REST_Request(array('name' => "\xFF"))));
    // A handler that returns Null<Record>: null is 404, a record is 200, a wrong record is still 500.
    \Private\Probe\Notes::$next = null;
    $results['foundNull'] = $describe(\Acme\Probe\PrivateBridge::find(new \WP_REST_Request(array('id' => 11))));
    \Private\Probe\Notes::$next = (object) array('id' => 12, 'title' => 'Note 12');
    $results['foundRecord'] = $describe(\Acme\Probe\PrivateBridge::find(new \WP_REST_Request(array('id' => 12))));
    \Private\Probe\Notes::$next = (object) array('id' => 13, 'title' => false);
    $results['foundWrongField'] = $describe(\Acme\Probe\PrivateBridge::find(new \WP_REST_Request(array('id' => 13))));
    $results['foundTextId'] = $describe(\Acme\Probe\PrivateBridge::find(new \WP_REST_Request(array('id' => '14'))));
    // Array<{id:Int, tags:Array<String>}>: each item and each tag is checked; undeclared fields are dropped.
    $list = static function (array $items): \Private\Probe\Array_hx {
        return new \Private\Probe\Array_hx($items);
    };
    \Private\Probe\Notes::$next = $list(array(
        (object) array('id' => 1, 'tags' => $list(array('soup', 'quick')), 'secret' => 'not declared'),
        (object) array('id' => 2, 'tags' => $list(array())),
    ));
    $results['recentRecords'] = $describe(\Acme\Probe\PrivateBridge::recent(new \WP_REST_Request(array())));
    \Private\Probe\Notes::$next = $list(array());
    $results['recentEmpty'] = $describe(\Acme\Probe\PrivateBridge::recent(new \WP_REST_Request(array())));
    // The handler's own Array result is read through haxe_items too: null or a PHP array answers 500.
    \Private\Probe\Notes::$next = null;
    $results['recentNull'] = $describe(\Acme\Probe\PrivateBridge::recent(new \WP_REST_Request(array())));
    \Private\Probe\Notes::$next = array((object) array('id' => 1, 'tags' => $list(array())));
    $results['recentPhpArray'] = $describe(\Acme\Probe\PrivateBridge::recent(new \WP_REST_Request(array())));
    \Private\Probe\Notes::$next = $list(array((object) array('id' => 3, 'tags' => $list(array(5)))));
    $results['recentWrongTag'] = $describe(\Acme\Probe\PrivateBridge::recent(new \WP_REST_Request(array())));
    \Private\Probe\Notes::$next = $list(array((object) array('id' => 4294967301, 'tags' => $list(array()))));
    $results['recentWideId'] = $describe(\Acme\Probe\PrivateBridge::recent(new \WP_REST_Request(array())));
    \Private\Probe\Notes::$next = $list(array((object) array('id' => 5, 'tags' => array('soup'))));
    $results['recentTagsNotHaxe'] = $describe(\Acme\Probe\PrivateBridge::recent(new \WP_REST_Request(array())));
    // {site:String, author:{name:String, posts:Int}, counts:Array<Int>}.
    \Private\Probe\Notes::$next = (object) array(
        'site' => 'Kitchen',
        'author' => (object) array('name' => 'Ada', 'posts' => 3, 'secret' => 'not declared'),
        'counts' => $list(array(1, 2)),
    );
    $results['summaryRecord'] = $describe(\Acme\Probe\PrivateBridge::summary(new \WP_REST_Request(array())));
    \Private\Probe\Notes::$next = (object) array('site' => 'Kitchen', 'author' => null, 'counts' => $list(array()));
    $results['summaryNoAuthor'] = $describe(\Acme\Probe\PrivateBridge::summary(new \WP_REST_Request(array())));
    \Private\Probe\Notes::$next = (object) array('site' => 'Kitchen', 'author' => (object) array('name' => 'Ada', 'posts' => 3), 'counts' => null);
    $results['summaryNoCounts'] = $describe(\Acme\Probe\PrivateBridge::summary(new \WP_REST_Request(array())));
    \Private\Probe\Notes::$next = (object) array(
        'site' => 'Kitchen',
        'author' => (object) array('name' => 'Ada', 'posts' => 3),
        'counts' => $list(array('1')),
    );
    $results['summaryTextCount'] = $describe(\Acme\Probe\PrivateBridge::summary(new \WP_REST_Request(array())));
    $results['permission'] = \Acme\Probe\PrivateBridge::can_edit_posts(new \WP_REST_Request(array()));
    echo json_encode(array('calls' => \Private\Probe\Notes::$calls, 'checked' => $checked, 'results' => $results)), "\n";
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
# null), at the top or nested, answers 500.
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
        "permission": True,
    },
}


def check_rest_adapter_shapes(scratch: Path) -> None:
    printed = subprocess.run(
        [
            "haxe",
            "-cp",
            str(PACKAGE / "src"),
            "-cp",
            str(PACKAGE / "project-api"),
            "-cp",
            str(REPOSITORY / "compiler/reflaxe.php/src"),
            "-cp",
            str(REPOSITORY / "compiler/wordpress/src"),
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
    bridge = scratch / "RestBridge.php"
    bridge.write_text(printed.stdout, encoding="utf-8")
    runner = scratch / "run-rest-adapters.php"
    runner.write_text(REST_ADAPTER_RUNNER, encoding="utf-8")
    executed = subprocess.run(["php", str(runner), str(bridge)], text=True, capture_output=True, check=False)
    if executed.returncode != 0 or executed.stderr or json.loads(executed.stdout) != REST_ADAPTER_BEHAVIOR:
        raise SystemExit(f"generated REST adapters behaved unexpectedly:\n{executed.stdout}{executed.stderr}")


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

    final class Site
    {
        /** @var list<string> */
        public static $calls = array();

        public static function sign(string $title, string $probe_plugin_greeting, bool $probe_plugin_shout): string
        {
            self::$calls[] = 'sign(' . $title . ',' . $probe_plugin_greeting . ',' . ($probe_plugin_shout ? 'true' : 'false') . ')';
            return $title . ' - ' . $probe_plugin_greeting . ($probe_plugin_shout ? '!' : '');
        }

        public static function announce(bool $probe_plugin_shout): void
        {
            self::$calls[] = 'announce(' . ($probe_plugin_shout ? 'true' : 'false') . ')';
        }
    }
}

// Stands in for the reflaxe.php class of the markup-package intro. The bridge
// declares strict_types, so a value of another type would be a TypeError here.
namespace Acme\Probe\Markup {
    final class WelcomeIntro
    {
        public static function render(string $probe_plugin_welcome, bool $probe_plugin_loud): string
        {
            return '[intro:' . $probe_plugin_welcome . ':' . ($probe_plugin_loud ? 'loud' : 'quiet') . ']';
        }
    }
}

namespace {
    $options = array();
    $errors = array();
    $wrong = array();
    $can = false;

    function _doing_it_wrong(string $function, string $message, string $version): void
    {
        global $wrong;
        $wrong[] = $function;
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
    $options['probe_plugin_greeting'] = '"><script>alert(1)</script>';
    $results['textField'] = capture(array($bridge, 'field_probe_plugin_greeting'));
    $options['probe_plugin_greeting'] = false;
    $results['textFieldNotString'] = capture(array($bridge, 'field_probe_plugin_greeting'));
    $results['boxFieldStored'] = capture(array($bridge, 'field_probe_plugin_shout'));
    $options['probe_plugin_shout'] = '';
    $results['boxFieldEmpty'] = capture(array($bridge, 'field_probe_plugin_shout'));
    $results['pageWithoutCapability'] = capture(array($bridge, 'render_probe_plugin'));
    $results['introPageWithoutCapability'] = capture(array($bridge, 'render_probe_plugin_welcome'));
    $can = true;
    $results['pageWithCapability'] = capture(array($bridge, 'render_probe_plugin'));
    $results['introPageDefaults'] = capture(array($bridge, 'render_probe_plugin_welcome'));
    $options['probe_plugin_welcome'] = '"><script>alert(1)</script>';
    $options['probe_plugin_loud'] = '1';
    $results['introPageStored'] = capture(array($bridge, 'render_probe_plugin_welcome'));
    $options['probe_plugin_welcome'] = array('x');
    $options['probe_plugin_loud'] = 'yes';
    $results['introPageOtherTypes'] = capture(array($bridge, 'render_probe_plugin_welcome'));
    $options['probe_plugin_loud'] = true;
    $results['introPageCheckedInRequest'] = capture(array($bridge, 'render_probe_plugin_welcome'));
    // A filter callback with setting parameters: WordPress passes the title only,
    // and the adapter passes each setting as its field shows it.
    $options['probe_plugin_greeting'] = 'Hello';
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
    // An action that takes only a setting: WordPress passes nothing (accepted_args 0).
    $options['probe_plugin_shout'] = '1';
    $results['announceChecked'] = $bridge::announce();
    $options['probe_plugin_shout'] = 'yes';
    $results['announceOther'] = $bridge::announce();
    echo json_encode(array(
        'calls' => \Private\probe\Greeting::$calls,
        'errors' => $errors,
        'results' => $results,
        'siteCalls' => \Private\probe\Site::$calls,
        'wrong' => $wrong,
    )), "\n";
}
"""

# Hand-written: only values of the setting's type reach the typed methods; any
# other value keeps the stored value (or the type's empty value when the stored
# value has another type) and reports one settings error where WordPress has
# loaded add_settings_error. A checkbox reads null, false, "" and "0" as
# unchecked and true and "1" as checked.
SETTINGS_ERRORS = ["probe_plugin_greeting"] * 6 + ["probe_plugin_shout"] * 3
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
        "textArrayOverInvalidStored": "",
        "boxUnchecked": False,
        "boxChecked": True,
        "boxEmpty": False,
        "boxZero": False,
        "boxFalse": False,
        "boxTrue": True,
        "boxOther": True,
        "boxInt": True,
        "boxObject": True,
        "textField": '<input type="text" id="probe_plugin_greeting" name="probe_plugin_greeting" '
        'value="[esc_attr:"><script>alert(1)</script>]" class="regular-text">',
        "textFieldNotString": '<input type="text" id="probe_plugin_greeting" name="probe_plugin_greeting" '
        'value="[esc_attr:]" class="regular-text">',
        "boxFieldStored": '<input type="checkbox" id="probe_plugin_shout" name="probe_plugin_shout" value="1" checked>',
        "boxFieldEmpty": '<input type="checkbox" id="probe_plugin_shout" name="probe_plugin_shout" value="1">',
        "pageWithoutCapability": "",
        "pageWithCapability": '<div class="wrap"><h1>[esc_html:Greeting settings]</h1>'
        '<form action="options.php" method="post">[settings_fields:probe-plugin]'
        "[do_settings_sections:probe-plugin][submit_button]</form></div>",
        # The intro page prints the markup class's result between the heading
        # and the native form, with each value as its field shows it: text that
        # is not a string is empty, and only true or "1" is a checked box.
        "introPageWithoutCapability": "",
        "introPageDefaults": '<div class="wrap"><h1>[esc_html:Greeting settings]</h1>[intro::quiet]'
        '<form action="options.php" method="post">[settings_fields:probe-plugin-welcome]'
        "[do_settings_sections:probe-plugin-welcome][submit_button]</form></div>",
        "introPageStored": '<div class="wrap"><h1>[esc_html:Greeting settings]</h1>[intro:"><script>alert(1)</script>:loud]'
        '<form action="options.php" method="post">[settings_fields:probe-plugin-welcome]'
        "[do_settings_sections:probe-plugin-welcome][submit_button]</form></div>",
        "introPageOtherTypes": '<div class="wrap"><h1>[esc_html:Greeting settings]</h1>[intro::quiet]'
        '<form action="options.php" method="post">[settings_fields:probe-plugin-welcome]'
        "[do_settings_sections:probe-plugin-welcome][submit_button]</form></div>",
        "introPageCheckedInRequest": '<div class="wrap"><h1>[esc_html:Greeting settings]</h1>[intro::loud]'
        '<form action="options.php" method="post">[settings_fields:probe-plugin-welcome]'
        "[do_settings_sections:probe-plugin-welcome][submit_button]</form></div>",
        # The filter gets the setting values by the same rule: a stored array is
        # empty text and "yes" is an unchecked box, never a TypeError in the
        # strictly typed callback. A null title skips it and returns null.
        "signStored": "Title - Hello!",
        "signOtherTypes": "Title - ",
        "signMismatch": None,
        "signIntegers": "Title - ",
        "signMissingTextChecked": "Title - !",
        "signMissing": "Title - ",
        "settingMethodPrivate": True,
        "announceChecked": None,
        "announceOther": None,
    },
    "siteCalls": [
        "sign(Title,Hello,true)",
        "sign(Title,,false)",
        "sign(Title,,false)",
        "sign(Title,,true)",
        "sign(Title,,false)",
        "announce(true)",
        "announce(false)",
    ],
    "wrong": ["Acme\\Probe\\PrivateBridge::sign"],
}


def check_settings_adapter(scratch: Path) -> None:
    printed = subprocess.run(
        [
            "haxe",
            "-cp",
            str(PACKAGE / "src"),
            "-cp",
            str(API),
            "-cp",
            str(REPOSITORY / "compiler/reflaxe.php/src"),
            "-cp",
            str(REPOSITORY / "compiler/wordpress/src"),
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


def check_negative(scratch: Path, case: str, line: int, token: str, message: str, root: Path = FIXTURES) -> None:
    plan = scratch / f"{case}.json"
    result = compile_fixture(f"negative.{case}", plan, PROJECT_IDS.get(case, "hook-tracer"), root)
    if result.returncode == 0:
        raise SystemExit(f"{case}: compiled, but a positioned error was expected")
    first = result.stderr.strip().splitlines()[0] if result.stderr.strip() else ""
    match = ERROR.match(first)
    if match is None:
        raise SystemExit(f"{case}: error has no Haxe source position:\n{result.stderr}")
    if match["path"] != f"src/negative/{case}.hx" or int(match["line"]) != line:
        raise SystemExit(f"{case}: error points at {match['path']}:{match['line']}, expected line {line}:\n{first}")
    if match["first"] is not None:
        covered = f"lines {match['first']}-{match['last']}"
    else:
        source_line = (root / match["path"]).read_text(encoding="utf-8").splitlines()[line - 1]
        covered = source_line[int(match["start"]) - 1 : int(match["end"]) - 1]
    if covered != token:
        raise SystemExit(f"{case}: error range covers {covered!r}, expected {token!r}:\n{first}")
    if match["message"] != message:
        raise SystemExit(f"{case}: unexpected message:\n  actual:   {match['message']}\n  expected: {message}")


def main() -> None:
    version = subprocess.run(["haxe", "--version"], text=True, capture_output=True, check=True).stdout.strip()
    if version != "4.3.7":
        raise SystemExit(f"project API hook test requires Haxe 4.3.7, found {version}")
    fixtures = sorted(path.stem for path in (FIXTURES / "src/negative").glob("*.hx") if path.stem not in NEGATIVE_HELPERS)
    if fixtures != sorted(NEGATIVE_CASES):
        raise SystemExit(f"negative fixture files and expectations differ: {fixtures} vs {sorted(NEGATIVE_CASES)}")
    with tempfile.TemporaryDirectory(prefix="wordpresshx-project-api-") as raw:
        scratch = Path(raw)
        check_contract_table()
        check_core_contracts()
        check_adapter_shapes(scratch)
        check_rest_adapter_shapes(scratch)
        check_settings_adapter(scratch)
        check_positive(scratch, "fixture.hooks.Site", "hooks-plan.json")
        check_positive(scratch, "fixture.rest.Site", "rest-plan.json")
        check_positive(scratch, "fixture.settings.Site", "settings-plan.json")
        check_positive(scratch, "fixture.lanes.Site", "markup-plan.json")
        check_positive(scratch, "fixture.declared.Site", "declared-plan.json")
        check_positive(scratch, "fixture.wpslug.Site", "wpslug-plan.json", "wp-probe")
        check_positive(scratch, "fixture.core.Site", "core-plan.json")
        check_redeclared(scratch)
        check_codec_round_trip(scratch)
        for case, (line, token, message) in NEGATIVE_CASES.items():
            check_negative(scratch, case, line, token, message)
        # The generated fixtures' root holds them and a copy of the API's source root layout.
        generated = scratch / "generated"
        (generated / "src/negative").mkdir(parents=True)
        for case, (line, token, message, source) in GENERATED_NEGATIVES.items():
            (generated / "src/negative" / f"{case}.hx").write_text(source, encoding="utf-8")
            check_negative(scratch, case, line, token, message, generated)
    print(
        "WordPressHx project API hooks, routes, and settings passed: contract table, hook, REST, and settings adapter "
        f"shapes, {len(POSITIVE_PLANS)} positive plans read and written alike on Node and the Haxe interpreter, "
        f"{len(NEGATIVE_CASES) + len(GENERATED_NEGATIVES)} positioned compile errors, "
        f"{len(REDECLARED_WARNINGS)} positioned warnings of re-declared core hooks"
    )


if __name__ == "__main__":
    main()
    sys.exit(0)
