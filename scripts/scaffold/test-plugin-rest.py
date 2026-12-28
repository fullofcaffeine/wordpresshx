#!/usr/bin/env python3
"""Prove a Haxe-only plugin's typed REST routes, declared hooks, and plugin ZIP in real WordPress 7.0.

The test scaffolds a plugin project, declares eleven GET routes and five write
routes (POST, PUT, PATCH, DELETE, whose handlers take typed JSON bodies) in
Haxe, four of them with typed query values, and declares a custom filter and a custom action with
Hook.declareFilter and Hook.declareAction, with one callback each. The callbacks fire four more
hooks of the plugin with apply and fire. It builds the project with wphx
and checks the generated registration and adapter PHP against hand-written
expectations. It checks the plugin ZIP that the build writes to
dist/typed-rest.zip: one top-level typed-rest/ folder holding exactly the
plugin's runtime files, in the fixed ZIP form, with no machine paths. A file
wphx does not own at that path stops the build, and files added by hand to the
build folder stay out of the ZIP. It then rewrites the compiler plan through a
project macro and checks that wphx refuses each tampered route and hook
contract, and a renamed callback parameter that only the private compile can
catch.

Nine routes are WordPress abilities too. Another plugin's PHP calls each one
with wp_get_ability()->execute() as an administrator, an author, a subscriber
and a visitor, and three of them run over /wp-abilities/v1, where the other
six are not found.

Finally it installs the ZIP in the locked WordPress 7.0 image the way the
Plugins > Add New Plugin > Upload screen does, once with PclZip and once with
ZipArchive, activates it, and calls the routes over HTTP from this process, a
non-Haxe client, as anonymous, subscriber, and author users with application
passwords. It sends typed, missing, ill-typed and out-of-set query values,
checks the defaults the handler reads and the `args` that the namespace
index shows. It sends the write routes typed, ill-typed, incomplete and
malformed JSON bodies, form bodies, and the wrong methods. It logs the author
in at wp-login.php, as a browser does, and sends write requests with the
author's cookies: with the REST nonce from admin-ajax.php, without one, with
a forged one, and with the `_method` override of a GET request. It captures the
request that WordPress's plugin update check would send to WordPress.org and
checks that the plugin goes out with `Update URI: false`. It fires the declared
filter and action with apply_filters and do_action, as another plugin would,
with matching and with wrongly typed arguments. plugin-rest-listener.php, a
plugin written by hand in PHP, listens to the hooks that the Haxe callbacks
fire: it receives their values, and answers with values of the declared type,
of other types, with nothing and with an exception. It then deactivates and
deletes the plugin as the Plugins screen does, and checks that the files and
the routes are gone.

Every expected status code and JSON body is written by hand from the
WordPress 7.0 REST source: register_rest_route, WP_REST_Server::dispatch and
respond_to_request, WP_REST_Request::sanitize_params, rest_parse_request_arg,
rest_validate_integer_value_from_schema, rest_validate_enum, rest_is_boolean,
rest_validate_value_from_schema, WP_REST_Request::has_valid_params,
WP_REST_Server::get_data_for_route, rest_authorization_required_code,
rest_convert_error_to_response, WP_REST_Request::parse_json_params,
WP_REST_Server::serve_request (the `_method` override) and
match_request_to_handler, and rest_cookie_check_errors. The install and removal expectations come from
Plugin_Upgrader::install, install_strings and check_package, unzip_file,
deactivate_plugins, and delete_plugins. The update check expectations come
from wp_update_plugins (wp-includes/update.php) and get_plugin_data.
"""

from __future__ import annotations

import base64
import getpass
import hashlib
import http.client
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
import zipfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
COMPOSE_FILE = ROOT / "docker/wordpress/compose.yml"
SLUG = "typed-rest"
BRIDGE = "Typed\\Rest\\PrivateBridge"
BOOTSTRAP = "Typed\\Rest\\Bootstrap"


def load_production_helpers():
    """Reuse the exact-Node runtime wrapper and tamper macro of the plugin production test."""
    spec = importlib.util.spec_from_file_location(
        "wordpresshx_plugin_production", ROOT / "scripts/scaffold/test-plugin-production.py"
    )
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


SITE_SOURCE = """package typed.rest;

import wordpresshx.WordPress;

/**
\tEleven GET routes in the default REST namespace, typed-rest/v1; /todos/{id}
\tand /items share one handler. Four of the five write routes share their paths with
\tGET routes. /search, /repeat, PATCH and DELETE read typed query values. Nine routes are
\tabilities too, three of them for callers outside PHP. Two hooks the
\tplugin declares for other code to fire.
**/
final class Site {
\tpublic static final definition = WordPress.plugin({
\t\thooks: [
\t\t\tHook.filter(Todos.todoTitle, Todos.titleWithSaves),
\t\t\tHook.action(Todos.todoSaved, Todos.countSave)
\t\t],
\t\troutes: [
\t\t\tRest.get("/todos/{id}", UserCan(EditPosts), Todos.show, {ability: {
\t\t\t\tname: "find-todo",
\t\t\t\tlabel: "Find a todo",
\t\t\t\tdescription: "Returns the title of one todo, and whether it is done.",
\t\t\t\tshowInRest: true,
\t\t\t\tshowInMcp: true
\t\t\t}}),
\t\t\tRest.get("/items/{id:[^/]+}", Public, Todos.show),
\t\t\tRest.get("/greetings/{name:[a-z-]+}", Public, Todos.greet, {ability: {
\t\t\t\tname: "greet-person",
\t\t\t\tlabel: "Greet a person",
\t\t\t\tdescription: "Greets a person by name."
\t\t\t}}),
\t\t\tRest.get("/lookup/{id}", Public, Todos.lookup, {ability: {
\t\t\t\tname: "look-up-todo",
\t\t\t\tlabel: "Look up a todo",
\t\t\t\tdescription: "Returns one of the todos 1 to 10."
\t\t\t}}),
\t\t\tRest.get("/todos", Public, Todos.all, {ability: {
\t\t\t\tname: "list-todos",
\t\t\t\tlabel: "List the todos",
\t\t\t\tdescription: "Returns every todo."
\t\t\t}}),
\t\t\tRest.get("/none", Public, Todos.none),
\t\t\tRest.get("/scored", Public, Todos.scored),
\t\t\tRest.get("/swatches", Public, Todos.swatches),
\t\t\tRest.get("/faded", Public, Todos.faded),
\t\t\tRest.post("/todos", UserCan(EditPosts), Todos.create, {ability: {
\t\t\t\tname: "add-todo",
\t\t\t\tlabel: "Add a todo",
\t\t\t\tdescription: "Saves a new todo with its tags.",
\t\t\t\tshowInRest: true
\t\t\t}}),
\t\t\tRest.put("/todos/{id}", UserCan(EditPosts), Todos.replace),
\t\t\tRest.patch("/todos/{id}", UserCan(EditPosts), Todos.update, {ability: {
\t\t\t\tname: "change-todo",
\t\t\t\tlabel: "Change a todo",
\t\t\t\tdescription: "Changes the title of a todo, or whether it is done.",
\t\t\t\tshowInRest: true,
\t\t\t\tdestructive: true,
\t\t\t\tidempotent: true
\t\t\t}}),
\t\t\tRest.delete("/todos/{id}", UserCan(EditPosts), Todos.remove),
\t\t\tRest.get("/search", Public, Todos.search, {ability: {
\t\t\t\tname: "search-todos",
\t\t\t\tlabel: "Search the todos",
\t\t\t\tdescription: "Finds todos by their text."
\t\t\t}}),
\t\t\tRest.get("/repeat", Public, Todos.repeat, {ability: {
\t\t\t\tname: "repeat-greeting",
\t\t\t\tlabel: "Repeat a greeting",
\t\t\t\tdescription: "Greets a person, or nobody, as many times as asked, and twice by default."
\t\t\t}}),
\t\t\tRest.post("/boards", UserCan(EditPosts), Todos.board, {ability: {
\t\t\t\tname: "add-board",
\t\t\t\tlabel: "Add a board",
\t\t\t\tdescription: "Saves a board with its columns and the cards of each column."
\t\t\t}})
\t\t]
\t});
}
"""

TODOS_SOURCE = """package typed.rest;

import wordpresshx.WordPress;
import wordpresshx.api.Post;
import wordpresshx.api.PostDate;
import wordpresshx.api.PostStatus;
import wordpresshx.api.PostType;

/** A Post with one more field, declared here: its fields come from two files. */
typedef Scored = {> Post, final score:Int;}

typedef Todo = {
\tfinal id:Int;
\tfinal title:String;
\tfinal done:Bool;
}

typedef Greeting = {
\tfinal message:String;
\tfinal length:Int;
}

/** A route answers a shade as its value, which must be one of these constants. */
enum abstract Shade(String) {
\tfinal Light = "light";
\tfinal Dusk = "dusk; late";
}

typedef Swatch = {
\tfinal name:String;
\tfinal shade:Shade;
}

/** A new todo, as a client sends it in a JSON body; it may leave the note out. */
typedef NewTodo = {
\tfinal title:String;
\tfinal ?note:String;
\tfinal tags:Array<String>;
\tfinal shade:Shade;
}

/** The fields of a todo that a PATCH request may change; it sends only those. */
typedef TodoChanges = {
\tfinal ?title:String;
\tfinal ?done:Bool;
}

/** A rank that a query string sends as its number. */
enum abstract Rank(Int) to Int {
\tfinal Low = 1;
\tfinal High = 2;
}

/** `DELETE /todos/{id}?force=true` deletes the todo; without `force`, it goes to the trash. */
typedef RemoveOptions = {
\t@:default(false) final force:Bool;
}

typedef UpdateOptions = {
\tfinal ?notify:Bool;
}

/** The query values of /search: required, optional and with a default, of each type a query string carries. */
typedef TodoSearch = {
\tfinal text:String;
\t@:default(1) final page:Int;
\tfinal ?done:Bool;
\t@:default(Light) final shade:Shade;
\tfinal ?rank:Rank;
\t@:default("title") final sort:String;
}

/** What /search read from the query string. */
typedef Found = {
\tfinal text:String;
\tfinal page:Int;
\tfinal done:String;
\tfinal shade:Shade;
\tfinal rank:Int;
\tfinal sort:String;
}

/** Query values that may all be left out. */
typedef Repeat = {
\t@:default(2) final times:Int;
\tfinal ?name:String;
}

typedef Column = {
\tfinal name:String;
\tfinal cards:Array<String>;
}

/** A body with a list inside the records of a list, an optional list and an Int. */
typedef NewBoard = {
\tfinal columns:Array<Column>;
\tfinal ?labels:Array<String>;
\tfinal limit:Int;
}

/** What a write handler read from the body. */
typedef Saved = {
\tfinal id:Int;
\tfinal title:String;
\tfinal note:String;
\tfinal tags:Int;
\tfinal shade:Shade;
}

final class Todos {
\t/** Other code fires `apply_filters( 'typed_rest_todo_title', $title, $todo_id )`. */
\tpublic static final todoTitle:FilterHook<(title:String, todoId:Int) -> String> = Hook.declareFilter("typed_rest_todo_title");

\t/** Other code fires `do_action( 'typed_rest_todo_saved', $todo_id, $done )`. */
\tpublic static final todoSaved:ActionHook<(todoId:Int, done:Bool) -> Void> = Hook.declareAction("typed_rest_todo_saved");

\t/** The plugin fires these four, for other plugins to listen to. */
\tpublic static final titleText:FilterHook<(text:String, todoId:Int) -> String> = Hook.declareFilter("typed_rest_title_text");

\tpublic static final saveStep:FilterHook<(step:Int, todoId:Int) -> Int> = Hook.declareFilter("typed_rest_save_step");
\tpublic static final tellSaves:FilterHook<(tell:Bool, todoId:Int) -> Bool> = Hook.declareFilter("typed_rest_tell_saves");
\tpublic static final savesCounted:ActionHook<(saves:Int, todoId:Int, many:Bool) -> Void> = Hook.declareAction("typed_rest_saves_counted");

\tstatic var saves = 0;

\tpublic static function titleWithSaves(title:String, todoId:Int):String {
\t\treturn titleText.apply(title + " #" + todoId + " (" + saves + " saves)", todoId);
\t}

\t/** Takes the todo ID only: a prefix of the declared arguments. */
\tpublic static function countSave(todoId:Int):Void {
\t\tif (todoId > 0) {
\t\t\tsaves += saveStep.apply(1, todoId);
\t\t\tif (tellSaves.apply(true, todoId)) {
\t\t\t\tsavesCounted.fire(saves, todoId, saves > 8);
\t\t\t}
\t\t}
\t}

\tpublic static function show(id:Int):Todo {
\t\treturn {id: id, title: "Todo " + id, done: id % 2 == 0};
\t}

\tpublic static function greet(name:String):Greeting {
\t\treturn {message: "Hello, " + name + "!", length: name.length};
\t}

\t/** Todos 1 to 10 exist; for any other id the route answers 404, and 99 breaks the handler. */
\tpublic static function lookup(id:Int):Null<Todo> {
\t\tif (id == 99) {
\t\t\tthrow "the storage of todos is broken";
\t\t}
\t\treturn id >= 1 && id <= 10 ? show(id) : null;
\t}

\t/** An array of records, which WordPress sends as a JSON array. */
\tpublic static function all():Array<Todo> {
\t\treturn [show(1), show(2)];
\t}

\t/** A null that the compiler was told not to see, as one from an extern could be. The route answers 500. */
\t@:nullSafety(Off) public static function none():Array<Todo> {
\t\treturn null;
\t}

\tpublic static function scored():Array<Scored> {
\t\treturn [{id: 7, type: PostType.Post, status: PostStatus.Publish, title: "Pancakes", slug: "pancakes", link: "http://wordpresshx.test/pancakes/", date: PostDate.gmt("2026-12-18T09:30:00"), authorId: 2, parentId: 0, menuOrder: 0, modified: PostDate.gmt("2026-12-19T09:30:00"), score: 3}];
\t}

\tpublic static function swatches():Array<Swatch> {
\t\treturn [{name: "sky", shade: Light}, {name: "evening", shade: Dusk}];
\t}

\t/**
\t\tA value cast to Shade that is none of its constants, as a value read
\t\tfrom storage and cast could be. The route answers 500.
\t**/
\tpublic static function faded():Array<Swatch> {
\t\treturn [{name: "sky", shade: Light}, {name: "old", shade: cast "faded"}];
\t}

\tpublic static function create(body:NewTodo):Saved {
\t\treturn saved(100, body);
\t}

\tpublic static function replace(id:Int, body:NewTodo):Saved {
\t\treturn saved(id, body);
\t}

\tstatic function saved(id:Int, body:NewTodo):Saved {
\t\treturn {
\t\t\tid: id,
\t\t\ttitle: body.title,
\t\t\tnote: body.note == null ? "(no note)" : body.note,
\t\t\ttags: body.tags.length,
\t\t\tshade: body.shade
\t\t};
\t}

\t/** Changes only the fields that the request sends. */
\tpublic static function update(id:Int, query:UpdateOptions, body:TodoChanges):Todo {
\t\tfinal todo = show(id);
\t\tfinal title = body.title == null ? todo.title : body.title;
\t\treturn {id: id, title: query.notify == true ? "[notified] " + title : title, done: body.done == null ? todo.done : body.done};
\t}

\tpublic static function remove(id:Int, query:RemoveOptions):Todo {
\t\treturn {id: id, title: (query.force ? "Deleted " : "Trashed ") + id, done: true};
\t}

\tpublic static function repeat(query:Repeat):Greeting {
\t\treturn {message: query.name == null ? "Hello!" : "Hello, " + query.name + "!", length: query.times};
\t}

\tpublic static function board(body:NewBoard):Greeting {
\t\tfinal columns = [for (column in body.columns) column.name + ": " + column.cards.join(" + ")].join("; ");
\t\treturn {message: columns + (body.labels == null ? "" : " (" + body.labels.join(" + ") + ")"), length: body.limit};
\t}

\tpublic static function search(query:TodoSearch):Found {
\t\treturn {
\t\t\ttext: query.text,
\t\t\tpage: query.page,
\t\t\tdone: query.done == null ? "any" : query.done ? "yes" : "no",
\t\t\tshade: query.shade,
\t\t\trank: query.rank == null ? 0 : query.rank,
\t\t\tsort: query.sort
\t\t};
\t}
}
"""

# Hand-written: the declared filter and action in source order, each with
# accepted_args equal to the hook arguments its callback takes, then one
# removable rest_api_init registration that accepts no arguments.
EXPECTED_REGISTRATIONS = (
    "<?php\n\n"
    "declare(strict_types=1);\n\n"
    "if ( ! defined( 'ABSPATH' ) ) {\n\treturn;\n}\n"
    "\\add_filter( 'typed_rest_todo_title', array( \\Typed\\Rest\\PrivateBridge::class, 'titleWithSaves' ), 10, 2 );\n"
    "\\add_action( 'typed_rest_todo_saved', array( \\Typed\\Rest\\PrivateBridge::class, 'countSave' ), 10, 1 );\n"
    "\\add_action( 'wp_abilities_api_categories_init', array( \\Typed\\Rest\\PrivateBridge::class, 'register_ability_category' ), 10, 0 );\n"
    "\\add_action( 'wp_abilities_api_init', array( \\Typed\\Rest\\PrivateBridge::class, 'register_abilities' ), 10, 0 );\n"
    "\\add_action( 'rest_api_init', array( \\Typed\\Rest\\PrivateBridge::class, 'registerRestRoutes' ), 10, 0 );\n"
)

# Hand-written adapter lines for the declared hooks, the same loose-argument
# adapter as for a reviewed hook: no native parameter types, an exact check of
# each argument (an Int, or its canonical decimal string, within
# -2147483648..2147483647), then the typed call, or _doing_it_wrong and the
# filtered value unchanged or the action skipped.
EXPECTED_HOOK_ADAPTER_LINES = [
    # Set while an adapter reports a mismatch: a nested mismatch inside
    # _doing_it_wrong() returns without reporting again.
    "\tprivate static bool $reporting = false;",
    "\t\tif ( self::$reporting ) {",
    "\t\tself::$reporting = true;",
    "\t\tself::$reporting = false;",
    # The flag is cleared when _doing_it_wrong() throws, too.
    "\t\ttry {",
    "\t\t} catch ( \\Throwable $error ) {",
    "\t\t\tself::$reporting = false;",
    "\t\t\tthrow $error;",
    "\tpublic static function titleWithSaves($title = null, $todoId = null) {",
    "\t\tif ( \\is_string( $title ) && ( \\is_int( $todoId ) || ( \\is_string( $todoId ) && (string) (int) $todoId === $todoId ) ) "
    "&& (int) $todoId >= -2147483648 && (int) $todoId <= 2147483647 ) {",
    "\t\t\t\\_doing_it_wrong( 'Typed\\\\Rest\\\\PrivateBridge::titleWithSaves', 'Typed Rest (typed-rest): typed_rest_todo_title passed "
    "arguments that do not match (string $title, int $todoId); titleWithSaves was skipped and the first argument was returned "
    "unchanged.', '0.0.0' );",
    "\t\treturn $title;",
    "\tpublic static function countSave($todoId = null): void {",
    "\t\tif ( ( \\is_int( $todoId ) || ( \\is_string( $todoId ) && (string) (int) $todoId === $todoId ) ) "
    "&& (int) $todoId >= -2147483648 && (int) $todoId <= 2147483647 ) {",
    "\t\t\t\\_doing_it_wrong( 'Typed\\\\Rest\\\\PrivateBridge::countSave', 'Typed Rest (typed-rest): typed_rest_todo_saved passed "
    "arguments that do not match (int $todoId); countSave was skipped.', '0.0.0' );",
]

# Hand-written: the build's plugin plan records each declared contract once.
EXPECTED_HOOK_CONTRACTS = [
    {
        "kind": "filter",
        "hook": "typed_rest_todo_title",
        "parameters": [{"name": "title", "type": "String"}, {"name": "todoId", "type": "Int"}],
    },
    {
        "kind": "action",
        "hook": "typed_rest_todo_saved",
        "parameters": [{"name": "todoId", "type": "Int"}, {"name": "done", "type": "Bool"}],
    },
]

# Hand-written register_rest_route calls. Each route states its permission; an
# Int value is an integer argument bounded to the Haxe Int range, matched by
# \d+ unless the template gives a pattern; a String value is a string argument.
# The namespace is the plugin slug and /v1. PHP single-quoted strings keep \\d as \d.
EXPECTED_REGISTER_LINES = [
    "\t\t\\register_rest_route( 'typed-rest/v1', '/todos/(?P<id>\\\\d+)', array(",
    "\t\t\t'methods'             => \\WP_REST_Server::READABLE,",
    "\t\t\t'callback'            => array( self::class, 'show' ),",
    "\t\t\t'permission_callback' => array( self::class, 'can_edit_posts' ),",
    "\t\t\t'args'                => array(",
    "\t\t\t\t'id' => array(",
    "\t\t\t\t\t'type'    => 'integer',",
    "\t\t\t\t\t'minimum' => -2147483648,",
    "\t\t\t\t\t'maximum' => 2147483647,",
    "\t\t\t\t),",
    "\t\t\t),",
    "\t\t) );",
    "\t\t\\register_rest_route( 'typed-rest/v1', '/items/(?P<id>[^/]+)', array(",
    "\t\t\t'methods'             => \\WP_REST_Server::READABLE,",
    "\t\t\t'callback'            => array( self::class, 'show' ),",
    "\t\t\t'permission_callback' => '__return_true',",
    "\t\t\t'args'                => array(",
    "\t\t\t\t'id' => array(",
    "\t\t\t\t\t'type'    => 'integer',",
    "\t\t\t\t\t'minimum' => -2147483648,",
    "\t\t\t\t\t'maximum' => 2147483647,",
    "\t\t\t\t),",
    "\t\t\t),",
    "\t\t) );",
    "\t\t\\register_rest_route( 'typed-rest/v1', '/greetings/(?P<name>[a-z-]+)', array(",
    "\t\t\t'methods'             => \\WP_REST_Server::READABLE,",
    "\t\t\t'callback'            => array( self::class, 'greet' ),",
    "\t\t\t'permission_callback' => '__return_true',",
    "\t\t\t'args'                => array(",
    "\t\t\t\t'name' => array(",
    "\t\t\t\t\t'type' => 'string',",
    "\t\t\t\t),",
    "\t\t\t),",
    "\t\t) );",
    "\t\t\\register_rest_route( 'typed-rest/v1', '/lookup/(?P<id>\\\\d+)', array(",
    "\t\t\t'methods'             => \\WP_REST_Server::READABLE,",
    "\t\t\t'callback'            => array( self::class, 'lookup' ),",
    "\t\t\t'permission_callback' => '__return_true',",
    "\t\t\t'args'                => array(",
    "\t\t\t\t'id' => array(",
    "\t\t\t\t\t'type'    => 'integer',",
    "\t\t\t\t\t'minimum' => -2147483648,",
    "\t\t\t\t\t'maximum' => 2147483647,",
    "\t\t\t\t),",
    "\t\t\t),",
    "\t\t) );",
    "\t\t\\register_rest_route( 'typed-rest/v1', '/todos', array(",
    "\t\t\t'methods'             => \\WP_REST_Server::READABLE,",
    "\t\t\t'callback'            => array( self::class, 'all' ),",
    "\t\t\t'permission_callback' => '__return_true',",
    "\t\t) );",
    "\t\t\\register_rest_route( 'typed-rest/v1', '/none', array(",
    "\t\t\t'methods'             => \\WP_REST_Server::READABLE,",
    "\t\t\t'callback'            => array( self::class, 'none' ),",
    "\t\t\t'permission_callback' => '__return_true',",
    "\t\t) );",
    "\t\t\\register_rest_route( 'typed-rest/v1', '/scored', array(",
    "\t\t\t'methods'             => \\WP_REST_Server::READABLE,",
    "\t\t\t'callback'            => array( self::class, 'scored' ),",
    "\t\t\t'permission_callback' => '__return_true',",
    "\t\t) );",
    "\t\t\\register_rest_route( 'typed-rest/v1', '/swatches', array(",
    "\t\t\t'methods'             => \\WP_REST_Server::READABLE,",
    "\t\t\t'callback'            => array( self::class, 'swatches' ),",
    "\t\t\t'permission_callback' => '__return_true',",
    "\t\t) );",
    "\t\t\\register_rest_route( 'typed-rest/v1', '/faded', array(",
    "\t\t\t'methods'             => \\WP_REST_Server::READABLE,",
    "\t\t\t'callback'            => array( self::class, 'faded' ),",
    "\t\t\t'permission_callback' => '__return_true',",
    "\t\t) );",
    # A write route registers its one method: POST and DELETE as WP_REST_Server
    # constants, PUT and PATCH by name, since EDITABLE would also admit POST.
    "\t\t\\register_rest_route( 'typed-rest/v1', '/todos', array(",
    "\t\t\t'methods'             => \\WP_REST_Server::CREATABLE,",
    "\t\t\t'callback'            => array( self::class, 'create' ),",
    "\t\t\t'permission_callback' => array( self::class, 'can_edit_posts' ),",
    "\t\t) );",
    # A query value is an argument too: its type, an enum's constants, and
    # whether WordPress requires it or gives it a default.
    *(
        line
        for method, callback, query in (
            ("'PUT'", "replace", ()),
            ("'PATCH'", "update", ("\t\t\t\t'notify' => array(", "\t\t\t\t\t'type' => 'boolean',", "\t\t\t\t),")),
            (
                "\\WP_REST_Server::DELETABLE",
                "remove",
                (
                    "\t\t\t\t'force' => array(",
                    "\t\t\t\t\t'type'    => 'boolean',",
                    "\t\t\t\t\t'default' => false,",
                    "\t\t\t\t),",
                ),
            ),
        )
        for line in (
            "\t\t\\register_rest_route( 'typed-rest/v1', '/todos/(?P<id>\\\\d+)', array(",
            f"\t\t\t'methods'             => {method},",
            f"\t\t\t'callback'            => array( self::class, '{callback}' ),",
            "\t\t\t'permission_callback' => array( self::class, 'can_edit_posts' ),",
            "\t\t\t'args'                => array(",
            # The keys are aligned to the longest one.
            "\t\t\t\t'id'" + " " * (len(query[0]) - len("\t\t\t\t'id' => array(") if query else 0) + " => array(",
            "\t\t\t\t\t'type'    => 'integer',",
            "\t\t\t\t\t'minimum' => -2147483648,",
            "\t\t\t\t\t'maximum' => 2147483647,",
            "\t\t\t\t),",
            *query,
            "\t\t\t),",
            "\t\t) );",
        )
    ),
    "\t\t\\register_rest_route( 'typed-rest/v1', '/search', array(",
    "\t\t\t'methods'             => \\WP_REST_Server::READABLE,",
    "\t\t\t'callback'            => array( self::class, 'search' ),",
    "\t\t\t'permission_callback' => '__return_true',",
    "\t\t\t'args'                => array(",
    "\t\t\t\t'text'  => array(",
    "\t\t\t\t\t'type'     => 'string',",
    "\t\t\t\t\t'required' => true,",
    "\t\t\t\t),",
    "\t\t\t\t'page'  => array(",
    "\t\t\t\t\t'type'    => 'integer',",
    "\t\t\t\t\t'minimum' => -2147483648,",
    "\t\t\t\t\t'maximum' => 2147483647,",
    "\t\t\t\t\t'default' => 1,",
    "\t\t\t\t),",
    "\t\t\t\t'done'  => array(",
    "\t\t\t\t\t'type' => 'boolean',",
    "\t\t\t\t),",
    "\t\t\t\t'shade' => array(",
    "\t\t\t\t\t'type'    => 'string',",
    "\t\t\t\t\t'enum'    => array(",
    "\t\t\t\t\t\t'light',",
    "\t\t\t\t\t\t'dusk; late',",
    "\t\t\t\t\t),",
    "\t\t\t\t\t'default' => 'light',",
    "\t\t\t\t),",
    # An Int enum keeps the bounds: rest_is_integer accepts "1e400", which (int) turns into 0.
    "\t\t\t\t'rank'  => array(",
    "\t\t\t\t\t'type'    => 'integer',",
    "\t\t\t\t\t'minimum' => -2147483648,",
    "\t\t\t\t\t'maximum' => 2147483647,",
    "\t\t\t\t\t'enum'    => array(",
    "\t\t\t\t\t\t1,",
    "\t\t\t\t\t\t2,",
    "\t\t\t\t\t),",
    "\t\t\t\t),",
    "\t\t\t\t'sort'  => array(",
    "\t\t\t\t\t'type'    => 'string',",
    "\t\t\t\t\t'default' => 'title',",
    "\t\t\t\t),",
    "\t\t\t),",
    "\t\t) );",
    "\t\t\\register_rest_route( 'typed-rest/v1', '/repeat', array(",
    "\t\t\t'methods'             => \\WP_REST_Server::READABLE,",
    "\t\t\t'callback'            => array( self::class, 'repeat' ),",
    "\t\t\t'permission_callback' => '__return_true',",
    "\t\t\t'args'                => array(",
    "\t\t\t\t'times' => array(",
    "\t\t\t\t\t'type'    => 'integer',",
    "\t\t\t\t\t'minimum' => -2147483648,",
    "\t\t\t\t\t'maximum' => 2147483647,",
    "\t\t\t\t\t'default' => 2,",
    "\t\t\t\t),",
    "\t\t\t\t'name'  => array(",
    "\t\t\t\t\t'type' => 'string',",
    "\t\t\t\t),",
    "\t\t\t),",
    "\t\t) );",
    "\t\t\\register_rest_route( 'typed-rest/v1', '/boards', array(",
    "\t\t\t'methods'             => \\WP_REST_Server::CREATABLE,",
    "\t\t\t'callback'            => array( self::class, 'board' ),",
    "\t\t\t'permission_callback' => array( self::class, 'can_edit_posts' ),",
    "\t\t) );",
]

# Hand-written adapter lines: a native WP_REST_Request parameter, an exact type
# check of each WordPress-converted argument, and an exact check of the record.
EXPECTED_ADAPTER_LINES = [
    "\tpublic static function show(\\WP_REST_Request $request) {",
    "\t\t$id = $request->get_url_params()['id'] ?? null;",
    "\t\tif ( \\is_int( $id ) && $id >= -2147483648 && $id <= 2147483647 ) {",
    "\t\t\tif ( \\is_int( $record['id'] ) && $record['id'] >= -2147483648 && $record['id'] <= 2147483647 && \\is_string( $record['title'] ) && \\is_bool( $record['done'] ) ) {",
    "\t\t\t\treturn new \\WP_REST_Response( $record, 200 );",
    "\t\treturn new \\WP_Error( 'rest_invalid_param', 'Invalid parameter(s): id', array(",
    "\tpublic static function greet(\\WP_REST_Request $request) {",
    "\t\tif ( \\is_string( $name ) && \\wp_is_valid_utf8( $name ) ) {",
    # Null<Todo>: null, which (array) turns into an empty array, answers 404
    # before the record is checked.
    "\tpublic static function lookup(\\WP_REST_Request $request) {",
    "\t\t\tif ( array() === $record ) {",
    "\t\t\t\treturn new \\WP_Error( 'wordpresshx_not_found', 'Not found.', array(",
    "\t\t\t\t\t'status' => 404,",
    # Array<Todo>: the result is read through haxe_items, which answers null for
    # anything but the runtime's Array_hx; each item is rebuilt as a PHP array and checked.
    "\tpublic static function all(\\WP_REST_Request $request) {",
    "\t\t$items = self::haxe_items( $result );",
    "\t\tif ( null === $items ) {",
    "\t\tforeach ( $items as $item ) {",
    "\tprivate static function haxe_items($value): ?array {",
    "\t\t\t$item = (array) $item;",
    "\t\t\t$list[] = $item;",
    "\t\t$result = $list;",
    "\t\treturn new \\WP_REST_Response( $result, 200 );",
    # An enum abstract's value must be one of its constants, compared strictly:
    # Post's type and status, and the shade of each swatch.
    "\t\t\tif ( ! ( \\is_int( $item['score'] ) && $item['score'] >= -2147483648 && $item['score'] <= 2147483647 "
    "&& \\is_int( $item['id'] ) && $item['id'] >= -2147483648 && $item['id'] <= 2147483647 "
    "&& ( 'post' === $item['type'] || 'page' === $item['type'] ) "
    "&& ( 'publish' === $item['status'] || 'future' === $item['status'] || 'draft' === $item['status'] "
    "|| 'pending' === $item['status'] || 'private' === $item['status'] ) "
    "&& \\is_string( $item['title'] ) && \\is_string( $item['slug'] ) && \\is_string( $item['link'] ) && \\is_string( $item['date'] ) "
    "&& \\is_int( $item['authorId'] ) && $item['authorId'] >= -2147483648 && $item['authorId'] <= 2147483647 "
    "&& \\is_int( $item['parentId'] ) && $item['parentId'] >= -2147483648 && $item['parentId'] <= 2147483647 "
    "&& \\is_int( $item['menuOrder'] ) && $item['menuOrder'] >= -2147483648 && $item['menuOrder'] <= 2147483647 "
    "&& \\is_string( $item['modified'] ) ) ) {",
    "\tpublic static function swatches(\\WP_REST_Request $request) {",
    "\tpublic static function faded(\\WP_REST_Request $request) {",
    "\t\t\tif ( ! ( \\is_string( $item['name'] ) && ( 'light' === $item['shade'] || 'dusk; late' === $item['shade'] ) ) ) {",
    # A JSON body: the raw body, only with a JSON content type, with JSON objects
    # kept as objects so a record and an Array stay apart, then each field
    # checked before the handler runs.
    "\tpublic static function create(\\WP_REST_Request $request) {",
    "\t\t$body = $request->is_json_content_type() ? \\json_decode( (string) $request->get_body(), false ) : null;",
    "\t\tif ( ! \\is_object( $body ) ) {",
    "\t\t$body = \\get_object_vars( $body );",
    "\t\t\treturn new \\WP_Error( 'rest_invalid_json', 'The request body is not a JSON object.', array(",
    "\t\t$unknown = \\array_keys( \\array_diff_key( $body, array(",
    "\t\t\treturn new \\WP_Error( 'rest_invalid_param', 'Invalid parameter(s): ' . \\implode( ', ', $unknown ), array(",
    "\t\t\treturn new \\WP_Error( 'rest_missing_callback_param', 'Missing parameter(s): ' . \\implode( ', ', $missing ), array(",
    "\t\tif ( null !== ( $body['note'] ?? null ) && ! \\is_string( $body['note'] ) ) {",
    "\t\tif ( ! \\is_array( $value_1 ) ) {",
    "\t\tif ( ! ( 'light' === $body['shade'] || 'dusk; late' === $body['shade'] ) ) {",
    "\tpublic static function replace(\\WP_REST_Request $request) {",
    "\tpublic static function update(\\WP_REST_Request $request) {",
    "\tpublic static function remove(\\WP_REST_Request $request) {",
    # Query values: read from the query string only, which WordPress has
    # checked and converted, with each default and each type checked again,
    # before the body and the path values.
    "\t\t$query = $request->get_query_params();",
    "\t\t\t'force' => $query['force'] ?? false,",
    "\t\tif ( ! \\is_bool( $query['force'] ) ) {",
    "\tpublic static function search(\\WP_REST_Request $request) {",
    "\t\t\t'page'  => $query['page'] ?? 1,",
    "\t\t\t'shade' => $query['shade'] ?? 'light',",
    "\t\t$missing = \\array_keys( \\array_intersect_key( $query, array(",
    "\t\tif ( ! ( \\is_string( $query['text'] ) && \\wp_is_valid_utf8( $query['text'] ) ) ) {",
    "\t\tif ( ! ( 'light' === $query['shade'] || 'dusk; late' === $query['shade'] ) ) {",
    "\t\tif ( null !== $query['rank'] && ! ( 1 === $query['rank'] || 2 === $query['rank'] ) ) {",
    "\tpublic static function can_edit_posts(\\WP_REST_Request $request): bool {",
    "\t\tunset( $request );",
    "\t\treturn \\current_user_can( 'edit_posts' );",
]

# (text in the SDK-written plan, replacement, expected WPHX3301 message). The
# plan reader must reject each one even though Haxe typing succeeded.
ROUTE_TAMPERING = (
    ('"method":"GET"', '"method":"HEAD"', "plugin route method must be GET, POST, PUT, PATCH, or DELETE"),
    # A GET route takes no JSON body; two routes with one path and method are one too many.
    ('"method":"POST"', '"method":"GET"', "plugin route handler typed.rest.Todos.create takes a JSON body, but its route is GET"),
    ('"method":"PATCH"', '"method":"PUT"', "plugin REST route is duplicated"),
    (
        '{"name":"done","optional":true,"type":"Bool"}',
        '{"name":"done-at","optional":true,"type":"Bool"}',
        "plugin route handler body field name is not a unique Haxe identifier",
    ),
    (
        '"body":[{"name":"title","optional":true,"type":"String"},{"name":"done","optional":true,"type":"Bool"}]',
        '"body":[]',
        "plugin route handler body record has no fields",
    ),
    ('"optional":true,"type":"Bool"', '"optional":"yes","type":"Bool"', "plugin compiler plan optional must be a boolean"),
    # Query values: a String, Int, Bool or enum abstract field with a fitting
    # default, under a name that is unique and that neither WordPress, a path
    # value nor the body uses.
    (
        '{"name":"force","presence":{"default":false},"type":"Bool"}',
        '{"name":"force","presence":{"default":false},"type":{"items":"Bool"}}',
        "plugin route handler query field force must hold a String, Int, Bool or enum abstract value",
    ),
    ('"presence":{"default":false}', '"presence":{"default":"no"}', "plugin route handler query field force has a default that is not a value of its type"),
    (
        '"presence":{"default":"light"}',
        '"presence":{"default":"dark"}',
        "plugin route handler query field shade has a default that is not a value of its type",
    ),
    ('{"name":"force",', '{"name":"_force",', "plugin route handler query field _force has a name that WordPress reads itself"),
    ('{"name":"force",', '{"name":"id",', "plugin route handler query field id has the name of a path value or a body field"),
    ('{"name":"notify",', '{"name":"done",', "plugin route handler query field done has the name of a path value or a body field"),
    ('{"name":"page","presence"', '{"name":"text","presence"', "plugin route handler query field name is not a unique Haxe identifier"),
    ('"presence":"required"', '"presence":"maybe"', "plugin route query presence must be required, optional, or an object with a default"),
    (
        '"query":[{"name":"force","presence":{"default":false},"type":"Bool"}]',
        '"query":[]',
        "plugin route handler query record has no fields",
    ),
    # An ability of a public route may not be shown, a name is unique and well formed, and a GET route only reads.
    ('"name":"look-up-todo","showInMcp":false', '"name":"look-up-todo","showInMcp":true', "plugin route ability look-up-todo of a public route is shown in REST or MCP"),
    ('"name":"look-up-todo"', '"name":"search-todos"', "plugin route ability name search-todos is used twice"),
    ('"name":"look-up-todo"', '"name":"Get/lookup"', "plugin route ability name is not lowercase words joined by hyphens"),
    ('"label":"Look up a todo"', '"label":""', "plugin route ability label or description is empty"),
    (
        '"destructive":null,"idempotent":null,"label":"Look up a todo"',
        '"destructive":true,"idempotent":null,"label":"Look up a todo"',
        "plugin route ability look-up-todo of a GET route is destructive",
    ),
    (
        '"namespace":"typed-rest/v1"',
        '"namespace":"/typed-rest/v1"',
        "plugin route namespace is not a lowercase plugin/version prefix",
    ),
    (
        '{"capability":"edit_posts","kind":"capability"}',
        '{"kind":"anyone"}',
        "plugin route permission must be public or capability",
    ),
    (
        '"capability":"edit_posts"',
        '"capability":"Edit Posts"',
        "plugin route capability is outside the WordPress capability alphabet",
    ),
    (
        '"path":"/items/(?P<id>[^/]+)"',
        '"path":"/items/(?P<item>[^/]+)"',
        "plugin route handler typed.rest.Todos.show parameter id has no named group in /items/(?P<item>[^/]+)",
    ),
    (
        '"path":"/items/(?P<id>[^/]+)"',
        '"path":"/todos/(?P<id>\\\\d+)"',
        "plugin REST route is duplicated",
    ),
    (
        '[{"name":"name","type":"String"}]',
        '[{"name":"name","type":"Bool"}]',
        "plugin route handler parameter must be Int or String",
    ),
    (
        '[{"name":"name","type":"String"}]',
        '[{"name":"request","type":"String"}]',
        "plugin route handler parameter name is reserved in the generated PHP adapter",
    ),
    (
        '"response":[{"name":"message","type":"String"},{"name":"length","type":"Int"}]',
        '"response":[]',
        "plugin route handler response record has no fields",
    ),
    (
        '[{"name":"name","type":"String"}]',
        '[{"name":"this","type":"String"}]',
        "plugin route handler parameter name is reserved in the generated PHP adapter",
    ),
    (
        '"methodName":"greet"',
        '"methodName":"registerRestRoutes"',
        "plugin route handler is not a closed Haxe static method identity",
    ),
    ('"nullable":false', '"nullable":"no"', "plugin compiler plan nullable must be a boolean"),
    # Only a record may be null; every record has fields; values are String, Int, Bool, records and arrays.
    (
        '"methodName":"all","nullable":false',
        '"methodName":"all","nullable":true',
        "plugin route handler response may be null only when it is a record",
    ),
    (
        '"response":{"items":[{"name":"id","type":"Int"},{"name":"title","type":"String"},{"name":"done","type":"Bool"}]}',
        '"response":{"items":[]}',
        "plugin route handler response record has no fields",
    ),
    (
        '"response":{"items":[{"name":"id","type":"Int"},{"name":"title","type":"String"},{"name":"done","type":"Bool"}]}',
        '"response":{"items":"Float"}',
        "plugin route response must be String, Int, Bool, an array of fields, or an object with items, strings, or ints",
    ),
    # An enum abstract has at least one constant, each once (both swatch routes change).
    ('{"strings":["light","dusk; late"]}', '{"strings":[]}', "plugin route handler response enum has no values"),
    ('{"strings":["light","dusk; late"]}', '{"strings":["light","light"]}', "plugin route handler response enum repeats a value"),
    ('{"strings":["light","dusk; late"]}', '{"strings":["light",7]}', "plugin compiler plan strings must be a string"),
    (
        '"namespace":"typed-rest/v1"',
        '"namespace":"wp/v2"',
        "plugin route namespace wp/v2 is one in which WordPress 7.0 registers its own routes",
    ),
    (
        '"capability":"edit_posts"',
        '"capability":"exist"',
        "plugin route capability exist is refused: every user has it, so the route would be public; use Public",
    ),
    # Without an object ID, map_meta_cap checks edit_users for edit_user, and
    # refuses read_block, the wp_block post type's read_post (WordPress 7.0
    # wp-includes/capabilities.php and post.php).
    (
        '"capability":"edit_posts"',
        '"capability":"edit_user"',
        "plugin route capability edit_user is refused: WordPress checks it for one object, whose ID a route's permission "
        "check does not pass; without one it checks the primitive capability edit_users, so require edit_users instead",
    ),
    (
        '"capability":"edit_posts"',
        '"capability":"read_block"',
        "plugin route capability read_block is refused: WordPress checks it for one object, whose ID a route's permission "
        "check does not pass, so the check always fails",
    ),
    # PCRE reads \c( as one control character, so the group would end early.
    (
        '"path":"/items/(?P<id>[^/]+)"',
        '"path":"/items/(?P<id>\\\\c([^/]+)(x\\\\c))"',
        "plugin route path must not use \\c, which PCRE reads together with the next character as one control "
        "character, so the ( of \\c( opens no group; write the character as \\xHH",
    ),
)

# (text in the SDK-written plan, replacement, expected WPHX3301 message) for
# the declared hook contracts. The plan reader checks each contract again, and
# each registration against its contract.
HOOK_TAMPERING = (
    # A declared contract may not replace a reviewed one.
    (
        '"hook":"typed_rest_todo_title","kind":"filter","parameters"',
        '"hook":"the_title","kind":"filter","parameters"',
        "plugin hook contract the_title replaces the reviewed WordPress contract",
    ),
    # Every occurrence of the name changes, in the contract and the registration.
    # A "/" separates two words, as in acf/save_post; two in a row separate nothing.
    ("typed_rest_todo_saved", "typed-rest//todo-saved", "plugin hook contract name is outside the hook name alphabet"),
    ("typed_rest_todo_saved", "typed-rest/todo'saved", "plugin hook contract name is outside the hook name alphabet"),
    (
        '"hookContracts":[',
        '"hookContracts":[{"hook":"typed_rest_todo_saved","kind":"action","parameters":[]},',
        "plugin hook contract typed_rest_todo_saved is declared twice",
    ),
    # Only the contract's argument: route responses hold the same field text. The plan's
    # contract types are a closed set, which the plan decoder checks before the contracts.
    (
        '"parameters":[{"name":"todoId","type":"Int"},{"name":"done","type":"Bool"}]',
        '"parameters":[{"name":"todoId","type":"Int"},{"name":"done","type":"ServerMarkup"}]',
        "plugin hook contract parameter type must be String, Int, Bool, WP_Post, Skipped, PostId, or PostOfType",
    ),
    (
        '"kind":"filter","parameters":[{"name":"title","type":"String"},{"name":"todoId","type":"Int"}]',
        '"kind":"filter","parameters":[]',
        "plugin hook contract typed_rest_todo_title is a filter without the filtered value",
    ),
    # Only a hook passes a post: no filter's callback returns one, and no route takes one.
    (
        '"kind":"filter","parameters":[{"name":"title","type":"String"},{"name":"todoId","type":"Int"}]',
        '"kind":"filter","parameters":[{"name":"title","type":"WP_Post"},{"name":"todoId","type":"Int"}]',
        "plugin hook contract typed_rest_todo_title filters a WP_Post, which no callback can return",
    ),
    (
        '"returnType":"String"',
        '"returnType":"WP_Post"',
        "plugin hook callback typed.rest.Todos.titleWithSaves cannot return a WP_Post",
    ),
    # The callback asks for a post where the contract passes an Int.
    (
        '"methodName":"titleWithSaves","parameters":[{"name":"title","type":"String"},{"name":"todoId","type":"Int"}]',
        '"methodName":"titleWithSaves","parameters":[{"name":"title","type":"String"},{"name":"todoId","type":"WP_Post"}]',
        "plugin hook callback typed.rest.Todos.titleWithSaves parameter todoId does not match typed_rest_todo_title",
    ),
    # The registration loses its contract.
    (
        ',{"hook":"typed_rest_todo_saved","kind":"action","parameters":[{"name":"todoId","type":"Int"},{"name":"done","type":"Bool"}]}',
        "",
        "plugin hook typed_rest_todo_saved has neither a reviewed WordPress contract nor a declared one",
    ),
    # A contract renamed away from its registration is an orphan.
    (
        '"hook":"typed_rest_todo_saved","kind":"action","parameters"',
        '"hook":"typed_rest_todo_done","kind":"action","parameters"',
        "plugin hook contract typed_rest_todo_done has no registration",
    ),
    (
        '"kind":"filter","parameters":[',
        '"kind":"action","parameters":[',
        "plugin hook typed_rest_todo_title is a declared action, not a filter",
    ),
    # Only the contract's argument type changes; the callback still takes an Int.
    (
        '{"name":"todoId","type":"Int"}]},{"hook"',
        '{"name":"todoId","type":"Bool"}]},{"hook"',
        "plugin hook callback typed.rest.Todos.titleWithSaves parameter todoId does not match typed_rest_todo_title",
    ),
    # The adapter's own mismatch report fires doing_it_wrong_run.
    (
        "typed_rest_todo_saved",
        "doing_it_wrong_run",
        "plugin hook contract doing_it_wrong_run names a hook that the adapter's _doing_it_wrong() report fires",
    ),
    # The plan holds exactly the contracts of the registered hooks, in the order
    # of their first registration.
    (
        '"hookContracts":[',
        '"hookContracts":[{"hook":"save_post","kind":"action","parameters":[{"name":"postId","type":"Int"}]},',
        "plugin hook contract save_post has no registration",
    ),
    (
        '{"hook":"typed_rest_todo_title","kind":"filter","parameters":[{"name":"title","type":"String"},{"name":"todoId","type":"Int"}]},'
        '{"hook":"typed_rest_todo_saved","kind":"action","parameters":[{"name":"todoId","type":"Int"},{"name":"done","type":"Bool"}]}',
        '{"hook":"typed_rest_todo_saved","kind":"action","parameters":[{"name":"todoId","type":"Int"},{"name":"done","type":"Bool"}]},'
        '{"hook":"typed_rest_todo_title","kind":"filter","parameters":[{"name":"title","type":"String"},{"name":"todoId","type":"Int"}]}',
        "plugin hook contracts are not in first-registration order",
    ),
)

FORBIDDEN = {"code": "rest_forbidden", "message": "Sorry, you are not allowed to do that."}
OUT_OF_BOUNDS = "id must be between -2147483648 (inclusive) and 2147483647 (inclusive)"

# (user or None, request path, extra query string, expected status, expected JSON
# body), hand-written from the WordPress 7.0 source named in the module docstring.
HTTP_CASES = (
    # The author role has edit_posts: the typed record as a JSON object.
    ("author", "/typed-rest/v1/todos/7", "", 200, {"id": 7, "title": "Todo 7", "done": False}),
    # A denied permission is 401 for a visitor and 403 for a logged-in user.
    (None, "/typed-rest/v1/todos/7", "", 401, {**FORBIDDEN, "data": {"status": 401}}),
    ("subscriber", "/typed-rest/v1/todos/7", "", 403, {**FORBIDDEN, "data": {"status": 403}}),
    # A value outside the Int range fails the integer schema before any permission check.
    *(
        (
            user,
            "/typed-rest/v1/todos/2147483648",
            "",
            400,
            {
                "code": "rest_invalid_param",
                "message": "Invalid parameter(s): id",
                "data": {
                    "status": 400,
                    "params": {"id": OUT_OF_BOUNDS},
                    "details": {"id": {"code": "rest_out_of_bounds", "message": OUT_OF_BOUNDS, "data": None}},
                },
            },
        )
        for user in ("author", None)
    ),
    # The \d+ pattern does not match text, so no route answers.
    (
        "author",
        "/typed-rest/v1/todos/seven",
        "",
        404,
        {"code": "rest_no_route", "message": "No route was found matching the URL and request method.", "data": {"status": 404}},
    ),
    # A public route shares the same handler; its pattern lets text reach the integer schema.
    (None, "/typed-rest/v1/items/12", "", 200, {"id": 12, "title": "Todo 12", "done": True}),
    # WP_REST_Request::get_param prefers the query string to the path; the
    # handler still receives the value its route pattern matched.
    (None, "/typed-rest/v1/items/12", "id=13", 200, {"id": 12, "title": "Todo 12", "done": True}),
    (
        None,
        "/typed-rest/v1/items/twelve",
        "",
        400,
        {
            "code": "rest_invalid_param",
            "message": "Invalid parameter(s): id",
            "data": {
                "status": 400,
                "params": {"id": "id is not of type integer."},
                "details": {
                    "id": {"code": "rest_invalid_type", "message": "id is not of type integer.", "data": {"param": "id"}}
                },
            },
        },
    ),
    # A String group reaches the handler as a string.
    (None, "/typed-rest/v1/greetings/ada-lovelace", "", 200, {"message": "Hello, ada-lovelace!", "length": 12}),
    (None, "/typed-rest/v1/greetings/ada-lovelace", "name=mallory", 200, {"message": "Hello, ada-lovelace!", "length": 12}),
    # Todos.lookup returns Null<Todo>: a todo for 1 to 10, and for any other id
    # null, which the adapter answers with a 404 WP_Error.
    (None, "/typed-rest/v1/lookup/3", "", 200, {"id": 3, "title": "Todo 3", "done": False}),
    (
        None,
        "/typed-rest/v1/lookup/11",
        "",
        404,
        {"code": "wordpresshx_not_found", "message": "Not found.", "data": {"status": 404}},
    ),
    # Todos.all returns Array<Todo>, which WordPress sends as a JSON array.
    (
        None,
        "/typed-rest/v1/todos",
        "",
        200,
        [{"id": 1, "title": "Todo 1", "done": False}, {"id": 2, "title": "Todo 2", "done": True}],
    ),
    # Todos.scored returns Array<Scored>, a Post with a score; the enum abstracts are their WordPress names.
    (
        None,
        "/typed-rest/v1/scored",
        "",
        200,
        [{"score": 3, "id": 7, "type": "post", "status": "publish", "title": "Pancakes", "slug": "pancakes", "link": "http://wordpresshx.test/pancakes/", "date": "2026-12-18T09:30:00Z",
          "authorId": 2, "parentId": 0, "menuOrder": 0, "modified": "2026-12-19T09:30:00Z"}],
    ),
    # Todos.none returns null for its Array<Todo>; the adapter's own check answers 500.
    (
        None,
        "/typed-rest/v1/none",
        "",
        500,
        {
            "code": "wordpresshx_invalid_response",
            "message": "The route handler returned a value that does not match its declared type.",
            "data": {"status": 500},
        },
    ),
    # Each shade is one of Shade's constants, "dusk; late" included.
    (
        None,
        "/typed-rest/v1/swatches",
        "",
        200,
        [{"name": "sky", "shade": "light"}, {"name": "evening", "shade": "dusk; late"}],
    ),
    # Todos.faded casts "faded", which is none of Shade's constants, to Shade; the adapter answers 500.
    (
        None,
        "/typed-rest/v1/faded",
        "",
        500,
        {
            "code": "wordpresshx_invalid_response",
            "message": "The route handler returned a value that does not match its declared type.",
            "data": {"status": 500},
        },
    ),
)


def route_entry(callback: str, permission: object, args: object, method: str = "GET") -> list[dict[str, object]]:
    return [
        {
            "methods": {method: True},
            "callback": [BRIDGE, callback],
            "permission_callback": permission,
            "args": args,
        }
    ]


INT_ARGUMENT = {"id": {"type": "integer", "minimum": -2147483648, "maximum": 2147483647}}

# Hand-written: the args of /search, of PATCH /todos/{id} and of DELETE /todos/{id}, as registered.
SEARCH_ARGUMENTS = {
    "text": {"type": "string", "required": True},
    "page": {"type": "integer", "minimum": -2147483648, "maximum": 2147483647, "default": 1},
    "done": {"type": "boolean"},
    "shade": {"type": "string", "enum": ["light", "dusk; late"], "default": "light"},
    "rank": {"type": "integer", "minimum": -2147483648, "maximum": 2147483647, "enum": [1, 2]},
    "sort": {"type": "string", "default": "title"},
}
UPDATE_ARGUMENTS = {**INT_ARGUMENT, "notify": {"type": "boolean"}}
REMOVE_ARGUMENTS = {**INT_ARGUMENT, "force": {"type": "boolean", "default": False}}

# Hand-written: how WP_REST_Server::get_routes() reports the registrations.
EXPECTED_ROUTES = {
    "registration": {"priority": 10, "acceptedArgs": 0},
    "routes": {
        # WordPress keeps the routes of one path together, in registration order.
        "/typed-rest/v1/todos/(?P<id>\\d+)": [
            *route_entry("show", [BRIDGE, "can_edit_posts"], INT_ARGUMENT),
            *route_entry("replace", [BRIDGE, "can_edit_posts"], INT_ARGUMENT, "PUT"),
            *route_entry("update", [BRIDGE, "can_edit_posts"], UPDATE_ARGUMENTS, "PATCH"),
            *route_entry("remove", [BRIDGE, "can_edit_posts"], REMOVE_ARGUMENTS, "DELETE"),
        ],
        "/typed-rest/v1/items/(?P<id>[^/]+)": route_entry("show", "__return_true", INT_ARGUMENT),
        "/typed-rest/v1/greetings/(?P<name>[a-z-]+)": route_entry("greet", "__return_true", {"name": {"type": "string"}}),
        "/typed-rest/v1/lookup/(?P<id>\\d+)": route_entry("lookup", "__return_true", INT_ARGUMENT),
        # register_rest_route gives a route without args an empty array, which JSON writes as [].
        "/typed-rest/v1/todos": [*route_entry("all", "__return_true", []), *route_entry("create", [BRIDGE, "can_edit_posts"], [], "POST")],
        "/typed-rest/v1/none": route_entry("none", "__return_true", []),
        "/typed-rest/v1/scored": route_entry("scored", "__return_true", []),
        "/typed-rest/v1/swatches": route_entry("swatches", "__return_true", []),
        "/typed-rest/v1/faded": route_entry("faded", "__return_true", []),
        "/typed-rest/v1/search": route_entry("search", "__return_true", SEARCH_ARGUMENTS),
        "/typed-rest/v1/repeat": route_entry(
            "repeat",
            "__return_true",
            {"times": {"type": "integer", "minimum": -2147483648, "maximum": 2147483647, "default": 2}, "name": {"type": "string"}},
        ),
        "/typed-rest/v1/boards": route_entry("board", [BRIDGE, "can_edit_posts"], [], "POST"),
    },
    "wordpressVersion": "7.0",
}

# Hand-written: remove_action reports the removal, and the routes never register.
EXPECTED_REMOVAL = {"removed": True, "priorityAfterRemoval": False, "routes": []}

def title_mismatch() -> dict[str, str]:
    return {
        "function": BRIDGE + "::titleWithSaves",
        "message": "Typed Rest (typed-rest): typed_rest_todo_title passed arguments that do not match (string $title, int "
        "$todoId); titleWithSaves was skipped and the first argument was returned unchanged.",
        "version": "0.0.0",
    }


def result_mismatch(hook: str, found: str, expected: str) -> dict[str, str]:
    return {
        "function": "apply_filters",
        "message": f"A callback of the filter {hook} returned a value of the type {found}, not {expected}. The value before the filter is used.",
        "version": "",
    }


def save_mismatch() -> dict[str, str]:
    return {
        "function": BRIDGE + "::countSave",
        "message": "Typed Rest (typed-rest): typed_rest_todo_saved passed arguments that do not match (int $todoId); countSave "
        "was skipped.",
        "version": "0.0.0",
    }


# Hand-written from WP_Hook in WordPress 7.0 (apply_filters, do_action, and
# _wp_call_all_hook pass at most accepted_args arguments, and fewer when the
# caller passes fewer) and from _doing_it_wrong, which fires
# doing_it_wrong_run with the adapter's own message. Each step is what another
# plugin or a theme would write. The action takes the todo ID only and counts
# saves; the filter shows the count, so it observes each action call that ran.
# A decimal text ID, such as '7', reaches Haxe as that Int, as WordPress core
# passes many IDs. A text ID with a leading zero, a missing ID, and an int
# outside the Haxe Int range never reach Haxe: the filter returns its value
# unchanged and the action is skipped, each with one _doing_it_wrong report
# and no PHP error. A listener of doing_it_wrong_run that fires the filter
# with a wrong value again gets that value back without a second report, and
# the next mismatch reports again.
#
# titleWithSaves passes its text through the plugin's own filter
# typed_rest_title_text, and countSave its step of 1 through
# typed_rest_save_step before it fires typed_rest_saves_counted, unless
# typed_rest_tell_saves turns its true into false. The steps up to
# `listen` show that the filters give their own value while nothing listens.
# After it, plugin-rest-listener.php answers by the todo ID. A text, and '5' for
# an Int, reach Haxe with the declared type. An array, null, 'many' and an int
# beyond the Haxe Int range, and 1 for a Bool, leave the plugin's value, each with one report. The
# exception of a callback reaches the caller of the outer filter.
EXPECTED_HOOKS = {
    "registrations": {
        "typed_rest_todo_title": {"priority": 10, "acceptedArgs": 2},
        "typed_rest_todo_saved": {"priority": 10, "acceptedArgs": 1},
    },
    "steps": {
        "titleBeforeSaves": {"value": "Todo 7 #7 (0 saves)", "doingItWrong": []},
        "saveSeven": {"value": None, "doingItWrong": []},
        "saveEight": {"value": None, "doingItWrong": []},
        "titleAfterSaves": {"value": "Todo 7 #7 (2 saves)", "doingItWrong": []},
        "titleWithTextId": {"value": "Todo 7 #7 (2 saves)", "doingItWrong": []},
        "titleWithPaddedTextId": {"value": "Todo 7", "doingItWrong": [title_mismatch()]},
        "titleWithoutId": {"value": "Todo 7", "doingItWrong": [title_mismatch()]},
        # A doing_it_wrong_run listener fires the filter with a wrong value
        # again; the nested call returns its value without a second report.
        "titleReportedInsideReport": {"value": "Todo 7", "doingItWrong": [title_mismatch()]},
        "saveTextId": {"value": None, "doingItWrong": []},
        "savePaddedTextId": {"value": None, "doingItWrong": [save_mismatch()]},
        "saveWideId": {"value": None, "doingItWrong": [save_mismatch()]},
        # saveTextId counted a save; the wrong saves did not.
        "titleAfterWrongSaves": {"value": "Todo 7 #7 (3 saves)", "doingItWrong": []},
        "listen": {"value": None, "doingItWrong": []},
        "heardTitle": {"value": "<b>Todo 7 #7 (3 saves)</b> by a listener", "doingItWrong": []},
        "heardTitleArray": {
            "value": "Todo 8 #8 (3 saves)",
            "doingItWrong": [result_mismatch("typed_rest_title_text", "array", "a string")],
        },
        "heardTitleNothing": {
            "value": "Todo 9 #9 (3 saves)",
            "doingItWrong": [result_mismatch("typed_rest_title_text", "NULL", "a string")],
        },
        "heardTitleThrows": {"error": "RuntimeException: the listener failed"},
        "heardSaveText": {"value": None, "doingItWrong": []},
        "heardSaveWord": {
            "value": None,
            "doingItWrong": [
                result_mismatch("typed_rest_save_step", "string", "an int from -2147483648 to 2147483647"),
                result_mismatch("typed_rest_tell_saves", "integer", "a bool"),
            ],
        },
        "heardSaveWide": {
            "value": None,
            "doingItWrong": [result_mismatch("typed_rest_save_step", "integer", "an int from -2147483648 to 2147483647")],
        },
        # 3 saves, then 5, 1 and 1.
        "heardTitleAfterSaves": {"value": "<b>Todo 7 #7 (10 saves)</b> by a listener", "doingItWrong": []},
    },
    "nested": ["Inside"],
    "heard": [
        ["typed_rest_title_text", "Todo 7 #7 (3 saves)", 7],
        ["typed_rest_title_text", "Todo 8 #8 (3 saves)", 8],
        ["typed_rest_title_text", "Todo 9 #9 (3 saves)", 9],
        ["typed_rest_title_text", "Todo 10 #10 (3 saves)", 10],
        ["typed_rest_save_step", 1, 7],
        ["typed_rest_tell_saves", True, 7],
        ["typed_rest_saves_counted", 8, 7, False],
        ["typed_rest_save_step", 1, 8],
        ["typed_rest_tell_saves", True, 8],
        ["typed_rest_saves_counted", 9, 8, True],
        # The listener's false keeps the action from being fired for todo 9.
        ["typed_rest_save_step", 1, 9],
        ["typed_rest_tell_saves", True, 9],
        ["typed_rest_title_text", "Todo 7 #7 (10 saves)", 7],
    ],
    "pluginErrors": [],
}

# Test harness only: the lane serves WordPress over plain HTTP on 127.0.0.1,
# where WordPress disables application passwords unless a site opts in.
APPLICATION_PASSWORDS_MU_PLUGIN = """<?php
add_filter( 'wp_is_application_passwords_available', '__return_true' );
"""


# Hand-written from wp_register_ability_category, wp_register_ability and
# WP_Ability::execute in WordPress 7.0: parts of the generated methods, each a
# run of whole lines. An ability takes its route's path values, query values
# and body as one object, and calls the route's own method and permission check.
EXPECTED_ABILITY_PHP = (
    r"""
	public static function register_ability_category(): void {
		\wp_register_ability_category( 'typed-rest', array(
			'label'       => \__( 'Typed Rest', 'typed-rest' ),
""",
    r"""
		\wp_register_ability( 'typed-rest/find-todo', array(
			'label'               => \__( 'Find a todo', 'typed-rest' ),
			'description'         => \__( 'Returns the title of one todo, and whether it is done.', 'typed-rest' ),
			'category'            => 'typed-rest',
			'input_schema'        => self::ability_input_find_todo(),
			'output_schema'       => array(
				'type'                 => 'object',
				'properties'           => array(
					'id'    => array(
						'type'    => 'integer',
						'minimum' => -2147483648,
						'maximum' => 2147483647,
					),
					'title' => array(
						'type' => 'string',
					),
					'done'  => array(
						'type' => 'boolean',
					),
				),
				'required'             => array(
					'id',
					'title',
					'done',
				),
				'additionalProperties' => false,
			),
			'execute_callback'    => array( self::class, 'run_ability_find_todo' ),
			'permission_callback' => array( self::class, 'ability_can_edit_posts' ),
			'meta'                => array(
				'show_in_rest' => true,
				'annotations'  => array(
					'readonly' => true,
				),
				'mcp'          => array(
					'public' => true,
				),
			),
		) );
""",
    # A public route: PHP code may call it, and nothing shows it to anyone else.
    r"""
			'permission_callback' => '__return_true',
			'meta'                => array(
				'show_in_rest' => false,
				'annotations'  => array(
					'readonly' => true,
				),
			),
""",
    # Nothing is said about a write that the author said nothing about.
    r"""
			'execute_callback'    => array( self::class, 'run_ability_add_todo' ),
			'permission_callback' => array( self::class, 'ability_can_edit_posts' ),
			'meta'                => array(
				'show_in_rest' => true,
			),
""",
    r"""
				'annotations'  => array(
					'destructive' => true,
					'idempotent'  => true,
				),
""",
    r"""
	private static function ability_input_search_todos(): array {
		return array(
			'type'                 => 'object',
			'properties'           => array(
				'text'  => array(
					'type' => 'string',
				),
				'page'  => array(
					'type'    => 'integer',
					'minimum' => -2147483648,
					'maximum' => 2147483647,
					'default' => 1,
				),
				'done'  => array(
					'type' => 'boolean',
				),
				'shade' => array(
					'type'    => 'string',
					'enum'    => array(
						'light',
						'dusk; late',
					),
					'default' => 'light',
				),
				'rank'  => array(
					'type' => 'integer',
					'enum' => array(
						1,
						2,
					),
				),
				'sort'  => array(
					'type'    => 'string',
					'default' => 'title',
				),
			),
			'required'             => array(
				'text',
			),
			'additionalProperties' => false,
		);
	}
""",
    r"""
	public static function run_ability_change_todo($input) {
		$input = (array) \rest_sanitize_value_from_schema( $input, self::ability_input_change_todo(), 'input' );
		if ( 1 !== \preg_match( '@^(?:\\d+)$@iD', (string) $input['id'] ) ) {
			return new \WP_Error( 'rest_invalid_param', 'Invalid parameter(s): id', array(
				'status' => 400,
			) );
		}
		$request = new \WP_REST_Request( 'PATCH' );
		$request->set_url_params( \array_intersect_key( $input, array(
			'id' => true,
		) ) );
		$request->set_query_params( \array_intersect_key( $input, array(
			'notify' => true,
		) ) );
		$request->set_header( 'content-type', 'application/json' );
		$request->set_body( (string) \wp_json_encode( array(
			'title' => $input['title'] ?? null,
			'done'  => $input['done'] ?? null,
		) ) );
		$answer = self::update( $request );
		return $answer instanceof \WP_Error ? $answer : $answer->get_data();
	}
""",
    # Nothing is required, so a call without input gets an empty one.
    r"""
			'additionalProperties' => false,
			'default'              => array(),
		);
	}
""",
    # A list is checked before WordPress converts the input, which would split text into items.
    r"""
	public static function run_ability_add_board($input) {
		$sent = (array) $input;
		$sent_1 = $sent['columns'] ?? null;
		if ( ! \is_array( $sent_1 ) || \array_values( $sent_1 ) !== $sent_1 ) {
			return new \WP_Error( 'rest_invalid_param', 'Invalid parameter(s): columns', array(
				'status' => 400,
			) );
		}
		foreach ( $sent_1 as $item_1 ) {
			$sent_2 = (array) $item_1;
			$sent_3 = $sent_2['cards'] ?? null;
			if ( ! \is_array( $sent_3 ) || \array_values( $sent_3 ) !== $sent_3 ) {
				return new \WP_Error( 'rest_invalid_param', 'Invalid parameter(s): columns', array(
					'status' => 400,
				) );
			}
		}
		$given = $sent['labels'] ?? null;
		if ( null !== $given ) {
			$sent_1 = $given;
			if ( ! \is_array( $sent_1 ) || \array_values( $sent_1 ) !== $sent_1 ) {
				return new \WP_Error( 'rest_invalid_param', 'Invalid parameter(s): labels', array(
					'status' => 400,
				) );
			}
		}
		$input = (array) \rest_sanitize_value_from_schema( $input, self::ability_input_add_board(), 'input' );
""",
    # A route that takes nothing: WordPress calls its ability without an argument.
    r"""
	public static function run_ability_list_todos() {
		$request = new \WP_REST_Request( 'GET' );
		$answer = self::all( $request );
		return $answer instanceof \WP_Error ? $answer : $answer->get_data();
	}
""",
    r"""
	public static function ability_can_edit_posts(): bool {
		return self::can_edit_posts( new \WP_REST_Request() );
	}
""",
)


def check_generated(plugin: Path) -> None:
    assert (plugin / "includes/register-adapters.php").read_text() == EXPECTED_REGISTRATIONS
    bridge = (plugin / "includes/PrivateBridge.php").read_text()
    lines = bridge.splitlines()
    start = lines.index("\tpublic static function registerRestRoutes(): void {")
    assert lines[start + 1 : start + 1 + len(EXPECTED_REGISTER_LINES)] == EXPECTED_REGISTER_LINES, bridge
    assert lines[start + 1 + len(EXPECTED_REGISTER_LINES)] == "\t}", bridge
    for line in EXPECTED_ADAPTER_LINES + EXPECTED_HOOK_ADAPTER_LINES:
        assert line in lines, line
    for part in EXPECTED_ABILITY_PHP:
        assert part in bridge, part + bridge
    plan = json.loads((plugin.parent / ".wphx/plugin-plan.json").read_text())
    assert plan["hookContracts"] == EXPECTED_HOOK_CONTRACTS, plan["hookContracts"]
    manifest = json.loads((plugin / "private/wordpresshx/runtime-manifest.v2.json").read_text())
    assert manifest["publicBoundary"]["adapterMethods"] == [
        "titleWithSaves(string,int):string",
        "countSave(int):void",
        "show(WP_REST_Request):WP_REST_Response|WP_Error",
        "greet(WP_REST_Request):WP_REST_Response|WP_Error",
        "lookup(WP_REST_Request):WP_REST_Response|WP_Error",
        "all(WP_REST_Request):WP_REST_Response|WP_Error",
        "none(WP_REST_Request):WP_REST_Response|WP_Error",
        "scored(WP_REST_Request):WP_REST_Response|WP_Error",
        "swatches(WP_REST_Request):WP_REST_Response|WP_Error",
        "faded(WP_REST_Request):WP_REST_Response|WP_Error",
        "create(WP_REST_Request):WP_REST_Response|WP_Error",
        "replace(WP_REST_Request):WP_REST_Response|WP_Error",
        "update(WP_REST_Request):WP_REST_Response|WP_Error",
        "remove(WP_REST_Request):WP_REST_Response|WP_Error",
        "search(WP_REST_Request):WP_REST_Response|WP_Error",
        "repeat(WP_REST_Request):WP_REST_Response|WP_Error",
        "board(WP_REST_Request):WP_REST_Response|WP_Error",
        "can_edit_posts(WP_REST_Request):bool",
        "register_ability_category():void",
        "register_abilities():void",
        "run_ability_find_todo(mixed):mixed",
        "run_ability_greet_person(mixed):mixed",
        "run_ability_look_up_todo(mixed):mixed",
        "run_ability_list_todos():mixed",
        "run_ability_add_todo(mixed):mixed",
        "run_ability_change_todo(mixed):mixed",
        "run_ability_search_todos(mixed):mixed",
        "run_ability_repeat_greeting(mixed):mixed",
        "run_ability_add_board(mixed):mixed",
        "ability_can_edit_posts():bool",
    ], manifest["publicBoundary"]
    # The body's records and arrays are built as the private runtime's own HxAnon and Array_hx.
    private_prefix = "\\" + load_production_helpers().expected_private_prefix(SLUG)[0].replace(".", "\\")
    for line in (
        f"\t\t$value_1 = {private_prefix}\\Array_hx::wrap( $values_2 );",
        f"\t\t$body = new {private_prefix}\\php\\_Boot\\HxAnon(",
        f"\t\t$record = (array) {private_prefix}\\typed\\rest\\Todos::create( $body );",
        f"\t\t\t$record = (array) {private_prefix}\\typed\\rest\\Todos::replace( $id, $body );",
        # The query values are one record too, passed after the path values and before the body.
        f"\t\t$query = new {private_prefix}\\php\\_Boot\\HxAnon( $query );",
        f"\t\t$record = (array) {private_prefix}\\typed\\rest\\Todos::search( $query );",
        f"\t\t\t$record = (array) {private_prefix}\\typed\\rest\\Todos::remove( $id, $query );",
        f"\t\t\t$record = (array) {private_prefix}\\typed\\rest\\Todos::update( $id, $query, $body );",
    ):
        assert line in lines, line


PACKAGE = Path("dist") / f"{SLUG}.zip"

# Hand-written: what the ZIP holds besides the private runtime classes. The
# main file carries the plugin header, includes/ is the public native PHP, and
# private/wordpresshx/ holds the private runtime with its class map and the
# inventory that ADR-018 places in every plugin.
EXPECTED_PACKAGE_FILES = (
    f"{SLUG}/includes/Bootstrap.php",
    f"{SLUG}/includes/PrivateBridge.php",
    f"{SLUG}/includes/autoload.php",
    f"{SLUG}/includes/register-adapters.php",
    f"{SLUG}/includes/runtime.php",
    f"{SLUG}/private/wordpresshx/classmap.php",
    f"{SLUG}/private/wordpresshx/runtime-manifest.v2.json",
    f"{SLUG}/{SLUG}.php",
    f"{SLUG}/third-party-licenses.txt",
)

# Files a developer or a tool may leave in the build folder. wphx does not own
# them, so they must stay out of the ZIP.
HAND_ADDED = {".DS_Store": b"Finder metadata\n", "notes.txt": b"release notes draft\n"}

STRAY_PACKAGE = b"a ZIP made by hand, not by wphx\n"


def tree_digests(root: Path, prefix: str = "") -> dict[str, str]:
    return {
        prefix + path.relative_to(root).as_posix(): hashlib.sha256(path.read_bytes()).hexdigest()
        for path in sorted(root.rglob("*"))
        if path.is_file()
    }


def refuse_unowned_package(runtime, project: Path) -> str:
    """A file wphx does not own at dist/<slug>.zip stops the build before anything is published."""
    stray = project / PACKAGE
    stray.parent.mkdir()
    stray.write_bytes(STRAY_PACKAGE)
    documents = runtime.command(project, "build", expected=3)
    diagnostic = next(value for value in documents if value.get("event") == "diagnostic")["payload"]["diagnostic"]
    assert diagnostic["code"] == "WPHX3306", diagnostic
    assert diagnostic["message"] == f"unowned destination already exists: {PACKAGE.as_posix()}", diagnostic
    assert diagnostic["source"]["path"] == PACKAGE.as_posix(), diagnostic
    assert diagnostic["remediations"] == [
        "Move or delete the file that wphx does not own at this path, then rerun; nothing was published.",
        "If an earlier build made it, the record of that build, build/wordpress/_GeneratedFiles.json, was deleted. "
        "Then delete everything that it built in `build/wordpress/` and `dist/`.",
    ], diagnostic
    assert stray.read_bytes() == STRAY_PACKAGE
    assert not (project / "build/wordpress/_GeneratedFiles.json").exists()
    stray.unlink()
    return diagnostic["code"]


def check_package(project: Path, plugin: Path, scratch: Path) -> dict[str, str]:
    """Check the ZIP against hand-written layout and format rules; return its files as path -> SHA-256."""
    for name, data in HAND_ADDED.items():
        assert (plugin / name).read_bytes() == data, name
    data = (project / PACKAGE).read_bytes()
    with zipfile.ZipFile(project / PACKAGE) as archive:
        assert archive.comment == b""
        infos = archive.infolist()
        names = [info.filename for info in infos]
        # Sorted, unique, files only, all below one top-level <slug>/ folder.
        assert names == sorted(set(names), key=lambda name: name.encode()), names
        assert all(name.startswith(f"{SLUG}/") and not name.endswith("/") for name in names), names
        for info in infos:
            # The fixed form from docs/architecture/build-and-dev-loop.md.
            # Every file of this plugin gets smaller; a file that did not would be stored.
            assert info.compress_type == zipfile.ZIP_DEFLATED and info.compress_size < info.file_size, info
            assert info.date_time == (1980, 1, 1, 0, 0, 0), info
            assert info.create_system == 3 and info.external_attr >> 16 == 0o100644, info
            assert info.extra == b"" and info.comment == b"", info
            # Runtime files only: no dotfiles or .wphx state, maps, Haxe source, or tests.
            assert not any(segment.startswith(".") for segment in info.filename.split("/")), info.filename
            assert info.filename.endswith((".php", "/runtime-manifest.v2.json", "/third-party-licenses.txt")), info.filename
        private_prefix = load_production_helpers().expected_private_prefix(SLUG)[0].replace(".", "/")
        runtime_prefix = f"{SLUG}/private/wordpresshx/runtime/{private_prefix}/"
        runtime_classes = [name for name in names if name.startswith(runtime_prefix)]
        assert f"{runtime_prefix}typed/rest/Todos.php" in runtime_classes, names
        assert sorted(set(names) - set(runtime_classes)) == sorted(EXPECTED_PACKAGE_FILES), names
        packaged = {name: hashlib.sha256(archive.read(name)).hexdigest() for name in names}
    # The ZIP holds the published plugin folder byte for byte, without the hand-added files.
    published = tree_digests(plugin, f"{SLUG}/")
    for name in HAND_ADDED:
        del published[f"{SLUG}/{name}"]
    assert packaged == published
    # No machine paths or user names.
    for needle in (str(project), str(project.resolve()), str(scratch), str(scratch.resolve()), str(Path.home()), f"/{getpass.getuser()}/"):
        assert needle.encode() not in data, needle
    return {name.removeprefix(f"{SLUG}/"): digest for name, digest in packaged.items()}


def haxe_single_quoted(text: str) -> str:
    return text.replace("\\", "\\\\").replace("'", "\\'").replace("$", "$$")


def write_tamper(helpers, project: Path, rewrites: list[tuple[str, str]]) -> None:
    """Write the site with a project macro that applies each (text in the plan, replacement) in order."""
    source_root = project / "src/typed/rest"
    (source_root / "Tamper.hx").write_text(helpers.TAMPER_MACRO.replace("package typed.news;", "package typed.rest;"))
    builds = "".join(
        "@:build(typed.rest.Tamper.install('" + haxe_single_quoted(original) + "', '" + haxe_single_quoted(replacement) + "'))\n"
        for original, replacement in rewrites
    )
    (source_root / "Site.hx").write_text(SITE_SOURCE.replace("final class Site {", builds + "final class Site {"))


def reject_tampered_routes(helpers, runtime, project: Path) -> int:
    """A project macro can rewrite the plan; wphx must refuse to emit PHP from a tampered route."""
    good_outputs = helpers.output_snapshot(project)

    def reject(copy: Path, case: tuple[str, str, str]) -> None:
        original, replacement, message = case
        write_tamper(helpers, copy, [(original, replacement)])
        documents = runtime.command(copy, "build", expected=5)
        diagnostic = next(value for value in documents if value.get("event") == "diagnostic")
        assert diagnostic["payload"]["diagnostic"]["code"] == "WPHX3301", diagnostic
        assert diagnostic["payload"]["diagnostic"]["message"] == message, diagnostic
        assert helpers.output_snapshot(copy) == good_outputs

    return len(helpers.on_project_copies(project, ROUTE_TAMPERING + HOOK_TAMPERING, reject))


def source_line(source: str, text: str) -> int:
    """The line of the authored source where `text` starts."""
    assert source.count(text) == 1, text
    return source[: source.index(text)].count("\n") + 1


TITLE_LINE = source_line(TODOS_SOURCE, chr(9) + "public static function titleWithSaves(")
ALL_LINE = source_line(TODOS_SOURCE, chr(9) + "public static function all(")
FADED_LINE = source_line(TODOS_SOURCE, chr(9) + "public static function faded(")
CREATE_LINE = source_line(TODOS_SOURCE, chr(9) + "public static function create(")
REMOVE_LINE = source_line(TODOS_SOURCE, chr(9) + "public static function remove(")
SEARCH_LINE = source_line(TODOS_SOURCE, chr(9) + "public static function search(")

# Rewrites that the plan reader accepts, each a list of (text in the
# SDK-written plan, replacement) applied in order, then the expected code,
# position, and start of the message. The private compile checks the planned
# names and result types against the real method
# (WordPress.checkPrivateCallbacks), so a declared hook's callback is refused
# at the method as any other.
COMPILE_TAMPERING = (
    # A route's planned answer changes; the reader accepts an array of strings,
    # and the private compile compares it with the handler's real return type.
    (
        [
            (
                '"response":{"items":[{"name":"id","type":"Int"},{"name":"title","type":"String"},{"name":"done","type":"Bool"}]}',
                '"response":{"items":"String"}',
            )
        ],
        "WPHX7005",
        f"src/typed/rest/Todos.hx:{ALL_LINE}:",
        "WPHX7005: The plugin plan checks that `typed.rest.Todos.all` answers `Array<String>`, but `typed.rest.Todos.all` "
        "returns `Array<{done:Bool,id:Int,title:String}>`. Fix: ",
    ),
    # The constants of an enum abstract in a planned answer change; the
    # private compile reads them from the handler's real return type. The
    # define that carries the answer writes the ";" of "dusk; late" as \u003b.
    (
        [
            (
                '"methodName":"faded","nullable":false,"parameters":[],"query":null,"response":{"items":[{"name":"name","type":"String"},'
                '{"name":"shade","type":{"strings":["light","dusk; late"]}}]}',
                '"methodName":"faded","nullable":false,"parameters":[],"query":null,"response":{"items":[{"name":"name","type":"String"},'
                '{"name":"shade","type":{"strings":["light","faded"]}}]}',
            )
        ],
        "WPHX7005",
        f"src/typed/rest/Todos.hx:{FADED_LINE}:",
        'WPHX7005: The plugin plan checks that `typed.rest.Todos.faded` answers `Array<{name:String,shade:String in ["light","faded"]}>`, '
        'but `typed.rest.Todos.faded` returns `Array<{name:String,shade:String in ["light","dusk\\u003b late"]}>`. Fix: ',
    ),
    # A field of a planned JSON body changes type; the adapter would decode an
    # Int and pass it where the handler reads a String. The private compile
    # reads the body record from the handler's real parameter.
    (
        [
            (
                '{"name":"title","optional":false,"type":"String"}',
                '{"name":"title","optional":false,"type":"Int"}',
            )
        ],
        "WPHX7005",
        f"src/typed/rest/Todos.hx:{CREATE_LINE}:",
        "WPHX7005: The plugin plan passes `typed.rest.Todos.create` the JSON body "
        '`{?note:String,shade:String in ["light","dusk\\u003b late"],tags:Array<String>,title:Int}`, but its `body` has '
        'type `{?note:String,shade:String in ["light","dusk\\u003b late"],tags:Array<String>,title:String}`. Fix: ',
    ),
    # A required field of a planned body becomes optional; the adapter would
    # pass null where the handler reads a String.
    (
        [
            (
                '{"name":"title","optional":false,"type":"String"}',
                '{"name":"title","optional":true,"type":"String"}',
            )
        ],
        "WPHX7005",
        f"src/typed/rest/Todos.hx:{CREATE_LINE}:",
        "WPHX7005: The plugin plan passes `typed.rest.Todos.create` the JSON body "
        '`{?note:String,shade:String in ["light","dusk\\u003b late"],tags:Array<String>,?title:String}`, but its `body` has '
        'type `{?note:String,shade:String in ["light","dusk\\u003b late"],tags:Array<String>,title:String}`. Fix: ',
    ),
    # A planned default differs from the handler's @:default; the generated
    # PHP would give the handler another value than its source declares.
    (
        [('"presence":{"default":false}', '"presence":{"default":true}')],
        "WPHX7005",
        f"src/typed/rest/Todos.hx:{REMOVE_LINE}:",
        "WPHX7005: The plugin plan passes `typed.rest.Todos.remove` the query values `{force:Bool=true}`, but its `query` "
        "is the record `{force:Bool=false}`. Fix: ",
    ),
    # A planned query value changes type; the adapter would pass an Int where the handler reads a String.
    (
        [('{"name":"text","presence":"required","type":"String"}', '{"name":"text","presence":"required","type":"Int"}')],
        "WPHX7005",
        f"src/typed/rest/Todos.hx:{SEARCH_LINE}:",
        "WPHX7005: The plugin plan passes `typed.rest.Todos.search` the query values "
        '`{?done:Bool,page:Int=1,?rank:Int in [1,2],shade:String in ["light","dusk\\u003b late"]="light",sort:String="title",text:Int}`, '
        "but its `query` is the record "
        '`{?done:Bool,page:Int=1,?rank:Int in [1,2],shade:String in ["light","dusk\\u003b late"]="light",sort:String="title",text:String}`. '
        "Fix: ",
    ),
    # The callback parameter is renamed; its type still fits the contract.
    (
        [
            (
                '"methodName":"titleWithSaves","parameters":[{"name":"title","type":"String"},{"name":"todoId","type":"Int"}]',
                '"methodName":"titleWithSaves","parameters":[{"name":"title","type":"String"},{"name":"todo","type":"Int"}]',
            )
        ],
        "WPHX7005",
        f"src/typed/rest/Todos.hx:{TITLE_LINE}:",
        "WPHX7005: The plugin plan calls `typed.rest.Todos.titleWithSaves(title:String, todo:Int)`, but the source declares "
        "`typed.rest.Todos.titleWithSaves` as `(title:String, todoId:Int) -> String`. Fix: ",
    ),
    # The contract and the callback's planned parameter become a WP_Post
    # together; the adapter would pass a HookPost where the method takes an Int.
    (
        [
            ('{"name":"todoId","type":"Int"}]},{"hook"', '{"name":"todoId","type":"WP_Post"}]},{"hook"'),
            (
                '"methodName":"titleWithSaves","parameters":[{"name":"title","type":"String"},{"name":"todoId","type":"Int"}]',
                '"methodName":"titleWithSaves","parameters":[{"name":"title","type":"String"},{"name":"todoId","type":"WP_Post"}]',
            ),
        ],
        "WPHX7005",
        f"src/typed/rest/Todos.hx:{TITLE_LINE}:",
        "WPHX7005: The plugin plan calls `typed.rest.Todos.titleWithSaves(title:String, todoId:WP_Post)`, but the source declares "
        "`typed.rest.Todos.titleWithSaves` as `(title:String, todoId:Int) -> String`. Fix: ",
    ),
    # The declared filter becomes an action: the contract kind and the
    # registration kind change together, and the callback's result becomes
    # Void. The action adapter would drop the title, and apply_filters would
    # return null.
    (
        [
            ('"hook":"typed_rest_todo_title","kind":"filter"', '"hook":"typed_rest_todo_title","kind":"action"'),
            ('"returnType":"String"', '"returnType":"Void"'),
        ],
        "WPHX7005",
        f"src/typed/rest/Todos.hx:{TITLE_LINE}:",
        "WPHX7005: The plugin plan calls `typed.rest.Todos.titleWithSaves(title:String, todoId:Int)` for a `Void` result, "
        "but the source declares `typed.rest.Todos.titleWithSaves` as `(title:String, todoId:Int) -> String`. Fix: ",
    ),
)


def reject_compile_drift(helpers, runtime, project: Path) -> list[str]:
    """Each rewrite passes the plan reader and fails in the private compile, at the method, and publishes nothing."""
    good_outputs = helpers.output_snapshot(project)

    def reject(copy: Path, case: tuple[list[tuple[str, str]], str, str, str]) -> str:
        rewrites, code, position, message = case
        write_tamper(helpers, copy, rewrites)
        documents = runtime.command(copy, "build", expected=5)
        diagnostics = [value["payload"]["diagnostic"] for value in documents if value.get("event") == "diagnostic"]
        assert [diagnostic["code"] for diagnostic in diagnostics] == [code], diagnostics
        assert position in diagnostics[0]["message"] and message in diagnostics[0]["message"], diagnostics
        assert helpers.output_snapshot(copy) == good_outputs
        return code

    return helpers.on_project_copies(project, COMPILE_TAMPERING, reject)


# Rewrites that the plan reader accepts and that change how many values a
# handler takes: the body or the query values planned away, or planned for a
# handler that takes none. The private compile calls each planned handler with the planned
# values, so Haxe refuses the call; the build publishes nothing.
NEW_TODO_BODY = (
    '"body":[{"name":"title","optional":false,"type":"String"},{"name":"note","optional":true,"type":"String"},'
    '{"name":"tags","optional":false,"type":{"items":"String"}},{"name":"shade","optional":false,"type":{"strings":["light","dusk; late"]}}]'
)
ARITY_TAMPERING = (
    (NEW_TODO_BODY, '"body":null'),
    # The query values planned away, or planned for a handler that takes none.
    ('"query":[{"name":"force","presence":{"default":false},"type":"Bool"}]', '"query":null'),
    (
        '"methodName":"all","nullable":false,"parameters":[],"query":null',
        '"methodName":"all","nullable":false,"parameters":[],"query":[{"name":"page","presence":"optional","type":"Int"}]',
    ),
    (
        f'"body":null,"className":"typed.rest.Todos","endColumn":3,"endLine":{REMOVE_LINE + 2},"methodName":"remove"',
        f'"body":[{{"name":"why","optional":false,"type":"String"}}],"className":"typed.rest.Todos","endColumn":3,"endLine":{REMOVE_LINE + 2},'
        '"methodName":"remove"',
    ),
)


def reject_arity_drift(helpers, runtime, project: Path) -> int:
    """Each rewrite passes the plan reader, fails the private compile, and publishes nothing.

    These run in the project itself, so that the build after them shows that
    refused builds leave nothing behind that changes the next package.
    """
    good_outputs = helpers.output_snapshot(project)
    refused = 0
    try:
        for rewrite in ARITY_TAMPERING:
            write_tamper(helpers, project, [rewrite])
            documents = runtime.command(project, "build", expected=5)
            assert any(value.get("event") == "diagnostic" for value in documents), documents
            assert helpers.output_snapshot(project) == good_outputs
            refused += 1
    finally:
        (project / "src/typed/rest/Tamper.hx").unlink()
        (project / "src/typed/rest/Site.hx").write_text(SITE_SOURCE)
    return refused


class WordPressLane:
    def __init__(self) -> None:
        self.compose = [
            "docker",
            "compose",
            "--project-name",
            f"wordpresshx-rest-{os.getpid()}",
            "--file",
            str(COMPOSE_FILE),
            "--profile",
            "mariadb",
        ]

    def run(self, *arguments: str, capture: bool = True) -> str:
        result = subprocess.run(
            [*self.compose, *arguments],
            check=False,
            text=True,
            stdout=subprocess.PIPE if capture else sys.stderr,
            stderr=sys.stderr,
        )
        if result.returncode != 0:
            raise AssertionError(f"docker compose {' '.join(arguments)} exited {result.returncode}")
        return result.stdout if capture else ""

    def php(self, *arguments: str) -> dict[str, object]:
        output = self.run("exec", "--no-TTY", "wordpress-mariadb", "php", *arguments)
        lines = output.splitlines()
        assert len(lines) == 1, output
        return json.loads(lines[0])

    def as_web_server(self, *arguments: str) -> tuple[str, dict[str, object]]:
        """Run plugin-zip-wordpress.php as www-data; return the HTML it printed and its JSON."""
        output = self.run(
            "exec", "--no-TTY", "--user", "www-data", "wordpress-mariadb", "php", "/opt/wordpresshx/plugin-zip-wordpress.php", *arguments
        )
        html, _, last = output.rstrip("\n").rpartition("\n")
        return html, json.loads(last)

    def down(self) -> None:
        subprocess.run([*self.compose, "down", "--volumes", "--remove-orphans"], check=False, stdout=sys.stderr, stderr=sys.stderr)

    def start(self, package: Path, scratch: Path) -> str:
        subprocess.run([sys.executable, str(ROOT / "scripts/docker/check-image-lock.py")], check=True, stdout=sys.stderr)
        self.down()
        subprocess.run(
            ["bash", str(ROOT / "scripts/ci/fetch.sh"), *self.compose, "pull", "mariadb", "wordpress-mariadb"], check=True, stdout=sys.stderr
        )
        subprocess.run([sys.executable, str(ROOT / "scripts/wordpress/verify-distribution.py")], check=True, stdout=sys.stderr)
        subprocess.run([sys.executable, str(ROOT / "scripts/wordpress/start-containers.py"), *self.compose, "up", "--detach", "--wait", "--wait-timeout", "180", "mariadb", "wordpress-mariadb"], check=True, stdout=sys.stderr)
        exec_prefix = " ".join(f"'{part}'" for part in [*self.compose, "exec", "--no-TTY", "wordpress-mariadb"])
        subprocess.run(
            ["bash", "-c", f"source '{ROOT}/scripts/wordpress/wait-for-wordpress.sh' && wait_for_wordpress 90 {exec_prefix}"],
            check=True,
        )
        install = self.php("/opt/wordpresshx/install.php")
        assert install == {"freshInstall": True, "installed": True, "seed": "sdk-090"}, install
        self.run("cp", str(package), f"wordpress-mariadb:/opt/wordpresshx/{SLUG}.zip", capture=False)
        self.run("cp", str(ROOT / "scripts/scaffold/plugin-zip-wordpress.php"), "wordpress-mariadb:/opt/wordpresshx/plugin-zip-wordpress.php", capture=False)
        self.run("cp", str(ROOT / "compiler/wordpress/runtime/activate-plugin.php"), "wordpress-mariadb:/opt/wordpresshx/activate-plugin.php", capture=False)
        self.run("cp", str(ROOT / "scripts/scaffold/plugin-rest-wordpress.php"), "wordpress-mariadb:/opt/wordpresshx/plugin-rest-wordpress.php", capture=False)
        self.run("cp", str(ROOT / "scripts/scaffold/plugin-rest-listener.php"), "wordpress-mariadb:/opt/wordpresshx/plugin-rest-listener.php", capture=False)
        mu_plugin = scratch / "wordpresshx-rest-lane.php"
        mu_plugin.write_text(APPLICATION_PASSWORDS_MU_PLUGIN)
        self.run("exec", "--no-TTY", "wordpress-mariadb", "mkdir", "-p", "/var/www/html/wp-content/mu-plugins", capture=False)
        self.run("cp", str(mu_plugin), "wordpress-mariadb:/var/www/html/wp-content/mu-plugins/wordpresshx-rest-lane.php", capture=False)
        address = self.run("port", "wordpress-mariadb", "80").strip().splitlines()[-1]
        host, port = address.rsplit(":", 1)
        assert host in {"127.0.0.1", "0.0.0.0"}, address
        return f"http://127.0.0.1:{port}"


# Hand-written from Plugin_Upgrader::install_strings: the message the upload
# screen shows after a successful install.
INSTALLED_MESSAGE = "<p>Plugin installed successfully.</p>"


def install_package(lane: WordPressLane, unzip: str, files: dict[str, str]) -> dict[str, object]:
    html, installed = lane.as_web_server("install", f"/opt/wordpresshx/{SLUG}.zip", unzip)
    assert INSTALLED_MESSAGE in html, html
    assert installed == {
        "canUploadPlugins": True,
        "error": None,
        # The installed folder holds exactly the ZIP's files, byte for byte.
        "files": files,
        # get_plugins() reads the name from the main file's plugin header.
        "name": "Typed Rest",
        "pclZipLoaded": unzip == "pclzip",
        # WordPress names the plugin folder after the ZIP's single top-level folder.
        "plugin": f"{SLUG}/{SLUG}.php",
        "result": True,
        "zipArchiveAvailable": True,
    }, (unzip, installed)
    return {"unzip": unzip, "files": len(files)}


# Hand-written from wp_update_plugins in WordPress 7.0: one POST to the
# WordPress.org plugin update check (https when the site supports SSL),
# listing every installed plugin with the headers that get_plugin_data()
# reads, and the active plugins. WordPress 7.0 does not leave a plugin with an
# Update URI out of this request: WordPress.org reads its UpdateURI field and
# returns no update for a plugin whose Update URI is not its own
# wordpress.org page (WordPress 5.8 Update URI dev note). The bundled Hello
# Dolly is a WordPress.org directory plugin without the header: the control.
UPDATE_CHECK_REQUESTS = [{"method": "POST", "url": "https://api.wordpress.org/plugins/update-check/1.1/"}]
UPDATE_CHECK_PLUGINS = ["akismet/akismet.php", "hello.php", f"{SLUG}/{SLUG}.php"]
UPDATE_CHECK_ENTRY = {
    "Name": "Typed Rest",
    "PluginURI": "",
    "Version": "0.0.0",
    "Description": "Typed Rest generated by WordPressHx.",
    "Author": "WordPressHx project",
    "AuthorURI": "",
    "TextDomain": SLUG,
    # get_plugin_data returns an empty string when the plugin omits Domain Path.
    "DomainPath": "",
    "Network": False,
    "RequiresWP": "7.0",
    "RequiresPHP": "7.4",
    "UpdateURI": "false",
    "RequiresPlugins": "",
    "Title": "Typed Rest",
    "AuthorName": "WordPressHx project",
}


def check_update_request(lane: WordPressLane) -> dict[str, object]:
    html, update_check = lane.as_web_server("update-check")
    assert html == "", html
    assert update_check["requests"] == UPDATE_CHECK_REQUESTS, update_check["requests"]
    sent = update_check["sent"]
    assert sorted(sent["plugins"]) == UPDATE_CHECK_PLUGINS, sorted(sent["plugins"])
    assert sent["active"] == [f"{SLUG}/{SLUG}.php"], sent["active"]
    assert sent["plugins"][f"{SLUG}/{SLUG}.php"] == UPDATE_CHECK_ENTRY, sent["plugins"][f"{SLUG}/{SLUG}.php"]
    control = sent["plugins"]["hello.php"]
    assert (control["Name"], control["UpdateURI"]) == ("Hello Dolly", ""), control
    return {"plugin": "false", "control": "hello.php"}


def remove_plugin(lane: WordPressLane, was_active: bool) -> None:
    _, removed = lane.as_web_server("remove", f"{SLUG}/{SLUG}.php")
    assert removed == {
        "activeAfterDeactivate": False,
        "activeBefore": was_active,
        "canDeletePlugins": True,
        "deleted": True,
        "directoryExists": False,
        "error": None,
        "listed": False,
        "outputBytes": 0,
    }, removed


def request(base_url: str, path: str, query: str, credentials: dict[str, str] | None) -> tuple[int, str, object]:
    url = base_url + "/?rest_route=" + urllib.parse.quote(path, safe="/") + ("&" + query if query else "")
    headers = {"Accept": "application/json"}
    if credentials is not None:
        token = base64.b64encode(f"{credentials['login']}:{credentials['password']}".encode()).decode()
        headers["Authorization"] = "Basic " + token
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=30) as response:
            status, content_type, body = response.status, response.headers.get("Content-Type", ""), response.read()
    except urllib.error.HTTPError as error:
        status, content_type, body = error.code, error.headers.get("Content-Type", ""), error.read()
    return status, content_type, json.loads(body)


# Hand-written: the JSON keys of a Scored item in the order they are sent.
# Fields declared in one file keep their order; fields from several files are
# ordered by each file's path in its class path, so typed/rest/Todos.hx (score)
# comes before wordpresshx/api/Post.hx (id, type, status, title, slug, link, date).
SCORED_KEY_ORDER = [["score", "id", "type", "status", "title", "slug", "link", "date", "authorId", "parentId", "menuOrder", "modified"]]


def json_key_order(base_url: str, path: str) -> object:
    """The answer with each JSON object replaced by its keys, in the order the server sent them."""
    url = base_url + "/?rest_route=" + urllib.parse.quote(path, safe="/")
    with urllib.request.urlopen(urllib.request.Request(url, headers={"Accept": "application/json"}), timeout=30) as response:
        return json.loads(response.read(), object_pairs_hook=lambda pairs: [key for key, _ in pairs])


def send(
    base_url: str,
    method: str,
    path: str,
    query: str = "",
    body: bytes | None = None,
    content_type: str | None = None,
    credentials: dict[str, str] | None = None,
    cookies: dict[str, str] | None = None,
    nonce: str | None = None,
) -> tuple[int, object]:
    """One REST request with any method and body, as a non-Haxe client sends it; redirects are not followed."""
    port = int(base_url.rsplit(":", 1)[1])
    target = "/?rest_route=" + urllib.parse.quote(path, safe="/") + ("&" + query if query else "")
    headers = {"Host": SITE_HOST, "Accept": "application/json"}
    if content_type is not None:
        headers["Content-Type"] = content_type
    if credentials is not None:
        token = base64.b64encode(f"{credentials['login']}:{credentials['password']}".encode()).decode()
        headers["Authorization"] = "Basic " + token
    if cookies:
        headers["Cookie"] = "; ".join(f"{name}={value}" for name, value in cookies.items())
    if nonce is not None:
        headers["X-WP-Nonce"] = nonce
    connection = http.client.HTTPConnection("127.0.0.1", port, timeout=30)
    try:
        connection.request(method, target, body=body, headers=headers)
        response = connection.getresponse()
        status, content_type_sent, data = response.status, response.getheader("Content-Type") or "", response.read()
    finally:
        connection.close()
    assert content_type_sent.startswith("application/json"), (method, path, content_type_sent, data)
    return status, json.loads(data)


def json_body(value: object) -> tuple[bytes, str]:
    return json.dumps(value).encode(), "application/json"


# The host that WordPress's home and siteurl options name in the lane (docker/wordpress/install.php).
SITE_HOST = "wordpresshx.test"


class CookieSession:
    """A browser's session: WordPress cookies from logging in at wp-login.php, and the REST nonce that core gives the user."""

    def __init__(self, base_url: str) -> None:
        self.port = int(base_url.rsplit(":", 1)[1])
        self.cookies: dict[str, str] = {}

    def request(self, method: str, target: str, form: list[tuple[str, str]] | None = None) -> tuple[int, str]:
        connection = http.client.HTTPConnection("127.0.0.1", self.port, timeout=30)
        headers = {"Host": SITE_HOST}
        if self.cookies:
            headers["Cookie"] = "; ".join(f"{name}={value}" for name, value in self.cookies.items())
        data = None
        if form is not None:
            data = urllib.parse.urlencode(form)
            headers["Content-Type"] = "application/x-www-form-urlencoded"
        try:
            connection.request(method, target, body=data, headers=headers)
            response = connection.getresponse()
            for header in response.msg.get_all("Set-Cookie") or []:
                name, _, rest = header.partition("=")
                value = rest.split(";", 1)[0]
                if "expires=Thu, 01-Jan-1970" in header or "Max-Age=0" in header:
                    self.cookies.pop(name, None)
                else:
                    self.cookies[name] = value
            return response.status, response.read().decode("utf-8")
        finally:
            connection.close()

    def log_in(self, login: str, password: str) -> str:
        """Log in as the login form does and return the user's REST nonce from core's rest-nonce Ajax action."""
        self.request("GET", "/wp-login.php")
        status, _ = self.request(
            "POST",
            "/wp-login.php",
            [("log", login), ("pwd", password), ("wp-submit", "Log In"), ("redirect_to", f"http://{SITE_HOST}/wp-admin/"), ("testcookie", "1")],
        )
        assert status == 302 and any(name.startswith("wordpress_logged_in_") for name in self.cookies), (status, sorted(self.cookies))
        status, nonce = self.request("GET", "/wp-admin/admin-ajax.php?action=rest-nonce")
        assert status == 200 and len(nonce) == 10 and all(character in "0123456789abcdef" for character in nonce), (status, nonce)
        return nonce


NOT_AN_OBJECT = {"code": "rest_invalid_json", "message": "The request body is not a JSON object.", "data": {"status": 400}}
NO_ROUTE = {"code": "rest_no_route", "message": "No route was found matching the URL and request method.", "data": {"status": 404}}
NEW_TODO = {"title": "Soup", "tags": ["quick", "warm"], "shade": "dusk; late"}


def invalid(names: str) -> dict[str, object]:
    return {"code": "rest_invalid_param", "message": "Invalid parameter(s): " + names, "data": {"status": 400}}


# (user or None, method, path, raw body and content type or None, expected
# status, expected JSON), hand-written from the handlers in TODOS_SOURCE, the
# generated body decoder, and the WordPress 7.0 source named in the module
# docstring. The users authenticate with application passwords, which need
# no nonce.
WRITE_CASES = (
    # The decoded body reaches the handler typed: the note it left out is null,
    # the tags an Array, the shade one of Shade's constants.
    ("author", "POST", "/typed-rest/v1/todos", json_body(NEW_TODO), 200,
     {"id": 100, "title": "Soup", "note": "(no note)", "tags": 2, "shade": "dusk; late"}),
    ("author", "PUT", "/typed-rest/v1/todos/7", json_body({"title": "Stew", "note": "Salt last", "tags": [], "shade": "light"}), 200,
     {"id": 7, "title": "Stew", "note": "Salt last", "tags": 0, "shade": "light"}),
    # PATCH sends only the fields it changes; a field sent as null is left out too.
    ("author", "PATCH", "/typed-rest/v1/todos/7", json_body({"done": True}), 200, {"id": 7, "title": "Todo 7", "done": True}),
    ("author", "PATCH", "/typed-rest/v1/todos/8", json_body({"title": "Eight", "done": None}), 200, {"id": 8, "title": "Eight", "done": True}),
    ("author", "PATCH", "/typed-rest/v1/todos/7", json_body({}), 200, {"id": 7, "title": "Todo 7", "done": False}),
    # A DELETE without ?force reads its default, false.
    ("author", "DELETE", "/typed-rest/v1/todos/7", None, 200, {"id": 7, "title": "Trashed 7", "done": True}),
    # WordPress parses a JSON body before the permission check and answers 400 for one that does not parse.
    ("author", "POST", "/typed-rest/v1/todos", (b'{"title":', "application/json"), 400,
     {"code": "rest_invalid_json", "message": "Invalid JSON body passed.",
      "data": {"status": 400, "json_error_code": 4, "json_error_message": "Syntax error"}}),
    (None, "POST", "/typed-rest/v1/todos", (b'{"title":', "application/json"), 400,
     {"code": "rest_invalid_json", "message": "Invalid JSON body passed.",
      "data": {"status": 400, "json_error_code": 4, "json_error_message": "Syntax error"}}),
    # The generated decoder refuses a body of other types, with incomplete or undeclared fields, or that is not JSON.
    ("author", "POST", "/typed-rest/v1/todos", json_body({**NEW_TODO, "title": 5}), 400, invalid("title")),
    ("author", "POST", "/typed-rest/v1/todos", json_body({**NEW_TODO, "tags": ["quick", 7]}), 400, invalid("tags")),
    ("author", "POST", "/typed-rest/v1/todos", json_body({**NEW_TODO, "shade": "dark"}), 400, invalid("shade")),
    ("author", "POST", "/typed-rest/v1/todos", json_body({**NEW_TODO, "note": False}), 400, invalid("note")),
    ("author", "POST", "/typed-rest/v1/todos", json_body({**NEW_TODO, "colour": "red"}), 400, invalid("colour")),
    ("author", "PUT", "/typed-rest/v1/todos/7", json_body({"tags": []}), 400,
     {"code": "rest_missing_callback_param", "message": "Missing parameter(s): title, shade", "data": {"status": 400}}),
    ("author", "PATCH", "/typed-rest/v1/todos/7", json_body({"done": "yes"}), 400, invalid("done")),
    # A JSON array is not an object, and a JSON object is not an Array, also one with the keys "0", "1".
    ("author", "PATCH", "/typed-rest/v1/todos/7", json_body(["done"]), 400, NOT_AN_OBJECT),
    ("author", "POST", "/typed-rest/v1/todos", json_body({**NEW_TODO, "tags": {"0": "quick", "1": "warm"}}), 400, invalid("tags")),
    # A JSON string is not an object. (Not sent to a route with path values: there WordPress 7.0's own
    # WP_REST_Request::sanitize_params loops over the JSON string and warns.)
    ("author", "POST", "/typed-rest/v1/todos", json_body("Soup"), 400, NOT_AN_OBJECT),
    ("author", "PATCH", "/typed-rest/v1/todos/7", None, 400, NOT_AN_OBJECT),
    ("author", "POST", "/typed-rest/v1/todos", (b"title=Soup&shade=light", "application/x-www-form-urlencoded"), 400, NOT_AN_OBJECT),
    # The permission is checked before the handler's adapter reads the body.
    (None, "POST", "/typed-rest/v1/todos", json_body({"title": 5}), 401, {**FORBIDDEN, "data": {"status": 401}}),
    ("subscriber", "DELETE", "/typed-rest/v1/todos/7", None, 403, {**FORBIDDEN, "data": {"status": 403}}),
    # A route serves only its own method; WordPress answers 404 for another one.
    ("author", "PUT", "/typed-rest/v1/todos", json_body(NEW_TODO), 404, NO_ROUTE),
    ("author", "POST", "/typed-rest/v1/lookup/3", json_body({}), 404, NO_ROUTE),
    ("author", "DELETE", "/typed-rest/v1/greetings/ada", None, 404, NO_ROUTE),
)

COOKIE_INVALID_NONCE = {"code": "rest_cookie_invalid_nonce", "message": "Cookie check failed", "data": {"status": 403}}

# (nonce: "valid", "none" or "forged"; method; path; extra query string; body
# or None; expected status; expected JSON) for the author's browser cookies,
# hand-written from rest_cookie_check_errors: without a nonce WordPress treats
# the request as a visitor's, so the UserCan(EditPosts) permission answers
# 401, and with a nonce that does not verify it answers 403 before any route
# runs. The `_method` override lets a GET request, such as an image on
# another site, ask for a DELETE; it runs only with the nonce.
COOKIE_CASES = (
    ("valid", "POST", "/typed-rest/v1/todos", "", json_body(NEW_TODO), 200,
     {"id": 100, "title": "Soup", "note": "(no note)", "tags": 2, "shade": "dusk; late"}),
    ("valid", "PATCH", "/typed-rest/v1/todos/7", "", json_body({"done": True}), 200, {"id": 7, "title": "Todo 7", "done": True}),
    ("none", "POST", "/typed-rest/v1/todos", "", json_body(NEW_TODO), 401, {**FORBIDDEN, "data": {"status": 401}}),
    ("none", "PUT", "/typed-rest/v1/todos/7", "", json_body(NEW_TODO), 401, {**FORBIDDEN, "data": {"status": 401}}),
    ("none", "PATCH", "/typed-rest/v1/todos/7", "", json_body({"done": True}), 401, {**FORBIDDEN, "data": {"status": 401}}),
    ("none", "DELETE", "/typed-rest/v1/todos/7", "", None, 401, {**FORBIDDEN, "data": {"status": 401}}),
    ("forged", "POST", "/typed-rest/v1/todos", "", json_body(NEW_TODO), 403, COOKIE_INVALID_NONCE),
    ("forged", "DELETE", "/typed-rest/v1/todos/7", "", None, 403, COOKIE_INVALID_NONCE),
    ("none", "GET", "/typed-rest/v1/todos/7", "_method=DELETE", None, 401, {**FORBIDDEN, "data": {"status": 401}}),
    ("query", "GET", "/typed-rest/v1/todos/7", "_method=DELETE", None, 200, {"id": 7, "title": "Trashed 7", "done": True}),
)

# A nonce that has the form of one but that WordPress never gave this user.
FORGED_NONCE = "0123456789"


def query_refused(*invalid: tuple[str, str, str, object]) -> dict[str, object]:
    """WordPress's 400 for query values that fail their args schema: each (name, detail code, message, detail data)."""
    return {
        "code": "rest_invalid_param",
        "message": "Invalid parameter(s): " + ", ".join(name for name, _, _, _ in invalid),
        "data": {
            "status": 400,
            "params": {name: message for name, _, message, _ in invalid},
            "details": {name: {"code": code, "message": message, "data": data} for name, code, message, data in invalid},
        },
    }


def not_of_type(name: str, schema_type: str) -> tuple[str, str, str, object]:
    return (name, "rest_invalid_type", f"{name} is not of type {schema_type}.", {"param": name})


def in_body(name: str) -> dict[str, object]:
    return {"code": "rest_invalid_param", "message": "Query value(s) sent in the request body: " + name + ". Send them in the query string.", "data": {"status": 400}}


IN_BODY_TEXT = in_body("text")
IN_BODY_FORCE = in_body("force")


def found(text: str, page: int = 1, done: str = "any", shade: str = "light", rank: int = 0, sort: str = "title") -> dict[str, object]:
    return {"text": text, "page": page, "done": done, "shade": shade, "rank": rank, "sort": sort}


# (user or None, method, path, query string, JSON body or None, expected
# status, expected JSON), hand-written from the handlers in TODOS_SOURCE and
# the WordPress 7.0 source named in the module docstring. WordPress checks
# and converts each query value against the args that the route registers
# before the permission check and the handler: an integer such as `5.0` or
# a boolean such as `FALSE` (rest_is_integer, rest_is_boolean), a value
# outside an enum's constants (rest_validate_enum), a required value left
# out (has_valid_params). The handler reads the converted values, with the
# defaults for the values left out.
QUERY_CASES = (
    (None, "GET", "/typed-rest/v1/search", "text=soup&page=2&done=true&shade=dusk%3B%20late&rank=2&sort=date", None, 200,
     found("soup", 2, "yes", "dusk; late", 2, "date")),
    # Defaults: page 1, shade light, sort title; done and rank are left out.
    (None, "GET", "/typed-rest/v1/search", "text=soup", None, 200, found("soup")),
    # WordPress's own conversions of the text of a query string.
    (None, "GET", "/typed-rest/v1/search", "text=s%C3%BCppe&page=5.0&done=FALSE&rank=1", None, 200, found("süppe", 5, "no", rank=1)),
    # An empty value is a value; names that the route does not declare are not read.
    (None, "GET", "/typed-rest/v1/search", "text=&colour=red", None, 200, found("")),
    # WordPress reads _fields itself, which is why a query field may not be named so.
    (None, "GET", "/typed-rest/v1/search", "text=soup&_fields=page", None, 200, {"page": 1}),
    (None, "GET", "/typed-rest/v1/search", "", None, 400,
     {"code": "rest_missing_callback_param", "message": "Missing parameter(s): text", "data": {"status": 400, "params": ["text"]}}),
    (None, "GET", "/typed-rest/v1/search", "text=soup&page=two", None, 400, query_refused(not_of_type("page", "integer"))),
    (None, "GET", "/typed-rest/v1/search", "text=soup&page=2147483648", None, 400,
     query_refused(("page", "rest_out_of_bounds", "page must be between -2147483648 (inclusive) and 2147483647 (inclusive)", None))),
    (None, "GET", "/typed-rest/v1/search", "text=soup&done=yes", None, 400, query_refused(not_of_type("done", "boolean"))),
    (None, "GET", "/typed-rest/v1/search", "text=soup&page=two&done=yes", None, 400,
     query_refused(not_of_type("page", "integer"), not_of_type("done", "boolean"))),
    (None, "GET", "/typed-rest/v1/search", "text=soup&shade=dark", None, 400,
     query_refused(("shade", "rest_not_in_enum", "shade is not one of light and dusk; late.", None))),
    (None, "GET", "/typed-rest/v1/search", "text=soup&rank=3", None, 400,
     query_refused(("rank", "rest_not_in_enum", "rank is not one of 1 and 2.", None))),
    (None, "GET", "/typed-rest/v1/search", "text%5B%5D=soup", None, 400, query_refused(not_of_type("text", "string"))),
    # The lower bound of an Int, and an Int enum's text that WordPress reads as a number.
    (None, "GET", "/typed-rest/v1/search", "text=soup&page=-2147483649", None, 400,
     query_refused(("page", "rest_out_of_bounds", "page must be between -2147483648 (inclusive) and 2147483647 (inclusive)", None))),
    (None, "GET", "/typed-rest/v1/search", "text=soup&rank=2.0", None, 200, found("soup", rank=2)),
    # rest_is_integer accepts 1e400 (INF), which (int) would make 0; the bounds refuse it.
    (None, "GET", "/typed-rest/v1/search", "text=soup&rank=1e400", None, 400,
     query_refused(("rank", "rest_out_of_bounds", "rank must be between -2147483648 (inclusive) and 2147483647 (inclusive)", None))),
    # WordPress's string schema takes any bytes; the generated PHP refuses text that is not UTF-8.
    (None, "GET", "/typed-rest/v1/search", "text=%FF", None, 400,
     {"code": "rest_invalid_param", "message": "Invalid parameter(s): text", "data": {"status": 400}}),
    # WordPress checks a value of a query name in a JSON or form body too, and
    # its required check accepts it; the handler reads the query string only,
    # so the generated PHP refuses a query value sent in the body.
    (None, "GET", "/typed-rest/v1/search", "", json_body({"text": "soup"}), 400, IN_BODY_TEXT),
    # DELETE options: ?force=true deletes, ?force=0 and no force trash.
    ("author", "DELETE", "/typed-rest/v1/todos/7", "force=true", None, 200, {"id": 7, "title": "Deleted 7", "done": True}),
    ("author", "DELETE", "/typed-rest/v1/todos/7", "force=0", None, 200, {"id": 7, "title": "Trashed 7", "done": True}),
    # apiFetch sends `data` as a JSON body: force there would be checked by WordPress and then not read.
    ("author", "DELETE", "/typed-rest/v1/todos/7", "", json_body({"force": True}), 400, IN_BODY_FORCE),
    ("author", "DELETE", "/typed-rest/v1/todos/7", "", (b"force=1", "application/x-www-form-urlencoded"), 400, IN_BODY_FORCE),
    ("author", "DELETE", "/typed-rest/v1/todos/7", "force=true", json_body({"reason": "old"}), 200, {"id": 7, "title": "Deleted 7", "done": True}),
    # WordPress checks the query values before the permission.
    (None, "DELETE", "/typed-rest/v1/todos/7", "force=maybe", None, 400, query_refused(not_of_type("force", "boolean"))),
    (None, "DELETE", "/typed-rest/v1/todos/7", "force=true", None, 401, {**FORBIDDEN, "data": {"status": 401}}),
    # A path value, query values and a JSON body in one request.
    ("author", "PATCH", "/typed-rest/v1/todos/7", "notify=1", json_body({"done": True}), 200,
     {"id": 7, "title": "[notified] Todo 7", "done": True}),
)

# Hand-written from WP_REST_Server::get_data_for_route: the namespace index
# lists each endpoint's args with the schema keywords it registers, and
# required as a boolean for each.
INDEX_SEARCH = {"methods": ["GET"], "args": {name: {**schema, "required": schema.get("required", False)} for name, schema in SEARCH_ARGUMENTS.items()}}
INDEX_REMOVE = {"methods": ["DELETE"], "args": {name: {**schema, "required": False} for name, schema in REMOVE_ARGUMENTS.items()}}


def exercise_queries(base_url: str, users: dict[str, dict[str, object]]) -> list[dict[str, object]]:
    observed = []
    for user, method, path, query, payload, expected_status, expected_body in QUERY_CASES:
        body, content_type = payload if payload is not None else (None, None)
        credentials = None if user is None else users[user]
        status, answer = send(base_url, method, path, query, body=body, content_type=content_type, credentials=credentials)
        assert (status, answer) == (expected_status, expected_body), (user, method, path, query, status, answer)
        observed.append({"user": user or "anonymous", "method": method, "path": path + ("?" + query if query else ""), "status": status})
    status, index = send(base_url, "GET", "/typed-rest/v1")
    assert status == 200, (status, index)
    assert index["routes"]["/typed-rest/v1/search"]["endpoints"] == [INDEX_SEARCH], index["routes"]["/typed-rest/v1/search"]
    endpoints = index["routes"]["/typed-rest/v1/todos/(?P<id>\\d+)"]["endpoints"]
    assert endpoints[3] == INDEX_REMOVE, endpoints
    return observed


def exercise_writes(base_url: str, users: dict[str, dict[str, object]]) -> list[dict[str, object]]:
    observed = []
    for user, method, path, payload, expected_status, expected_body in WRITE_CASES:
        body, content_type = payload if payload is not None else (None, None)
        credentials = None if user is None else users[user]
        status, answer = send(base_url, method, path, body=body, content_type=content_type, credentials=credentials)
        assert (status, answer) == (expected_status, expected_body), (user, method, path, payload, status, answer)
        observed.append({"user": user or "anonymous", "method": method, "path": path, "status": status})
    session = CookieSession(base_url)
    nonce = session.log_in(str(users["author"]["login"]), str(users["author"]["loginPassword"]))
    for kind, method, path, query, payload, expected_status, expected_body in COOKIE_CASES:
        body, content_type = payload if payload is not None else (None, None)
        header_nonce = {"valid": nonce, "forged": FORGED_NONCE}.get(kind)
        full_query = query + ("&_wpnonce=" + nonce if kind == "query" else "")
        status, answer = send(
            base_url, method, path, full_query, body=body, content_type=content_type, cookies=session.cookies, nonce=header_nonce
        )
        assert (status, answer) == (expected_status, expected_body), (kind, method, path, query, status, answer)
        observed.append({"user": "author-cookies", "nonce": kind, "method": method, "path": path + ("?" + query if query else ""), "status": status})
    return observed


TODO_SEVEN = {"id": 7, "title": "Todo 7", "done": False}
SAVED_TODO = {"id": 100, "title": "Buy milk", "note": "(no note)", "tags": 1, "shade": "light"}
NEW_TODO = {"title": "Buy milk", "tags": ["shop"], "shade": "light"}

BOARD = {"columns": [{"name": "Now", "cards": ["a", "b"]}, {"name": "Later", "cards": []}], "limit": 5}
SAVED_BOARD = {"message": "Now: a + b; Later: ", "length": 5}


def refused(code: str, status: int | None = None) -> dict[str, object]:
    return {"error": code, "status": status}


# (user, ability, input, what WP_Ability::execute() returns), as PHP code of
# another plugin calls it. Hand-written from WP_Ability::execute: it checks the
# input first, then the permission, then calls the ability.
ABILITY_CASES = (
    ("administrator", "find-todo", {"id": 7}, {"value": TODO_SEVEN}),
    ("author", "find-todo", {"id": 7}, {"value": TODO_SEVEN}),
    ("subscriber", "find-todo", {"id": 7}, refused("ability_invalid_permissions")),
    (None, "find-todo", {"id": 7}, refused("ability_invalid_permissions")),
    ("administrator", "find-todo", {"id": "seven"}, refused("ability_invalid_input")),
    ("administrator", "find-todo", {"id": 2147483648}, refused("ability_invalid_input")),
    ("administrator", "find-todo", {}, refused("ability_invalid_input")),
    ("administrator", "find-todo", None, refused("ability_invalid_input")),
    ("administrator", "find-todo", {"id": 7, "extra": 1}, refused("ability_invalid_input")),
    # The path /todos/{id} takes digits only, so the route never gets -7.
    ("administrator", "find-todo", {"id": -7}, refused("rest_invalid_param", 400)),
    (None, "greet-person", {"name": "ada-lovelace"}, {"value": {"message": "Hello, ada-lovelace!", "length": 12}}),
    (None, "greet-person", {"name": "ada/lovelace"}, refused("rest_invalid_param", 400)),
    # The route's own 404 keeps its code.
    (None, "look-up-todo", {"id": 3}, {"value": {"id": 3, "title": "Todo 3", "done": False}}),
    (None, "look-up-todo", {"id": 11}, refused("wordpresshx_not_found", 404)),
    # WordPress catches what a handler throws.
    (None, "look-up-todo", {"id": 99}, refused("ability_callback_exception")),
    # Nothing is required: no input, an empty one, and part of it.
    (None, "repeat-greeting", None, {"value": {"message": "Hello!", "length": 2}}),
    (None, "repeat-greeting", {}, {"value": {"message": "Hello!", "length": 2}}),
    (None, "repeat-greeting", {"name": "Ada"}, {"value": {"message": "Hello, Ada!", "length": 2}}),
    (None, "list-todos", None, {"value": [{"id": 1, "title": "Todo 1", "done": False}, {"id": 2, "title": "Todo 2", "done": True}]}),
    # The route's defaults.
    (None, "search-todos", {"text": "milk"}, {"value": {"text": "milk", "page": 1, "done": "any", "shade": "light", "rank": 0, "sort": "title"}}),
    (
        None,
        "search-todos",
        {"text": "milk", "page": 3, "done": False, "shade": "dusk; late", "rank": 2, "sort": "id"},
        {"value": {"text": "milk", "page": 3, "done": "no", "shade": "dusk; late", "rank": 2, "sort": "id"}},
    ),
    (None, "search-todos", {"text": "milk", "shade": "dark"}, refused("ability_invalid_input")),
    ("author", "add-todo", NEW_TODO, {"value": SAVED_TODO}),
    ("author", "add-todo", {**NEW_TODO, "note": None}, {"value": SAVED_TODO}),
    ("author", "add-todo", {**NEW_TODO, "note": "Two litres", "tags": []}, {"value": {**SAVED_TODO, "note": "Two litres", "tags": 0}}),
    ("author", "add-todo", {**NEW_TODO, "tags": [7]}, refused("ability_invalid_input")),
    ("author", "add-todo", {"title": "Buy milk"}, refused("ability_invalid_input")),
    # WordPress would split the text into two items, and drop the key of the object.
    ("author", "add-todo", {**NEW_TODO, "tags": "shop, food"}, refused("rest_invalid_param", 400)),
    ("author", "add-todo", {**NEW_TODO, "tags": {"5": "shop"}}, refused("rest_invalid_param", 400)),
    ("author", "add-board", BOARD, {"value": SAVED_BOARD}),
    ("author", "add-board", {**BOARD, "labels": None}, {"value": SAVED_BOARD}),
    ("author", "add-board", {**BOARD, "labels": ["home", "work"]}, {"value": {**SAVED_BOARD, "message": SAVED_BOARD["message"] + " (home + work)"}}),
    ("author", "add-board", {**BOARD, "labels": "home, work"}, refused("rest_invalid_param", 400)),
    ("author", "add-board", {**BOARD, "columns": [{"name": "Now", "cards": "a, b"}]}, refused("rest_invalid_param", 400)),
    # Unlike the route's body, WordPress takes these for the Int 1000, 5 and 5, and 1 and "true" for true.
    ("author", "add-board", {**BOARD, "limit": "1e3"}, {"value": {**SAVED_BOARD, "length": 1000}}),
    ("author", "add-board", {**BOARD, "limit": " 5"}, {"value": SAVED_BOARD}),
    ("author", "add-board", {**BOARD, "limit": 5.0}, {"value": SAVED_BOARD}),
    ("author", "add-board", {**BOARD, "limit": 5.5}, refused("ability_invalid_input")),
    ("author", "change-todo", {"id": 7, "done": 1}, {"value": {**TODO_SEVEN, "done": True}}),
    ("author", "change-todo", {"id": 7, "done": "true"}, {"value": {**TODO_SEVEN, "done": True}}),
    # The route ignores a query value that it does not declare.
    (None, "search-todos", {"text": "milk", "extra": "1"}, refused("ability_invalid_input")),
    ("subscriber", "add-todo", NEW_TODO, refused("ability_invalid_permissions")),
    ("author", "change-todo", {"id": 7}, {"value": TODO_SEVEN}),
)

# Hand-written: the plugin's category, and each ability with the meta that WordPress keeps.
SAID_NOTHING = {"readonly": None, "destructive": None, "idempotent": None}
READS = {**SAID_NOTHING, "readonly": True}
EXPECTED_ABILITIES = {
    "category": {"label": "Typed Rest", "described": True},
    "abilities": {
        "typed-rest/find-todo": {"category": "typed-rest", "showInRest": True, "annotations": READS, "mcp": {"public": True}},
        "typed-rest/greet-person": {"category": "typed-rest", "showInRest": False, "annotations": READS, "mcp": None},
        "typed-rest/look-up-todo": {"category": "typed-rest", "showInRest": False, "annotations": READS, "mcp": None},
        "typed-rest/list-todos": {"category": "typed-rest", "showInRest": False, "annotations": READS, "mcp": None},
        "typed-rest/add-todo": {"category": "typed-rest", "showInRest": True, "annotations": SAID_NOTHING, "mcp": None},
        "typed-rest/change-todo": {
            "category": "typed-rest",
            "showInRest": True,
            "annotations": {**SAID_NOTHING, "destructive": True, "idempotent": True},
            "mcp": None,
        },
        "typed-rest/search-todos": {"category": "typed-rest", "showInRest": False, "annotations": READS, "mcp": None},
        "typed-rest/repeat-greeting": {"category": "typed-rest", "showInRest": False, "annotations": READS, "mcp": None},
        "typed-rest/add-board": {"category": "typed-rest", "showInRest": False, "annotations": SAID_NOTHING, "mcp": None},
    },
    "doingItWrong": [],
}

ABILITIES_PATH = "/wp-abilities/v1/abilities"

# (method, route, query string, JSON body, status): what the route itself answers where its ability differs.
ROUTE_TWINS = (
    ("POST", "/boards", "", {**BOARD, "limit": "1e3"}, 400),
    ("POST", "/boards", "", {**BOARD, "limit": " 5"}, 400),
    ("POST", "/boards", "", {**BOARD, "limit": 5.0}, 400),
    ("PATCH", "/todos/7", "", {"done": 1}, 400),
    ("PATCH", "/todos/7", "", {"done": "true"}, 400),
    ("POST", "/boards", "", {**BOARD, "labels": "home, work"}, 400),
    ("GET", "/search", "text=milk&extra=1", None, 200),
)

# (user, method, ability, query string, JSON input, status, answer or error code):
# hand-written from WP_REST_Abilities_V1_Run_Controller. A run that only reads is a
# GET, a destructive idempotent one a DELETE, and both send their input as text in
# the query string; any other run is a POST.
ABILITY_RUNS = (
    ("administrator", "GET", "find-todo", "input[id]=7", None, 200, TODO_SEVEN),
    ("subscriber", "GET", "find-todo", "input[id]=7", None, 403, "rest_ability_cannot_execute"),
    (None, "GET", "find-todo", "input[id]=7", None, 401, "rest_ability_cannot_execute"),
    ("administrator", "GET", "find-todo", "input[id]=seven", None, 400, "ability_invalid_input"),
    ("administrator", "GET", "search-todos", "input[text]=milk", None, 404, "rest_ability_not_found"),
    ("administrator", "POST", "add-todo", "", NEW_TODO, 200, SAVED_TODO),
    ("administrator", "POST", "add-todo", "", {"title": "Buy milk"}, 400, "ability_invalid_input"),
    ("subscriber", "POST", "add-todo", "", NEW_TODO, 403, "rest_ability_cannot_execute"),
    ("administrator", "GET", "add-todo", "", None, 405, "rest_ability_invalid_method"),
    (
        "administrator",
        "DELETE",
        "change-todo",
        "input[id]=7&input[done]=true&input[notify]=1",
        None,
        200,
        {"id": 7, "title": "[notified] Todo 7", "done": True},
    ),
)


def exercise_abilities(lane: WordPressLane, base_url: str, users: dict[str, dict[str, object]]) -> dict[str, int]:
    cases = [{"user": user, "ability": f"{SLUG}/{ability}", "input": value} for user, ability, value, _ in ABILITY_CASES]
    observed = lane.php("/opt/wordpresshx/plugin-rest-wordpress.php", "abilities", BRIDGE, json.dumps(cases))
    results = observed.pop("results")
    assert observed == EXPECTED_ABILITIES, json.dumps(observed, indent=2)
    for (user, ability, value, expected), result in zip(ABILITY_CASES, results, strict=True):
        assert result == expected, (user, ability, value, result)
    # Any logged-in user sees the list; it holds only what the author shows.
    status, listed = send(base_url, "GET", ABILITIES_PATH, "per_page=100", credentials=users["subscriber"])
    assert status == 200, (status, listed)
    shown = [ability["name"] for ability in listed if ability["name"].startswith(f"{SLUG}/")]
    assert sorted(shown) == [f"{SLUG}/add-todo", f"{SLUG}/change-todo", f"{SLUG}/find-todo"], shown
    for user, method, ability, query, value, expected_status, expected in ABILITY_RUNS:
        body, content_type = (None, None) if value is None else json_body({"input": value})
        status, answer = send(
            base_url,
            method,
            f"{ABILITIES_PATH}/{SLUG}/{ability}/run",
            query.replace("[", "%5B").replace("]", "%5D"),
            body,
            content_type,
            None if user is None else users[user],
        )
        seen = answer["code"] if isinstance(expected, str) else answer
        assert (status, seen) == (expected_status, expected), (user, method, ability, query, value, status, answer)
    for method, route, query, value, expected_status in ROUTE_TWINS:
        body, content_type = (None, None) if value is None else json_body(value)
        status, answer = send(base_url, method, f"/{SLUG}/v1{route}", query, body, content_type, users["author"])
        assert status == expected_status, (method, route, value, status, answer)
    return {"calledFromPhp": len(ABILITY_CASES), "runsOverRest": len(ABILITY_RUNS)}


def exercise_wordpress(package: Path, files: dict[str, str], scratch: Path) -> dict[str, object]:
    lane = WordPressLane()
    try:
        base_url = lane.start(package, scratch)
        # A host without the PHP zip extension extracts with PclZip.
        installs = [install_package(lane, "pclzip", files)]
        remove_plugin(lane, was_active=False)
        installs.append(install_package(lane, "ziparchive", files))
        activation = lane.php("/opt/wordpresshx/activate-plugin.php", f"{SLUG}/{SLUG}.php", BOOTSTRAP)
        assert activation.get("error") is None and activation.get("outputBytes") == 0, activation
        assert activation.get("active") is True and activation.get("booted") is True, activation
        update_uri = check_update_request(lane)
        users = lane.php("/opt/wordpresshx/plugin-rest-wordpress.php", "users", BRIDGE)
        # WordPress roles: an author can edit_posts, a subscriber cannot.
        assert users["author"]["canEditPosts"] is True and users["subscriber"]["canEditPosts"] is False, users
        routes = lane.php("/opt/wordpresshx/plugin-rest-wordpress.php", "routes", BRIDGE)
        assert routes == EXPECTED_ROUTES, json.dumps(routes, indent=2)
        removal = lane.php("/opt/wordpresshx/plugin-rest-wordpress.php", "removal", BRIDGE)
        assert removal == EXPECTED_REMOVAL, removal
        hooks = lane.php("/opt/wordpresshx/plugin-rest-wordpress.php", "hooks", BRIDGE)
        assert hooks == EXPECTED_HOOKS, json.dumps(hooks, indent=2)
        observed = []
        for user, path, query, expected_status, expected_body in HTTP_CASES:
            credentials = None if user is None else users[user]
            status, content_type, body = request(base_url, path, query, credentials)
            assert (status, body) == (expected_status, expected_body), (user, path, query, status, body)
            assert content_type.startswith("application/json"), (path, content_type)
            observed.append({"user": user or "anonymous", "path": path + ("?" + query if query else ""), "status": status})
        key_order = json_key_order(base_url, "/typed-rest/v1/scored")
        assert key_order == SCORED_KEY_ORDER, key_order
        abilities = exercise_abilities(lane, base_url, users)
        writes = exercise_writes(base_url, users)
        queries = exercise_queries(base_url, users)
        # Deactivate and delete as the Plugins screen does; the routes go with the plugin.
        remove_plugin(lane, was_active=True)
        status, _, body = request(base_url, "/typed-rest/v1/greetings/ada-lovelace", "", None)
        assert (status, body) == (
            404,
            {"code": "rest_no_route", "message": "No route was found matching the URL and request method.", "data": {"status": 404}},
        ), (status, body)
        return {
            "wordpress": routes["wordpressVersion"],
            "installs": installs,
            "updateUri": update_uri,
            "declaredHooks": sorted(hooks["steps"]),
            "requests": observed,
            "abilities": abilities,
            "writes": writes,
            "queries": queries,
            "removal": "deactivated-deleted-routes-gone",
        }
    finally:
        lane.down()


def run(runtime_root: Path) -> dict[str, object]:
    helpers = load_production_helpers()
    runtime = helpers.Runtime(runtime_root, helpers.exact_environment())
    with tempfile.TemporaryDirectory(prefix="wordpresshx-rest-") as raw:
        parent = Path(raw)
        runtime.scaffold(["new", "plugin", SLUG, "--project", str(parent)])
        project = parent / SLUG
        (project / "src/typed/rest/Site.hx").write_text(SITE_SOURCE)
        (project / "src/typed/rest/Todos.hx").write_text(TODOS_SOURCE)
        plugin = project / "build/wordpress" / SLUG
        plugin.mkdir(parents=True)
        for name, data in HAND_ADDED.items():
            (plugin / name).write_bytes(data)
        unowned = refuse_unowned_package(runtime, project)
        runtime.command(project, "build")
        check_generated(plugin)
        files = check_package(project, plugin, parent)
        package_bytes = (project / PACKAGE).read_bytes()
        rejected = reject_tampered_routes(helpers, runtime, project)
        compile_refusal = reject_compile_drift(helpers, runtime, project)
        arity_refusals = reject_arity_drift(helpers, runtime, project)
        # Packaging the same project again gives the same bytes.
        runtime.command(project, "build")
        assert (project / PACKAGE).read_bytes() == package_bytes
        started = time.monotonic()
        wordpress = exercise_wordpress(project / PACKAGE, files, parent)
        return {
            "check": "wordpresshx-rest-route-v1",
            "package": {"path": PACKAGE.as_posix(), "files": len(files), "rebuild": "byte-identical", "unownedPackagePath": unowned},
            "rejectedTamperedPlans": rejected,
            "rejectedCompileRewrites": compile_refusal,
            "rejectedArityRewrites": arity_refusals,
            "wordpress": wordpress,
            "wordpressSeconds": round(time.monotonic() - started),
            "outcome": "passed",
        }


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-plugin-rest.py <compiled-runtime-root>")
    print(json.dumps(run(Path(sys.argv[1])), sort_keys=True, separators=(",", ":")))


if __name__ == "__main__":
    main()
