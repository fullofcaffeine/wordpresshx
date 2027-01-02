#!/usr/bin/env python3
"""A Haxe-only settings page, built by wphx and used in real WordPress 7.0.

The plugin source is Haxe only: a WordPress.plugin declaration with two
settings pages, each from a settings class (GreetingSettings: a text with the
default "Hello" and a checkbox checked by default; SignatureSettings: one
text), one typed sanitize method, the first page's intro (a server HXX
function in the markup package), and readers of the settings. A the_title
filter and a REST route handler take GreetingSettings after their WordPress
values, an init action takes only settings (both classes), and a dynamic
block, declared in WordPress.plugin with a name of its own, renders with a
markup function that takes its attributes record and then GreetingSettings. An admin_menu action takes
only its WordPress argument. The compiled wphx CLI given as the first
argument builds it; this script checks the generated registrations, page
method, sanitize callbacks (also for settings without a Haxe sanitize
method) and readers, refuses rewritten plans (including a render entry that
names another settings class, a block that the editor compile does not
register as the plan records it, an action argument turned into a settings
object, two settings classes swapped, and, in the private compile that also
types the plugin declaration, two fields swapped, a sanitize method dropped,
a changed default, and a text setting turned into a checkbox) and an intro
whose reflaxe.php signature differs from its stock one, installs the plugin on a fresh
checksum-pinned WordPress 7.0/MySQL site, and then drives the pages over HTTP
as an administrator and as a subscriber. The readers get the declared
defaults before any save, also get_option called by other code after init;
saving the defaults stores no row; a cleared text and an unticked
default-on box read back as saved. Saving the page changes what the route
answers, what the block renders on the public page, and the filtered title;
values of another PHP type stored directly read as the defaults, without a
TypeError. Two admin notices read the greeting settings: a text notice for
users who can manage options on the Dashboard, the Plugins screen and the
first settings page,
and a dismissible server HXX notice on every screen while the greeting is
shouted. Each shows in core's notice markup where it should,
not on another screen or to a subscriber without the capability, not when
its function returns an empty message, and with a hostile greeting escaped;
rewritten plans of their type, screens, capability and lane, and message
functions given another settings class, are refused.

The server HXX notice links to the greeting page, and the intro to the
signature page, with SettingsPage.url: admin_url() of
options-general.php?page=<slug>, which the generated PHP keeps only when it
passes the run-time rule of a typed link (ADR-012). An admin_url filter (a
must-use plugin) that returns a javascript: URL, a
protocol-relative URL, a URL that starts with a backslash, a URL with a byte
that esc_url deletes, %0a or a numeric character reference that would make
the link //other.test, a URL with a quote and a script, or null gives the
link an empty href; one that returns a mailto:, ?page=, http or https URL keeps it. With
WordPress served from /blog/ (the same files through a symbolic link, home
and siteurl set to http://wordpresshx.test/blog), the links start with
http://wordpresshx.test/blog/wp-admin/, and each opens its settings page.

Every expected value below is written by hand from WordPress 7.0 behavior:
add_options_page refuses the page to a user without the capability with
"Sorry, you are not allowed to access this page." (wp-admin/includes/menu.php);
options.php refuses a user without manage_options with "You need a higher
level of permission." and a bad nonce with "The link you followed has
expired." (check_admin_referer, wp_nonce_ays), trims and unslashes each
submitted value, passes it through sanitize_option, stores it with
update_option (a false value is stored as an empty string, true as "1"), and
redirects with settings-updated=true; update_option stores nothing when the
value equals what get_option returns, the registered default for an option
never saved; esc_attr and esc_html write & < > " '
as &amp; &lt; &gt; &quot; &#039;. wp_admin_notice() prints
wp_get_admin_notice()'s `<div id="<id>" class="notice notice-<type>[ is-dismissible]"><p>...</p></div>`
through wp_kses_post (wp-includes/functions.php), and WordPress fires
admin_notices on every screen of a site's admin, also a subscriber's
Dashboard and profile. The intro's HTML is written by hand from
the HXX source below: whitespace between tags is dropped, a value in an
attribute goes through esc_attr and a value in text through esc_html.
"""

from __future__ import annotations

import http.client
import json
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.parse
from contextlib import contextmanager
from importlib import import_module
from pathlib import Path

SCRIPT_DIRECTORY = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIRECTORY))
plugin_blocks = import_module("test-plugin-blocks")
error_probe = import_module("error_probe")

ROOT = Path(__file__).resolve().parents[2]
COMPOSE_FILE = ROOT / "docker/wordpress/compose.yml"
PLAYWRIGHT_IMAGE = "mcr.microsoft.com/playwright@sha256:6446946a1d9fd62d9ae501312a2d76a43ee688542b21622056a372959b65d63d"
NODE_MODULES = ROOT / "packages/gutenberg/build-tooling/node_modules"
SLUG = "greeting-settings"
PAGE = f"/wp-admin/options-general.php?page={SLUG}"
ADMIN = ("wordpresshx_admin", "wordpresshx-test-only")
SUBSCRIBER = ("wordpresshx_subscriber", "wordpresshx-subscriber-test-only")
HOSTILE = '"><script>alert(1)</script>'

SITE_SOURCE = """package greeting.settings;

import greeting.settings.markup.GreetingNotice;
import greeting.settings.markup.GreetingPage;
import wordpresshx.WordPress;

/** Haxe-owned plugin authority; identity and native PHP are derived. */
final class Site {
\tpublic static final definition = WordPress.plugin({
\t\thooks: [
\t\t\tHook.filter(Hooks.theTitle, Greeting.shoutTitle),
\t\t\tHook.action(Hooks.adminMenu, Greeting.noteMenu),
\t\t\tHook.action(Hooks.init, Greeting.noteSettings)
\t\t],
\t\troutes: [Rest.get("/greeting", Public, Greeting.current)],
\t\tnotices: [
\t\t\tAdminNotice.of(Greeting.greetingNotice, {capability: ManageOptions, screens: [Dashboard, Plugins, GreetingSettings]}),
\t\t\tAdminNotice.of(GreetingNotice.shouted, {type: Warning, dismissible: true})
\t\t],
\t\tsettings: [
\t\t\tSettingsPage.of(GreetingSettings, {title: "Greeting settings", sanitize: {text: Greeting.cleanText}, intro: GreetingPage.intro}),
\t\t\tSettingsPage.of(SignatureSettings, {title: "Greeting signature"})
\t\t]
\t});
}
"""

# The same declaration with the greeting block. The plan-tampering cases use
# SITE_SOURCE, which has no block, so that their builds skip the editor compile.
SITE_SOURCE_WITH_BLOCK = SITE_SOURCE.replace(
    "import greeting.settings.markup.GreetingPage;\n",
    "import greeting.settings.editor.GreetingCard;\nimport greeting.settings.markup.GreetingBlock;\nimport greeting.settings.markup.GreetingPage;\n",
).replace(
    "\t\t\tSettingsPage.of(SignatureSettings, {title: \"Greeting signature\"})\n\t\t]\n",
    "\t\t\tSettingsPage.of(SignatureSettings, {title: \"Greeting signature\"})\n\t\t],\n"
    "\t\tblocks: [\n"
    "\t\t\tBlocks.dynamicBlock(Visitor, {\n"
    '\t\t\t\tname: "greeting-settings/greeting",\n'
    '\t\t\t\ttitle: "Greeting",\n'
    "\t\t\t\tcategory: Widgets,\n"
    '\t\t\t\tdescription: "Greets a visitor with the greeting settings.",\n'
    '\t\t\t\ticon: "megaphone",\n'
    "\t\t\t\tsupports: {html: false},\n"
    "\t\t\t\tedit: GreetingCard.edit,\n"
    "\t\t\t\trender: GreetingBlock.render\n"
    "\t\t\t})\n"
    "\t\t]\n",
)
assert SITE_SOURCE_WITH_BLOCK.count("Blocks.dynamicBlock") == 1

# The greeting page's settings: a text with a non-empty default and a
# checkbox checked by default, so a save that clears or unticks them shows
# that a saved value, not the default, is read back. The checkbox has no
# sanitize method; the generated callback still checks its type.
GREETING_SETTINGS_SOURCE = """package greeting.settings;

/** Settings > Greeting settings: greeting_settings_text and greeting_settings_shout. */
@:structInit final class GreetingSettings {
\t@:label("Greeting text") public final text = "Hello";
\t@:label("Shout the greeting") public final shout = true;
}
"""

# The second page's one text setting, without a sanitize method.
SIGNATURE_SETTINGS_SOURCE = """package greeting.settings;

/** Settings > Greeting signature: greeting_settings_signature. */
@:structInit final class SignatureSettings {
\tpublic final signature = "";
}
"""

GREETING_SOURCE = """package greeting.settings;

typedef GreetingReply = {
\tfinal text:String;
\tfinal shout:Bool;
}

/** Typed sanitizer and readers of the greeting settings. */
final class Greeting {
\t/** Keeps at most the first 40 characters of the submitted text. */
\tpublic static function cleanText(value:String):String {
\t\treturn value.length > 40 ? value.substr(0, 40) : value;
\t}

\t/** WordPress passes the title; the adapter passes the greeting settings. */
\tpublic static function shoutTitle(title:String, settings:GreetingSettings):String {
\t\treturn settings.shout ? title + "!" : title;
\t}

\t/** The route has no path values; the adapter passes the greeting settings. */
\tpublic static function current(settings:GreetingSettings):GreetingReply {
\t\treturn {text: settings.text, shout: settings.shout};
\t}

\t/** admin_menu passes its context string; this action reads no setting. */
\tpublic static function noteMenu(context:String):Void {}

\t/** init passes nothing: an action that takes only settings, registered with accepted_args 0. */
\tpublic static function noteSettings(greeting:GreetingSettings, signature:SignatureSettings):Void {}

\t/** The admin notice that names the greeting, as text; an empty greeting shows no notice. */
\tpublic static function greetingNotice(settings:GreetingSettings):String {
\t\treturn settings.text == "" ? "" : "Visitors are greeted with: " + settings.text;
\t}
}
"""

# The page's intro: server HXX in the markup package, which takes the page's
# settings class and reads its fields.
GREETING_PAGE_SOURCE = """package greeting.settings.markup;

import greeting.settings.GreetingSettings;
import greeting.settings.SignatureSettings;
import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.WordPress.SettingsPage;

/** Server HXX that the greeting settings page prints above its form. */
final class GreetingPage {
\t/** The stored greeting as an attribute and as element text, whether it is shouted, and a link to the signature page. */
\tpublic static function intro(settings:GreetingSettings):ServerMarkup {
\t\treturn <section class="greeting-intro" data-greeting={settings.text}>
\t\t\t<p>Visitors see this greeting: <strong>{settings.text}</strong></p>
\t\t\t<if {settings.shout}><p>It is shouted.</p></if>
\t\t\t<p><a href={SettingsPage.url(SignatureSettings)}>Sign the greeting</a></p>
\t\t</section>;
\t}
}
"""
INTRO_LINE = 11

# The shouted greeting's admin notice: server HXX inline markup, or no notice while the greeting is not shouted.
GREETING_NOTICE_SOURCE = """package greeting.settings.markup;

import greeting.settings.GreetingSettings;
import wordpress.hx.hxx.Markup;
import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.WordPress.SettingsPage;

/** The admin notice that says the greeting is shouted, with a link to the page that changes it. */
final class GreetingNotice {
\tpublic static function shouted(settings:GreetingSettings):ServerMarkup {
\t\tif (!settings.shout) {
\t\t\treturn Markup.empty();
\t\t} else {
\t\t\treturn <span>The greeting <strong>{settings.text}</strong> is shouted. <a href={SettingsPage.url(GreetingSettings)}>Change the greeting</a></span>;
\t\t}
\t}
}
"""

# The greeting block's attributes, which its render function takes as one
# record. The class is not named Greeting, which the hooks use, so the block
# keeps its name with `name:`.
VISITOR_SOURCE = """package greeting.settings;

/** The visitor's name, kept in the block comment. */
@:structInit final class Visitor {
\tpublic final name = "visitor";
}
"""

CARD_SOURCE = """package greeting.settings.editor;

import greeting.settings.Visitor;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.PlainText;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The block's editor view; GreetingBlock.render draws the front end on the server. */
final class GreetingCard {
\tpublic static function edit(props:EditProps<Visitor>):BrowserNode {
\t\treturn <div {...BlockProps.edit({className: "greeting-block-editor"})}>
\t\t\t<PlainText
\t\t\t\tariaLabel="Visitor name"
\t\t\t\tclassName="greeting-block-editor__name"
\t\t\t\tonChange={next -> EditAttributes.set(props, selected -> selected.name, next)}
\t\t\t\tplaceholder="Visitor name"
\t\t\t\tvalue={props.attributes.name}
\t\t\t/>
\t\t</div>;
\t}
}
"""

GREETING_BLOCK_SOURCE = """package greeting.settings.markup;

import greeting.settings.GreetingSettings;
import greeting.settings.Visitor;
import wordpress.hx.hxx.ServerMarkup;

/** Server HXX for the greeting block: the stored greeting, the visitor's name, and "!" while it is shouted. */
final class GreetingBlock {
\tpublic static function render(visitor:Visitor, settings:GreetingSettings):ServerMarkup {
\t\treturn <p class="greeting-block" data-name={visitor.name}>{settings.text}, {visitor.name}<if {settings.shout}>!</if></p>;
\t}
}
"""
BLOCK = "greeting-settings/greeting"
BLOCK_CONTENT = '<!-- wp:greeting-settings/greeting {"name":"Ada"} /-->'

# An intro whose stock signature returns ServerMarkup but whose reflaxe.php
# compile returns String would print raw text; the reflaxe.php compile checks
# the planned intro again (WordPress.checkMarkupCallbacks).
INTRO_DRIFT = (
    "settings:GreetingSettings):ServerMarkup {",
    "settings:GreetingSettings):#if reflaxe_php_library String #else ServerMarkup #end {\n"
    "\t\treturn settings.text;\n\t}\n\n"
    "\tpublic static function unused(settings:GreetingSettings):ServerMarkup {",
)
INTRO_DRIFT_MESSAGE = (
    "WPHX7005: The plugin plan prints the intro of the settings page `greeting-settings` with "
    "`greeting.settings.markup.GreetingPage.intro(settings:greeting.settings.GreetingSettings):ServerMarkup`, but the "
    "markup package declares `greeting.settings.markup.GreetingPage.intro` as "
)

# The page method, written by hand: the capability check, the heading, the
# page's settings record built from each setting's value as its field shows
# it, the intro's markup printed as is (server HXX escaped it), and the native
# Settings API form.
EXPECTED_PAGE_METHOD = (
    "\tpublic static function render_greeting_settings(): void {\n"
    "\t\tif ( ! \\current_user_can( 'manage_options' ) ) {\n"
    "\t\t\treturn;\n"
    "\t\t}\n"
    "\t\techo '<div class=\"wrap\"><h1>' . \\esc_html( \\get_admin_page_title() ) . '</h1>';\n"
    "\t\t$settings = array(\n"
    "\t\t\t'text'  => self::setting_greeting_settings_text(),\n"
    "\t\t\t'shout' => self::setting_greeting_settings_shout(),\n"
    "\t\t);\n"
    "\t\t/* phpcs:ignore WordPress.Security.EscapeOutput.OutputNotEscaped -- server HXX escaped every value in this markup */\n"
    "\t\techo \\Greeting\\Settings\\Markup\\Hx_8_greeting_8_settings_6_markup_12_GreetingPage::intro( $settings );\n"
    "\t\techo '<form action=\"options.php\" method=\"post\">';\n"
    "\t\t\\settings_fields( 'greeting-settings' );\n"
    "\t\t\\do_settings_sections( 'greeting-settings' );\n"
    "\t\t\\submit_button();\n"
    "\t\techo '</form></div>';\n"
    "\t}\n"
)
GREETING_PAGE_PATH = "includes/markup/modules/8_greeting/8_settings/6_markup/12_GreetingPage/12_GreetingPage.php"
GREETING_BLOCK_PATH = "includes/markup/modules/8_greeting/8_settings/6_markup/13_GreetingBlock/13_GreetingBlock.php"

# The one rule that reads a setting back, with the setting's default passed to
# get_option as well as registered: a text reads a stored string, and the
# default for anything else; a checkbox checked by default reads false only
# for the ways WordPress stores an unchecked box (false, '', '0'). Every
# reader below calls these methods.
EXPECTED_SETTING_METHODS = (
    "\t/**\n"
    "\t * The stored value of greeting_settings_text as its field shows it: the stored string, or the default when it is missing or not a string.\n"
    "\t */\n"
    "\tprivate static function setting_greeting_settings_text(): string {\n"
    "\t\t$value = \\get_option( 'greeting_settings_text', 'Hello' );\n"
    "\t\treturn \\is_string( $value ) ? $value : 'Hello';\n"
    "\t}\n",
    "\t/**\n"
    "\t * The stored value of greeting_settings_shout as its field shows it: true for a checked box (true or '1'), false for an "
    "unchecked one (false, '' or '0'), and the default otherwise.\n"
    "\t */\n"
    "\tprivate static function setting_greeting_settings_shout(): bool {\n"
    "\t\t$value = \\get_option( 'greeting_settings_shout', true );\n"
    "\t\treturn false !== $value && '' !== $value && '0' !== $value;\n"
    "\t}\n",
)

# Every setting is registered with the adapter's sanitize callback, also the
# two without a Haxe sanitize method, which store a value of their type as it
# is and keep the stored value for any other.
EXPECTED_SANITIZE_REGISTRATIONS = (
    "'sanitize_callback' => array( self::class, 'sanitize_greeting_settings_text' ),",
    "'sanitize_callback' => array( self::class, 'sanitize_greeting_settings_shout' ),",
    "'sanitize_callback' => array( self::class, 'sanitize_greeting_settings_signature' ),",
)
EXPECTED_PLAIN_SANITIZE = (
    "\tpublic static function sanitize_greeting_settings_signature($value = null): string {\n"
    "\t\tif ( \\is_string( $value ) ) {\n"
    "\t\t\treturn $value;\n"
    "\t\t}\n"
    "\t\tif ( \\function_exists( 'add_settings_error' ) ) {\n"
    "\t\t\t\\add_settings_error(\n"
    "\t\t\t\t'greeting_settings_signature',\n"
    "\t\t\t\t'greeting_settings_signature',\n"
    "\t\t\t\t\\esc_html(\n"
    "\t\t\t\t\t\\sprintf(\n"
    "\t\t\t\t\t\t/* translators: %1$s: the label of a settings field */\n"
    "\t\t\t\t\t\t\\__( '%1$s: the submitted value is not text; the saved value was kept.', 'greeting-settings' ),\n"
    "\t\t\t\t\t\t\\__( 'Signature', 'greeting-settings' )\n"
    "\t\t\t\t\t)\n"
    "\t\t\t\t)\n"
    "\t\t\t);\n"
    "\t\t}\n"
    "\t\treturn self::setting_greeting_settings_signature();\n"
    "\t}\n"
)

# The readers, written by hand. The filter takes only the title from WordPress
# and the route reads nothing from the request; each gets a GreetingSettings
# object built from the setting methods, and the init action also a
# SignatureSettings object. The private runtime's class prefix is
# derived from the project, so their calls are matched up to it.
SETTINGS_OBJECT = "\\greeting\\settings\\GreetingSettings( self::setting_greeting_settings_text(), self::setting_greeting_settings_shout() )"
EXPECTED_READER_LINES = (
    "\tpublic static function shoutTitle($title = null) {\n"
    "\t\tif ( \\is_string( $title ) ) {\n"
    "\t\t\treturn (string) \\",
    "\\greeting\\settings\\Greeting::shoutTitle( $title, new \\",
    SETTINGS_OBJECT + " );\n",
    "\tpublic static function current(\\WP_REST_Request $request) {\n"
    "\t\tunset( $request );\n"
    "\t\t$record = (array) \\",
    "\\greeting\\settings\\Greeting::current( new \\",
    "\\greeting\\settings\\SignatureSettings( self::setting_greeting_settings_signature() ) );\n",
)
EXPECTED_RENDER_METHOD = (
    "\tpublic static function renderGreeting($block_attributes = null): string {\n"
    "\t\tif ( \\is_array( $block_attributes ) ) {\n"
    "\t\t\t$name = $block_attributes['name'] ?? 'visitor';\n"
    "\t\t\tif ( \\is_string( $name ) ) {\n"
    "\t\t\t\treturn self::block_wrapper( \\Greeting\\Settings\\Markup\\Hx_8_greeting_8_settings_6_markup_13_GreetingBlock::render( array(\n"
    "\t\t\t\t\t'name' => $name,\n"
    "\t\t\t\t), array(\n"
    "\t\t\t\t\t'text'  => self::setting_greeting_settings_text(),\n"
    "\t\t\t\t\t'shout' => self::setting_greeting_settings_shout(),\n"
    "\t\t\t\t) ), 'greeting-settings/greeting' );\n"
    "\t\t\t}\n"
    "\t\t}\n"
    "\t\t\\_doing_it_wrong( 'Greeting\\\\Settings\\\\PrivateBridge::renderGreeting', 'Greeting Settings (greeting-settings): block "
    "greeting-settings/greeting received attributes that do not match (string $name); it rendered nothing.', '0.0.0' );\n"
    "\t\treturn '';\n"
    "\t}\n"
)

# Hand-written native registrations: the filter with accepted_args 1 (only the
# title; its settings object is not a hook argument), the admin_menu action
# with its context, the init action that takes only settings with
# accepted_args 0, then the pages on admin_menu, the settings on init (as core
# registers its own), and the sections and fields on admin_init, each with no
# arguments, then the route and the block.
EXPECTED_REGISTRATIONS = (
    "<?php\n\n"
    "declare(strict_types=1);\n\n"
    "if ( ! defined( 'ABSPATH' ) ) {\n\treturn;\n}\n"
    "\\add_filter( 'the_title', array( \\Greeting\\Settings\\PrivateBridge::class, 'shoutTitle' ), 10, 1 );\n"
    "\\add_action( 'admin_menu', array( \\Greeting\\Settings\\PrivateBridge::class, 'noteMenu' ), 10, 1 );\n"
    "\\add_action( 'init', array( \\Greeting\\Settings\\PrivateBridge::class, 'noteSettings' ), 10, 0 );\n"
    "\\add_action( 'admin_menu', array( \\Greeting\\Settings\\PrivateBridge::class, 'register_settings_pages' ), 10, 0 );\n"
    "\\add_action( 'init', array( \\Greeting\\Settings\\PrivateBridge::class, 'register_settings' ), 10, 0 );\n"
    "\\add_action( 'admin_init', array( \\Greeting\\Settings\\PrivateBridge::class, 'register_settings_fields' ), 10, 0 );\n"
    "\\add_action( 'admin_notices', array( \\Greeting\\Settings\\PrivateBridge::class, 'notice_greeting_notice' ), 10, 0 );\n"
    "\\add_action( 'admin_notices', array( \\Greeting\\Settings\\PrivateBridge::class, 'notice_shouted' ), 10, 0 );\n"
    "\\add_action( 'rest_api_init', array( \\Greeting\\Settings\\PrivateBridge::class, 'registerRestRoutes' ), 10, 0 );\n"
    "\\add_action( 'init', array( \\Greeting\\Settings\\PrivateBridge::class, 'registerBlocks' ), 10, 0 );\n"
)

EXPECTED_ADAPTER_METHODS = [
    "shoutTitle(string):string",
    "noteMenu(string):void",
    "noteSettings():void",
    "current(WP_REST_Request):WP_REST_Response|WP_Error",
    "register_settings_pages():void",
    "register_settings():void",
    "register_settings_fields():void",
    "render_greeting_settings():void",
    "field_greeting_settings_text():void",
    "sanitize_greeting_settings_text(string):string",
    "field_greeting_settings_shout():void",
    "sanitize_greeting_settings_shout(bool):bool",
    "render_greeting_settings_signature():void",
    "field_greeting_settings_signature():void",
    "sanitize_greeting_settings_signature(string):string",
    "notice_greeting_notice():void",
    "notice_shouted():void",
]

# The two notice methods, written by hand: the text notice checks its capability and its three
# screens before it calls the Haxe function, and escapes the text; the server HXX notice shows
# on every screen to every user and passes the markup on. wp_admin_notice() writes the notice.
EXPECTED_NOTICE_METHODS = (
    "\tpublic static function notice_greeting_notice(): void {\n"
    "\t\tif ( ! \\current_user_can( 'manage_options' ) ) {\n"
    "\t\t\treturn;\n"
    "\t\t}\n"
    "\t\t$screen = \\function_exists( 'get_current_screen' ) ? \\get_current_screen() : null;\n"
    "\t\tif ( null === $screen || ( 'dashboard' !== $screen->id && 'plugins' !== $screen->id && 'settings_page_greeting-settings' !== "
    "$screen->id ) ) {\n"
    "\t\t\treturn;\n"
    "\t\t}\n"
    "\t\t$message = (string) \\",
    "\\greeting\\settings\\Greeting::greetingNotice( new \\",
    SETTINGS_OBJECT + " );\n",
    "\t\tif ( '' === $message ) {\n"
    "\t\t\treturn;\n"
    "\t\t}\n"
    "\t\t\\wp_admin_notice( \\esc_html( $message ), array(\n"
    "\t\t\t'type'        => 'info',\n"
    "\t\t\t'dismissible' => false,\n"
    "\t\t\t'id'          => 'greeting-settings-greeting-notice',\n"
    "\t\t) );\n"
    "\t}\n",
    "\tpublic static function notice_shouted(): void {\n"
    "\t\t$message = \\Greeting\\Settings\\Markup\\Hx_8_greeting_8_settings_6_markup_14_GreetingNotice::shouted( array(\n"
    "\t\t\t'text'  => self::setting_greeting_settings_text(),\n"
    "\t\t\t'shout' => self::setting_greeting_settings_shout(),\n"
    "\t\t) );\n"
    "\t\tif ( '' === $message ) {\n"
    "\t\t\treturn;\n"
    "\t\t}\n"
    "\t\t\\wp_admin_notice( $message, array(\n"
    "\t\t\t'type'        => 'warning',\n"
    "\t\t\t'dismissible' => true,\n"
    "\t\t\t'id'          => 'greeting-settings-shouted',\n"
    "\t\t) );\n"
    "\t}\n",
)

# The SDK-written plan's record of the block: its render function's settings
# (`methodName` and `settings` are adjacent in the plan's sorted keys, which
# no hook callback has with "render"), its name, its attributes record's
# field, and its attributes class.
RENDER_SETTINGS = '"methodName":"render","settings":[{"className":"greeting.settings.GreetingSettings","name":"settings"}]'
BLOCK_NAME_ENTRY = '"name":"greeting-settings/greeting"'
BLOCK_FIELDS = '"fields":[{"name":"name","type":"String"}]'
BLOCK_ATTRIBUTES = '"attributes":"greeting.settings.Visitor"'
GREETING_CLASS = '{"className":"greeting.settings.GreetingSettings","name":"settings"}'

TAMPER_MACRO = """package greeting.settings;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr.Field;
import sys.io.File;
#end

/** Test-only project macro that rewrites the SDK plugin plan after the SDK wrote it. */
final class Tamper {
\t#if macro
\tpublic static function install(from:String, to:String):Array<Field> {
\t\tContext.onGenerate(_ -> {
\t\t\tfinal path = Context.definedValue("wordpress-hx-plan-output");
\t\t\t// The editor compile types Site too, and writes no plan.
\t\t\tif (path == null) {
\t\t\t\treturn;
\t\t\t}
\t\t\tfinal plan = File.getContent(path);
\t\t\tif (plan.indexOf(from) < 0) {
\t\t\t\tContext.error("tamper target is missing from the plan", Context.currentPos());
\t\t\t}
\t\t\tFile.saveContent(path, StringTools.replace(plan, from, to));
\t\t});
\t\treturn Context.getBuildFields();
\t}

\t/** Swap each text of `pairs` with the one after it. */
\tpublic static function swap(pairs:Array<String>):Array<Field> {
\t\tContext.onGenerate(_ -> {
\t\t\tfinal path = Context.definedValue("wordpress-hx-plan-output");
\t\t\t// The editor compile types Site too, and writes no plan.
\t\t\tif (path == null) {
\t\t\t\treturn;
\t\t\t}
\t\t\tvar plan = File.getContent(path);
\t\t\tvar index = 0;
\t\t\twhile (index < pairs.length) {
\t\t\t\tif (plan.indexOf(pairs[index]) < 0 || plan.indexOf(pairs[index + 1]) < 0) {
\t\t\t\t\tContext.error("tamper target is missing from the plan", Context.currentPos());
\t\t\t\t}
\t\t\t\tplan = plan.split(pairs[index]).join("\\u0001").split(pairs[index + 1]).join(pairs[index]).split("\\u0001").join(pairs[index + 1]);
\t\t\t\tindex += 2;
\t\t\t}
\t\t\tFile.saveContent(path, plan);
\t\t});
\t\treturn Context.getBuildFields();
\t}

\t/** Replace each match of a regular expression, for a target whose source position the plan records. */
\tpublic static function pattern(expression:String, to:String):Array<Field> {
\t\tContext.onGenerate(_ -> {
\t\t\tfinal path = Context.definedValue("wordpress-hx-plan-output");
\t\t\t// The editor compile types Site too, and writes no plan.
\t\t\tif (path == null) {
\t\t\t\treturn;
\t\t\t}
\t\t\tfinal plan = File.getContent(path);
\t\t\tfinal rewritten = new EReg(expression, "g").replace(plan, to);
\t\t\tif (rewritten == plan) {
\t\t\t\tContext.error("tamper target is missing from the plan", Context.currentPos());
\t\t\t}
\t\t\tFile.saveContent(path, rewritten);
\t\t});
\t\treturn Context.getBuildFields();
\t}
\t#end
}
"""


def install(original: str, replacement: str) -> str:
    """The tamper call that replaces each `original` in the plan with `replacement`."""
    return f"greeting.settings.Tamper.install('{original}', '{replacement}')"


def swap(*texts: str) -> str:
    """The tamper call that swaps each pair of texts in the plan."""
    return "greeting.settings.Tamper.swap([" + ", ".join(f"'{text}'" for text in texts) + "])"


def pattern(expression: str, replacement: str) -> str:
    """The tamper call that replaces each match of a regular expression (backslashes doubled for the Haxe string)."""
    return f"greeting.settings.Tamper.pattern('{expression.replace(chr(92), chr(92) * 2)}', '{replacement}')"

# (text in the SDK-written plan, replacement, expected WPHX3301 message). A
# project macro can rewrite the plan after Haxe typing succeeded; the plan
# reader must refuse each rewrite before any PHP is emitted.
PLAN_TAMPERING = (
    ('"capability":"manage_options"', '"capability":"read"', "plugin settings page capability is not a reviewed WordPress capability"),
    (
        '"slug":"greeting-settings-signature"',
        '"slug":"greeting-settings-other"',
        "plugin settings page slug greeting-settings-other is not the one its position and settings class give it",
    ),
    (
        '"name":"greeting_settings_text"',
        '"name":"blogname"',
        "plugin setting name must be a lowercase option name that starts with the plugin slug",
    ),
    # An option that the field does not give, unless @:option named it.
    (
        '"name":"greeting_settings_text","namedOption":false',
        '"name":"greeting_settings_greeting","namedOption":false',
        "plugin setting greeting_settings_greeting is not the option its field text gives",
    ),
    ('"field":"text"', '"field":"Text"', "plugin setting field Text is not a unique camelCase name of letters"),
    (
        '"menuTitle":"Greeting settings"',
        '"menuTitle":"Greeting & more"',
        "plugin settings page menu title must be its title, and titles must differ",
    ),
    (
        '"name":"greeting_settings_shout","namedOption":false',
        '"name":"greeting_settings_text","namedOption":true',
        "plugin setting name is duplicated",
    ),
    (
        '"name":"greeting_settings_text"',
        '"name":"greeting_settings_' + "x" * 175 + '"',
        "plugin setting name must be a lowercase option name that starts with the plugin slug",
    ),
    (
        '"label":"Greeting text"',
        '"label":"<b>Greeting</b>"',
        "plugin settings setting label is outside the plain-text alphabet WordPress prints as HTML",
    ),
    # A text default is printable ASCII, also in a rewritten plan (the JSON escape \n is a line break;
    # its backslash is doubled once for the Haxe string the tamper macro receives).
    (
        '"kind":{"default":"Hello","type":"text"}',
        '"kind":{"default":"Hel\\\\nlo","type":"text"}',
        "plugin setting default must use printable ASCII in the current profile",
    ),
    # WordPress keeps the roles in <table prefix>user_roles; on a site whose table
    # prefix is greeting_settings_, saving this setting would overwrite them.
    (
        '"name":"greeting_settings_text","namedOption":false',
        '"name":"greeting_settings_user_roles","namedOption":true',
        "plugin setting name greeting_settings_user_roles is an option WordPress itself uses",
    ),
    # The default's type is the kind's: a checkbox default is a boolean.
    ('"kind":{"default":true,"type":"checkbox"}', '"kind":{"default":"yes","type":"checkbox"}', "plugin compiler plan default must be a boolean"),
    # One page per settings class.
    (
        '"className":"greeting.settings.SignatureSettings"',
        '"className":"greeting.settings.GreetingSettings"',
        "plugin settings page class greeting.settings.GreetingSettings is not a unique Haxe type path",
    ),
    (
        '"methodName":"intro","parameters":[],"returnType":"ServerMarkup","settings":[' + GREETING_CLASS + "]",
        '"methodName":"intro","parameters":[],"returnType":"ServerMarkup","settings":[]',
        "plugin settings page intro greeting.settings.markup.GreetingPage.intro must return ServerMarkup and take exactly "
        "the page's settings class",
    ),
    (
        '"className":"greeting.settings.markup.GreetingPage"',
        '"className":"greeting.settings.Greeting"',
        "plugin hook callback greeting.settings.Greeting.intro must return ServerMarkup exactly when it is in the markup package",
    ),
    (
        '"methodName":"cleanText","parameters":[{"name":"value","type":"String"}],"returnType":"String"',
        '"methodName":"cleanText","parameters":[{"name":"value","type":"String"}],"returnType":"Bool"',
        "plugin setting sanitize callback greeting.settings.Greeting.cleanText must accept and return the setting type",
    ),
    # Settings parameters: each names a settings class of the plugin, once.
    (
        '"methodName":"shoutTitle","parameters":[{"name":"title","type":"String"}],"returnType":"String","settings":['
        '{"className":"greeting.settings.GreetingSettings"',
        '"methodName":"shoutTitle","parameters":[{"name":"title","type":"String"}],"returnType":"String","settings":['
        '{"className":"greeting.settings.LoudSettings"',
        "plugin hook callback greeting.settings.Greeting.shoutTitle parameter settings takes greeting.settings.LoudSettings, "
        "which is not a settings class of the plugin",
    ),
    (
        '{"name":"shout","type":"Bool"}],"settings":[' + GREETING_CLASS + "]",
        '{"name":"shout","type":"Bool"}],"settings":[' + GREETING_CLASS + "," + GREETING_CLASS.replace('"settings"', '"again"') + "]",
        "plugin route handler greeting.settings.Greeting.current takes the settings class greeting.settings.GreetingSettings twice",
    ),
    # Admin notices: a closed type, screens of WordPress or of the plugin's settings pages, a capability
    # that some users have, and a text function that stays out of the markup package's ServerMarkup.
    ('"type":"warning"', '"type":"critical"', "plugin admin notice type must be success, info, warning or error"),
    (
        '"screens":["dashboard","plugins","settings_page_greeting-settings"]',
        '"screens":["dashboard","plugins","options-general"]',
        "plugin admin notice greeting.settings.Greeting.greetingNotice screen options-general is not the Dashboard, the Plugins "
        "screen or a settings page of the plugin",
    ),
    (
        '"capability":"manage_options","dismissible":false',
        '"capability":"exist","dismissible":false',
        "plugin admin notice greeting.settings.Greeting.greetingNotice capability exist is not one that some users have and that "
        "WordPress checks without an object",
    ),
    (
        '"methodName":"greetingNotice","parameters":[],"returnType":"String"',
        '"methodName":"greetingNotice","parameters":[],"returnType":"ServerMarkup"',
        "plugin hook callback greeting.settings.Greeting.greetingNotice must return ServerMarkup exactly when it is in the markup "
        "package",
    ),
)

SWAP_TEXT_AND_SHOUT = swap('"field":"text"', '"field":"shout"', '"name":"greeting_settings_text"', '"name":"greeting_settings_shout"')
POINT_AT_GREETING = install('"sourcePath":"src/greeting/settings/Site.hx"', '"sourcePath":"src/greeting/settings/Greeting.hx"')

# (tamper calls, expected WPHX3301 message): rewrites of where the plan says the
# plugin is declared. The plan check compiles the configured entry point, never
# the plan's path, and the reader requires the plan to name that file.
SOURCE_PATH_TAMPERING = (
    ((POINT_AT_GREETING,), "plugin source path is not the configured entry point"),
    # Two fields swapped as well, which only the plan check would see.
    ((SWAP_TEXT_AND_SHOUT, POINT_AT_GREETING), "plugin source path is not the configured entry point"),
)

# Rewrites of the block entry. The first fails in the plan reader; the others
# pass it and fail where wphx compares the plan with what the editor compile
# registered (PluginEditorBuild.readBlocks).
RENDER_TAMPERING = (
    (
        RENDER_SETTINGS,
        RENDER_SETTINGS.replace("GreetingSettings", "LoudSettings"),
        "plugin block greeting-settings/greeting render function parameter settings takes greeting.settings.LoudSettings, "
        "which is not a settings class of the plugin",
    ),
    (
        BLOCK_NAME_ENTRY,
        '"name":"greeting-settings/other"',
        "the plugin plan records the blocks greeting-settings/other dynamic greeting.settings.Visitor, but the editor "
        "compile registered greeting-settings/greeting dynamic greeting.settings.Visitor",
    ),
    (
        BLOCK_ATTRIBUTES,
        '"attributes":"greeting.settings.Greeting"',
        "the plugin plan records the blocks greeting-settings/greeting dynamic greeting.settings.Greeting, but the editor "
        "compile registered greeting-settings/greeting dynamic greeting.settings.Visitor",
    ),
    # The render adapter fills each field of the record from block.json's attribute of that name and type.
    (
        BLOCK_FIELDS,
        BLOCK_FIELDS.replace("String", "Int"),
        "the dynamic block greeting-settings/greeting differs between the plugin plan and the editor compile: the "
        "attributes record field name:Int is not a block.json attribute of that type",
    ),
)


TEXT_FIELD = '\t@:label("Greeting text") public final text'
SIGNATURE_FIELD = "\tpublic final signature"
GREETING_PAGE_ENTRY = "\t\t\tSettingsPage.of(GreetingSettings"


def source_line(source: str, text: str) -> int:
    """The line of the authored source where `text` starts."""
    assert source.count(text) == 1, text
    return source[: source.index(text)].count("\n") + 1


# (text in the SDK-written plan, replacement, diagnostic code, error position,
# start of the message). Each rewrite passes the plan reader, so a compile that
# sees the real methods refuses it at the method and publishes nothing. The
# code is the check's own (wordpresshx._internal.PluginErrors) where it has one,
# else the failing compile's.
COMPILE_TAMPERING = (
    # A rewritten render entry that names another settings class of the plugin:
    # the reflaxe.php compile checks the whole signature.
    (
        install(RENDER_SETTINGS, RENDER_SETTINGS.replace("GreetingSettings", "SignatureSettings")),
        "WPHX7005",
        f"src/greeting/settings/markup/GreetingBlock.hx:{source_line(GREETING_BLOCK_SOURCE, '\tpublic static function render(')}:",
        "WPHX7005: The plugin plan renders the block `greeting-settings/greeting` with "
        "`greeting.settings.markup.GreetingBlock.render(visitor:greeting.settings.Visitor, "
        "settings:greeting.settings.SignatureSettings):ServerMarkup`, but the markup package declares "
        "`greeting.settings.markup.GreetingBlock.render` as ",
    ),
    # admin_menu's WordPress argument turned into a settings object: the plan
    # reader sees an action that takes only settings. The private compile checks
    # the planned signature against the real method.
    (
        install(
            '"methodName":"noteMenu","parameters":[{"name":"context","type":"String"}],"returnType":"Void","settings":[]',
            '"methodName":"noteMenu","parameters":[],"returnType":"Void","settings":[{"className":"greeting.settings.GreetingSettings",'
            '"name":"context"}]',
        ),
        "WPHX7005",
        f"src/greeting/settings/Greeting.hx:{source_line(GREETING_SOURCE, '\tpublic static function noteMenu(')}:",
        "WPHX7005: The plugin plan calls `greeting.settings.Greeting.noteMenu(context:greeting.settings.GreetingSettings)`, "
        "but the source declares `greeting.settings.Greeting.noteMenu` as `(context:String) -> Void`. Fix: ",
    ),
    # The two settings classes of noteSettings swapped: both belong to the plugin.
    (
        install(
            '"settings":[{"className":"greeting.settings.GreetingSettings","name":"greeting"},'
            '{"className":"greeting.settings.SignatureSettings","name":"signature"}]',
            '"settings":[{"className":"greeting.settings.SignatureSettings","name":"greeting"},'
            '{"className":"greeting.settings.GreetingSettings","name":"signature"}]',
        ),
        "WPHX7005",
        f"src/greeting/settings/Greeting.hx:{source_line(GREETING_SOURCE, '\tpublic static function noteSettings(')}:",
        "WPHX7005: The plugin plan calls `greeting.settings.Greeting.noteSettings(greeting:greeting.settings.SignatureSettings, "
        "signature:greeting.settings.GreetingSettings)`, but the source declares `greeting.settings.Greeting.noteSettings` as "
        "`(greeting:greeting.settings.GreetingSettings, signature:greeting.settings.SignatureSettings) -> Void`. Fix: ",
    ),
    # The private compile also types the plugin declaration and compares the
    # plan's settings with it: the adapter builds settings objects from the
    # plan's fields in order, registers its defaults, and calls its sanitize
    # methods. Two fields swapped, with their options:
    (
        SWAP_TEXT_AND_SHOUT,
        "WPHX7005",
        f"src/greeting/settings/GreetingSettings.hx:{source_line(GREETING_SETTINGS_SOURCE, TEXT_FIELD)}:",
        'WPHX7005: The plugin plan has the field name of `GreetingSettings.text` as `"shout"`, but the class declares `"text"`',
    ),
    # The text's sanitize method dropped. The @:build line moves Site.hx down one line.
    (
        pattern(r'"sanitize":\{"className":"greeting\.settings\.Greeting",[^\]]*\][^\]]*\][^}]*\}', '"sanitize":null'),
        "WPHX7005",
        f"src/greeting/settings/Site.hx:{source_line(SITE_SOURCE, GREETING_PAGE_ENTRY) + 1}:",
        "WPHX7005: The plugin plan has no sanitize method for `GreetingSettings.text`, but the source declares "
        "`greeting.settings.Greeting.cleanText`",
    ),
    # A changed default.
    (
        install('"kind":{"default":"Hello","type":"text"}', '"kind":{"default":"Howdy","type":"text"}'),
        "WPHX7005",
        f"src/greeting/settings/GreetingSettings.hx:{source_line(GREETING_SETTINGS_SOURCE, TEXT_FIELD)}:",
        'WPHX7005: The plugin plan has the default of `GreetingSettings.text` as `"Howdy"`, but the class declares `"Hello"`',
    ),
    # A text setting without a sanitize method turned into a checkbox.
    (
        install('"field":"signature","kind":{"default":"","type":"text"}', '"field":"signature","kind":{"default":false,"type":"checkbox"}'),
        "WPHX7005",
        f"src/greeting/settings/SignatureSettings.hx:{source_line(SIGNATURE_SETTINGS_SOURCE, SIGNATURE_FIELD)}:",
        'WPHX7005: The plugin plan has the default of `SignatureSettings.signature` as `false`, but the class declares `""`',
    ),
    # A notice's message function given another settings class of the plugin: the private compile
    # checks the text function, and the reflaxe.php compile the server HXX one.
    (
        install(
            '"methodName":"greetingNotice","parameters":[],"returnType":"String","settings":[' + GREETING_CLASS + "]",
            '"methodName":"greetingNotice","parameters":[],"returnType":"String","settings":['
            + GREETING_CLASS.replace("GreetingSettings", "SignatureSettings") + "]",
        ),
        "WPHX7005",
        f"src/greeting/settings/Greeting.hx:{source_line(GREETING_SOURCE, '\tpublic static function greetingNotice(')}:",
        "WPHX7005: The plugin plan calls `greeting.settings.Greeting.greetingNotice(settings:greeting.settings.SignatureSettings)`, "
        "but the source declares `greeting.settings.Greeting.greetingNotice` as `(settings:greeting.settings.GreetingSettings) -> "
        "String`. Fix: ",
    ),
    (
        install(
            '"methodName":"shouted","parameters":[],"returnType":"ServerMarkup","settings":[' + GREETING_CLASS + "]",
            '"methodName":"shouted","parameters":[],"returnType":"ServerMarkup","settings":['
            + GREETING_CLASS.replace("GreetingSettings", "SignatureSettings") + "]",
        ),
        "WPHX7005",
        f"src/greeting/settings/markup/GreetingNotice.hx:{source_line(GREETING_NOTICE_SOURCE, '\tpublic static function shouted(')}:",
        "WPHX7005: The plugin plan shows the admin notice whose message is "
        "`greeting.settings.markup.GreetingNotice.shouted(settings:greeting.settings.SignatureSettings):ServerMarkup`, but the "
        "markup package declares `greeting.settings.markup.GreetingNotice.shouted` as ",
    ),
)

SAVED_NOTICE = "<p><strong>Settings saved.</strong></p>"
TEXT_ERROR = "<p><strong>Greeting text: the submitted value is not text; the saved value was kept.</strong></p>"
SIGNATURE_PAGE = f"/wp-admin/options-general.php?page={SLUG}-signature"
SIGNATURE_ERROR = "<p><strong>Signature: the submitted value is not text; the saved value was kept.</strong></p>"


# The site's admin URL, which admin_url() starts every link of SettingsPage.url with.
ADMIN_URL = "http://wordpresshx.test/wp-admin/"


def intro(text: str, shouted: bool, admin: str = ADMIN_URL) -> str:
    """The intro's HTML; `text` is already escaped, as esc_attr and esc_html write it.

    The link is admin_url() of the signature page's path, options-general.php?page=<its slug>, after esc_url.
    """
    return (
        f'<section class="greeting-intro" data-greeting="{text}"><p>Visitors see this greeting: <strong>{text}</strong></p>'
        + ("<p>It is shouted.</p>" if shouted else "")
        + f'<p><a href="{admin}options-general.php?page={SLUG}-signature">Sign the greeting</a></p>'
        + "</section>"
    )


def block(text: str, shouted: bool) -> str:
    """The greeting block's HTML for the visitor Ada; `text` is already escaped, as server HXX writes it.

    The root's class is merged with the generated class, as get_block_wrapper_attributes() merges a
    render.php's own class for a block that sets no other supports.
    """
    return f'<p class="greeting-block wp-block-greeting-settings-greeting" data-name="Ada">{text}, Ada' + ("!" if shouted else "") + "</p>"


DASHBOARD = "/wp-admin/"
PLUGINS = "/wp-admin/plugins.php"
PROFILE = "/wp-admin/profile.php"
GREETING_NOTICE_ID = 'id="greeting-settings-greeting-notice"'
SHOUTED_NOTICE_ID = 'id="greeting-settings-shouted"'


def greeting_notice(text: str) -> str:
    """The text notice as WordPress 7.0 prints it; `text` is already escaped, as esc_html writes it.

    wp_get_admin_notice() writes `<div id="<id>" class="notice notice-<type>"><p><message></p></div>`, and
    wp_admin_notice() prints that through wp_kses_post, which keeps the id, the classes and the paragraph.
    """
    return f'<div {GREETING_NOTICE_ID} class="notice notice-info"><p>Visitors are greeted with: {text}</p></div>'


def shouted_notice(text: str, link: str = f"{ADMIN_URL}options-general.php?page={SLUG}") -> str:
    """The server HXX notice as WordPress 7.0 prints it: dismissible, so its class ends in `is-dismissible`.

    The message is the HXX source's markup with whitespace between tags dropped; `text` is already escaped,
    as server HXX writes a value in text. wp_kses_post keeps the span, the strong element and the link,
    whose `link` is admin_url() of the greeting page's path after esc_url.
    """
    return (
        f'<div {SHOUTED_NOTICE_ID} class="notice notice-warning is-dismissible"><p><span>The greeting <strong>{text}</strong> '
        f'is shouted. <a href="{link}">Change the greeting</a></span></p></div>'
    )


def text_field(value: str) -> str:
    """The text field row, with the value already escaped."""
    return (
        '<tr><th scope="row"><label for="greeting_settings_text">Greeting text</label></th><td>'
        f'<input type="text" id="greeting_settings_text" name="greeting_settings_text" value="{value}" class="regular-text">'
        "</td></tr>"
    )


def checkbox_field(checked: bool) -> str:
    return (
        '<tr><th scope="row"><label for="greeting_settings_shout">Shout the greeting</label></th><td>'
        '<input type="checkbox" id="greeting_settings_shout" name="greeting_settings_shout" value="1"'
        + (" checked" if checked else "")
        + "></td></tr>"
    )


def run(arguments: list[str], **options) -> subprocess.CompletedProcess[str]:
    return subprocess.run(arguments, text=True, capture_output=True, check=True, **options)


def build_plugin(runtime_root: Path, parent: Path) -> Path:
    cli = ["node", str(runtime_root.resolve() / "index.js")]
    run([*cli, "new", "plugin", SLUG, "--project", str(parent), "--json"])
    project = parent / SLUG
    source_root = project / "src/greeting/settings"
    (source_root / "Site.hx").write_text(SITE_SOURCE_WITH_BLOCK, encoding="utf-8")
    (source_root / "Visitor.hx").write_text(VISITOR_SOURCE, encoding="utf-8")
    (source_root / "Greeting.hx").write_text(GREETING_SOURCE, encoding="utf-8")
    (source_root / "GreetingSettings.hx").write_text(GREETING_SETTINGS_SOURCE, encoding="utf-8")
    (source_root / "SignatureSettings.hx").write_text(SIGNATURE_SETTINGS_SOURCE, encoding="utf-8")
    # wphx new plugin already wrote markup/import.hx and editor/import.hx.
    (source_root / "markup").mkdir(exist_ok=True)
    (source_root / "markup/GreetingPage.hx").write_text(GREETING_PAGE_SOURCE, encoding="utf-8")
    (source_root / "markup/GreetingBlock.hx").write_text(GREETING_BLOCK_SOURCE, encoding="utf-8")
    (source_root / "markup/GreetingNotice.hx").write_text(GREETING_NOTICE_SOURCE, encoding="utf-8")
    (source_root / "editor").mkdir(exist_ok=True)
    (source_root / "editor/GreetingCard.hx").write_text(CARD_SOURCE, encoding="utf-8")
    result = subprocess.run([*cli, "build", "--project", str(project), "--json"], text=True, capture_output=True, check=False)
    if result.returncode != 0:
        raise SystemExit(f"wphx build failed ({result.returncode}):\n{result.stdout}\n{result.stderr}")
    events = [json.loads(line) for line in result.stdout.splitlines()]
    quality = next(event for event in events if event.get("stage") == "format-and-static-check" and event.get("event") == "stage-completed")
    if quality["status"] != "passed":
        raise SystemExit(f"generated PHP quality gate did not pass: {quality!r}")
    plugin = project / "build/wordpress" / SLUG
    registrations = (plugin / "includes/register-adapters.php").read_text(encoding="utf-8")
    if registrations != EXPECTED_REGISTRATIONS:
        raise SystemExit(f"unexpected native registrations:\n{registrations}")
    manifest = json.loads((plugin / "private/wordpresshx/runtime-manifest.v2.json").read_text(encoding="utf-8"))
    if manifest["publicBoundary"]["adapterMethods"] != EXPECTED_ADAPTER_METHODS:
        raise SystemExit(f"unexpected adapter methods: {manifest['publicBoundary']!r}")
    bridge = (plugin / "includes/PrivateBridge.php").read_text(encoding="utf-8")
    if EXPECTED_PAGE_METHOD not in bridge:
        raise SystemExit(f"unexpected settings page method:\n{bridge}")
    for expected in (*EXPECTED_SETTING_METHODS, *EXPECTED_SANITIZE_REGISTRATIONS, EXPECTED_PLAIN_SANITIZE, *EXPECTED_READER_LINES,
                     EXPECTED_RENDER_METHOD, *EXPECTED_NOTICE_METHODS):
        if expected not in bridge:
            raise SystemExit(f"the bridge lacks {expected!r}:\n{bridge}")
    # Every reader goes through the setting methods: get_option appears only there.
    if bridge.count("\\get_option(") != 3:
        raise SystemExit(f"a reader calls get_option outside the setting methods:\n{bridge}")
    # One register_setting per setting, each with the adapter's sanitize callback.
    if bridge.count("\\register_setting(") != 3 or bridge.count("'sanitize_callback' =>") != 3:
        raise SystemExit(f"a setting is registered without its sanitize callback:\n{bridge}")
    loader = (plugin / "includes/autoload.php").read_text(encoding="utf-8")
    for markup_path in (GREETING_PAGE_PATH, GREETING_BLOCK_PATH):
        if f"=> __DIR__ . '/{markup_path.removeprefix('includes/')}',\n" not in loader:
            raise SystemExit(f"the loader does not list {markup_path}:\n{loader}")
    plan = json.loads((project / "build/wordpress/.wphx/plugin-plan.json").read_text(encoding="utf-8"))
    expected_blocks = [
        {
            "name": BLOCK,
            "attributes": "greeting.settings.Visitor",
            "render": {
                "className": "greeting.settings.markup.GreetingBlock",
                "methodName": "render",
                "settings": ["greeting.settings.GreetingSettings"],
            },
        }
    ]
    if plan["blocks"] != expected_blocks:
        raise SystemExit(f"unexpected blocks in the plan: {plan['blocks']!r}")
    # The plan-reader cases use SITE_SOURCE, without the block: they do not
    # need it, and every build with a block runs the editor compile.
    reject_tampered_plans(cli, project, literal(PLAN_TAMPERING) + SOURCE_PATH_TAMPERING)
    reject_compile_drift(cli, project, COMPILE_TAMPERING[1:])
    reject_tampered_plans(cli, project, literal(RENDER_TAMPERING), SITE_SOURCE_WITH_BLOCK)
    reject_compile_drift(cli, project, COMPILE_TAMPERING[:1], SITE_SOURCE_WITH_BLOCK)
    reject_intro_drift(cli, project)
    build_settings_only(cli, parent)
    return plugin


# A plugin whose only Haxe-owned behavior is one settings page, without a
# sanitize method or a reader: the private runtime holds no project class.
SETTINGS_ONLY_SITE = """package notes.page;

import wordpresshx.WordPress;

final class Site {
\tpublic static final definition = WordPress.plugin({settings: [SettingsPage.of(NoteSettings)]});
}
"""

SETTINGS_ONLY_CLASS = """package notes.page;

@:structInit final class NoteSettings {
\tpublic final note = "Remember the milk";
}
"""


def build_settings_only(cli: list[str], parent: Path) -> None:
    """A settings page alone builds: its adapter ships with a private runtime of only the Haxe PHP runtime."""
    run([*cli, "new", "plugin", "notes-page", "--project", str(parent), "--json"])
    project = parent / "notes-page"
    source_root = project / "src/notes/page"
    (source_root / "Site.hx").write_text(SETTINGS_ONLY_SITE, encoding="utf-8")
    (source_root / "NoteSettings.hx").write_text(SETTINGS_ONLY_CLASS, encoding="utf-8")
    result = subprocess.run([*cli, "build", "--project", str(project), "--json"], text=True, capture_output=True, check=False)
    if result.returncode != 0:
        raise SystemExit(f"a plugin with only a settings page did not build ({result.returncode}):\n{result.stdout}\n{result.stderr}")
    plugin = project / "build/wordpress/notes-page"
    bridge = (plugin / "includes/PrivateBridge.php").read_text(encoding="utf-8")
    for expected in (
        "\\register_setting(",
        "'sanitize_callback' => array( self::class, 'sanitize_notes_page_note' )",
        "\\get_option( 'notes_page_note', 'Remember the milk' )",
    ):
        if expected not in bridge:
            raise SystemExit(f"the settings-only bridge lacks {expected!r}:\n{bridge}")
    runtime = sorted(path.name for path in (plugin / "private/wordpresshx/runtime").rglob("*.php"))
    if any(name in ("NoteSettings.php", "Site.php") for name in runtime):
        raise SystemExit(f"the settings-only private runtime holds a project class: {runtime!r}")
    # Its plan with the page removed: no private runtime would be compiled, and the
    # plan check that every build runs refuses it at the page.
    published = tree(project / "build")
    (source_root / "Tamper.hx").write_text(TAMPER_MACRO.replace("package greeting.settings;", "package notes.page;"), encoding="utf-8")
    removal = "notes.page.Tamper.pattern('" + r'"settingsPages":\\[.*\\],"slug":"notes-page"' + "', '\"settingsPages\":[],\"slug\":\"notes-page\"')"
    tampered = SETTINGS_ONLY_SITE.replace("final class Site {", f"@:build({removal})\nfinal class Site {{")
    (source_root / "Site.hx").write_text(tampered, encoding="utf-8")
    result = subprocess.run([*cli, "build", "--project", str(project), "--json"], text=True, capture_output=True, check=False)
    diagnostics = [event["payload"]["diagnostic"] for event in map(json.loads, result.stdout.splitlines()) if event.get("event") == "diagnostic"]
    message = str(diagnostics[0]["message"]) if diagnostics else ""
    position = f"src/notes/page/Site.hx:{source_line(tampered, chr(9) + 'public static final definition')}:"
    if (
        result.returncode != 5
        or [item["code"] for item in diagnostics] != ["WPHX7005"]
        or position not in message
        or "WPHX7005: The plugin plan lists 0 settings pages, but `WordPress.plugin` declares `notes.page.NoteSettings` as page 1"
        not in message
    ):
        raise SystemExit(f"a plan without the settings page was not refused at {position}:\n{result.stdout}\n{result.stderr}")
    if tree(project / "build") != published:
        raise SystemExit("the refused plan without the settings page changed the published plugin")


def tree(root: Path) -> dict[str, bytes]:
    return {str(path.relative_to(root)): path.read_bytes() for path in sorted(root.rglob("*")) if path.is_file()}


def literal(cases: tuple[tuple[str, str, str], ...]) -> tuple[tuple[tuple[str, ...], str], ...]:
    """Cases of (text in the plan, replacement, message) as (tamper calls, message)."""
    return tuple(((install(original, replacement),), message) for original, replacement, message in cases)


def builds(calls: tuple[str, ...]) -> str:
    """The @:build lines that apply each tamper call to the plan, in order."""
    return "".join(f"@:build({call})\n" for call in calls)


def build_tampered(cli: list[str], project: Path, site_source: str) -> subprocess.CompletedProcess[str]:
    """Build the project with this Site.hx and the tamper macro that it may call."""
    source_root = project / "src/greeting/settings"
    (source_root / "Tamper.hx").write_text(TAMPER_MACRO, encoding="utf-8")
    (source_root / "Site.hx").write_text(site_source, encoding="utf-8")
    return subprocess.run([*cli, "build", "--project", str(project), "--json"], text=True, capture_output=True, check=False)


def reject_tampered_plans(
    cli: list[str], project: Path, cases: tuple[tuple[tuple[str, ...], str], ...], site_source: str = SITE_SOURCE
) -> None:
    published = tree(project / "build")

    def reject(copy: Path, case: tuple[tuple[str, ...], str]) -> None:
        calls, message = case
        result = build_tampered(cli, copy, site_source.replace("final class Site {", builds(calls) + "final class Site {"))
        diagnostics = [
            event["payload"]["diagnostic"]
            for event in map(json.loads, result.stdout.splitlines())
            if event.get("event") == "diagnostic"
        ]
        if result.returncode != 5 or [(item["code"], item["message"]) for item in diagnostics] != [("WPHX3301", message)]:
            raise SystemExit(f"tampered plan {calls!r} was not refused as expected:\n{result.stdout}\n{result.stderr}")
        if tree(copy / "build") != published:
            raise SystemExit(f"tampered plan {calls!r} changed the published plugin")

    plugin_blocks.plugin_production.on_project_copies(project, cases, reject)


def reject_compile_drift(
    cli: list[str], project: Path, cases: tuple[tuple[str, str, str, str], ...], site_source: str = SITE_SOURCE
) -> None:
    """Each rewrite passes the plan reader and fails in a compile that sees the source, at the method or declaration."""
    published = tree(project / "build")

    def reject(copy: Path, case: tuple[str, str, str, str]) -> None:
        rewrite, code, position, message = case
        result = build_tampered(cli, copy, site_source.replace("final class Site {", f"@:build({rewrite})\nfinal class Site {{"))
        diagnostics = [
            event["payload"]["diagnostic"]
            for event in map(json.loads, result.stdout.splitlines())
            if event.get("event") == "diagnostic"
        ]
        text = str(diagnostics[0]["message"]) if diagnostics else ""
        if result.returncode != 5 or [item["code"] for item in diagnostics] != [code] or position not in text or message not in text:
            raise SystemExit(f"the rewrite {rewrite} was not refused at {position}:\n{result.stdout}\n{result.stderr}")
        if tree(copy / "build") != published:
            raise SystemExit(f"the rewrite {rewrite} changed the published plugin")

    plugin_blocks.plugin_production.on_project_copies(project, cases, reject)


def reject_intro_drift(cli: list[str], project: Path) -> None:
    """An intro that returns String only in the reflaxe.php compile fails there, at the intro, and changes nothing."""
    page_path = project / "src/greeting/settings/markup/GreetingPage.hx"
    published = tree(project / "build")
    old, new = INTRO_DRIFT
    assert GREETING_PAGE_SOURCE.count(old) == 1
    page_path.write_text(GREETING_PAGE_SOURCE.replace(old, new), encoding="utf-8")
    try:
        result = subprocess.run([*cli, "build", "--project", str(project), "--json"], text=True, capture_output=True, check=False)
        diagnostics = [
            event["payload"]["diagnostic"]
            for event in map(json.loads, result.stdout.splitlines())
            if event.get("event") == "diagnostic"
        ]
        message = str(diagnostics[0]["message"]) if diagnostics else ""
        if (
            result.returncode != 5
            or [item["code"] for item in diagnostics] != ["WPHX7005"]
            or f"src/greeting/settings/markup/GreetingPage.hx:{INTRO_LINE}:" not in message
            or INTRO_DRIFT_MESSAGE not in message
        ):
            raise SystemExit(f"an intro that returns String in the reflaxe.php compile was not refused:\n{result.stdout}\n{result.stderr}")
        if tree(project / "build") != published:
            raise SystemExit("the refused intro changed the published plugin")
    finally:
        page_path.write_text(GREETING_PAGE_SOURCE, encoding="utf-8")


class WordPressSite:
    """A fresh WordPress 7.0/MySQL site from the repository's pinned images."""

    def __init__(self, project_name: str) -> None:
        self.compose = [
            "docker",
            "compose",
            "--project-name",
            project_name,
            "--file",
            str(COMPOSE_FILE),
            "--profile",
            "mysql",
        ]

    def __enter__(self) -> "WordPressSite":
        run(["python3", str(ROOT / "scripts/docker/check-image-lock.py")])
        self.down()
        subprocess.run(["bash", str(ROOT / "scripts/ci/fetch.sh"), *self.compose, "pull", "mysql", "wordpress-mysql"], check=True, stdout=sys.stderr)
        run(["python3", str(ROOT / "scripts/wordpress/verify-distribution.py")])
        subprocess.run([sys.executable, str(ROOT / "scripts/wordpress/start-containers.py"), *self.compose, "up", "--detach", "--wait", "--wait-timeout", "180", "mysql", "wordpress-mysql"], check=True, stdout=sys.stderr)
        command = " ".join(f"'{part}'" for part in [*self.compose, "exec", "--no-TTY", "wordpress-mysql"])
        run(["bash", "-c", f"source '{ROOT}/scripts/wordpress/wait-for-wordpress.sh' && wait_for_wordpress 120 {command}"])
        return self

    def __exit__(self, *_exception) -> None:
        self.down()

    def down(self) -> None:
        subprocess.run([*self.compose, "down", "--volumes", "--remove-orphans"], capture_output=True, check=False)

    def php(self, *arguments: str) -> object:
        result = run([*self.compose, "exec", "--no-TTY", "wordpress-mysql", "php", "-d", "display_errors=1", *arguments])
        return json.loads(result.stdout)

    def copy(self, source: Path, destination: str) -> None:
        run([*self.compose, "cp", str(source), f"wordpress-mysql:{destination}"])

    def port(self) -> int:
        address = run([*self.compose, "port", "wordpress-mysql", "80"]).stdout.strip()
        return int(address.rsplit(":", 1)[1])


class Browser:
    """One logged-in user: cookies by name, no redirects followed."""

    def __init__(self, port: int) -> None:
        self.port = port
        self.cookies: dict[str, str] = {}

    def request(self, method: str, path: str, form: list[tuple[str, str]] | None = None) -> tuple[int, str, str]:
        connection = http.client.HTTPConnection("127.0.0.1", self.port, timeout=30)
        headers = {"Host": "wordpresshx.test"}
        if self.cookies:
            headers["Cookie"] = "; ".join(f"{name}={value}" for name, value in self.cookies.items())
        body = None
        if form is not None:
            body = urllib.parse.urlencode(form)
            headers["Content-Type"] = "application/x-www-form-urlencoded"
        connection.request(method, path, body=body, headers=headers)
        response = connection.getresponse()
        for header in response.msg.get_all("Set-Cookie") or []:
            name, _, rest = header.partition("=")
            value = rest.split(";", 1)[0]
            if "expires=Thu, 01-Jan-1970" in header or "Max-Age=0" in header:
                self.cookies.pop(name, None)
            else:
                self.cookies[name] = value
        content = response.read().decode("utf-8")
        location = response.getheader("Location") or ""
        connection.close()
        return response.status, location, content

    def log_in(self, user: tuple[str, str]) -> None:
        self.request("GET", "/wp-login.php")
        status, _location, _content = self.request(
            "POST",
            "/wp-login.php",
            [
                ("log", user[0]),
                ("pwd", user[1]),
                ("wp-submit", "Log In"),
                ("redirect_to", "http://wordpresshx.test/wp-admin/"),
                ("testcookie", "1"),
            ],
        )
        if status != 302 or not any(name.startswith("wordpress_logged_in_") for name in self.cookies):
            raise SystemExit(f"{user[0]} could not log in: {status}")


def run_playwright(site: WordPressSite, scratch: Path, script: str, *arguments: str) -> None:
    """Run scripts/scaffold/<script> in the pinned Playwright image, on the site's network."""
    tooling = scratch / "tooling"
    tooling.mkdir()
    for source in (SCRIPT_DIRECTORY / script, ROOT / "scripts/testing/accessibility.mjs"):
        shutil.copyfile(source, tooling / source.name)
    network = f"{site.compose[site.compose.index('--project-name') + 1]}_default"
    result = subprocess.run(
        [
            "docker", "run", "--rm", "--network", network, "--ipc=host",
            "--mount", f"type=bind,src={tooling},dst=/work/tooling,readonly",
            "--mount", f"type=bind,src={NODE_MODULES},dst=/work/node_modules,readonly",
            "-w", "/work/tooling", PLAYWRIGHT_IMAGE,
            "node", script, *arguments,
        ],
        stdout=sys.stderr,
        stderr=sys.stderr,
        check=False,
    )  # fmt: skip
    require(result.returncode == 0, f"{script} exited {result.returncode} (137 means the container was killed)")


def nonce(page: str) -> str:
    match = re.search(r'name="_wpnonce" value="([0-9a-f]+)"', page)
    if match is None:
        raise SystemExit("settings page has no Settings API nonce field")
    return match.group(1)


def save(browser: Browser, page_nonce: str, fields: list[tuple[str, str]], group: str = SLUG, page: str = PAGE) -> tuple[int, str, str]:
    return browser.request(
        "POST",
        "/wp-admin/options.php",
        [
            ("option_page", group),
            ("action", "update"),
            ("_wpnonce", page_nonce),
            ("_wp_http_referer", page),
            *fields,
            ("submit", "Save Changes"),
        ],
    )


def require(condition: bool, message: str) -> None:
    if not condition:
        raise SystemExit(message)


def check_error_handling(site: WordPressSite, plugin: Path, post_id: int) -> dict[str, object]:
    """Each way WordPress reaches the plugin's code leaves PHP error handling to WordPress.

    The steps run a setting's sanitize callback, the REST route, the dynamic
    block and the the_title filter. With the plugin active, init has already
    booted the private runtime through noteSettings in every request. An
    ordinary must-use plugin's warnings and notices after each step must
    behave as with no plugin active, with WP_DEBUG off and on (error_probe.py).
    The stored checkbox is "yes" from the last check of `exercise`, a value of
    another PHP type, which reads as the declared default: checked.
    """
    namespace = json.loads((plugin / "private/wordpresshx/runtime-manifest.v2.json").read_text(encoding="utf-8"))["privateNamespace"]
    text = "Every error probe request saves this greeting text"
    kept = "Every error probe request saves this gre"  # cleanText keeps the first 40 characters
    plan = {
        "bootClasses": [namespace["value"].replace(".", "\\") + "\\php\\Boot"],
        "steps": [
            {"label": "load", "entry": "load"},
            {"label": "sanitize", "entry": "option", "name": "greeting_settings_text", "value": text},
            {"label": "rest", "entry": "rest", "route": "/greeting-settings/v1/greeting"},
            {"label": "block", "entry": "blocks", "content": BLOCK_CONTENT},
            {"label": "title", "entry": "filter", "hook": "the_title", "args": ["Hello", post_id]},
        ],
    }
    # Without the plugin, update_option stores the text as given, WordPress
    # has no such route (WP_REST_Server::dispatch), and an unregistered
    # self-closing block renders as its empty inner HTML.
    no_route = {
        "status": 404,
        "data": {"code": "rest_no_route", "message": "No route was found matching the URL and request method.", "data": {"status": 404}},
    }
    with_plugin = {
        "load": None,
        "sanitize": kept,
        "rest": {"status": 200, "data": {"text": kept, "shout": True}},
        "block": block(kept, True),
        "title": "Hello!",
    }
    without_plugin = {"load": None, "sanitize": text, "rest": no_route, "block": "", "title": "Hello"}

    def expected(label: str, _debug: bool, plugins: bool) -> tuple[object, list[str]]:
        return (with_plugin if plugins else without_plugin)[label], []

    error_probe.install(site.compose, "wordpress-mysql")
    results = error_probe.run(site.compose, "wordpress-mysql", plan)
    return error_probe.check(results, plan, [f"{SLUG}/{SLUG}.php"], expected)


# A must-use plugin for the admin_url check: while the option holds a URL, admin_url() of the greeting
# page's path returns it, as a hostile or broken admin_url filter of another plugin would.
ADMIN_URL_PROBE_MU_PLUGIN = """<?php
/**
 * Plugin Name: WordPressHx admin_url probe
 * Description: Test only. Makes admin_url() of the greeting settings page return the option wordpresshx_admin_url_probe, or null for "null".
 */

declare(strict_types=1);

add_filter(
\t'admin_url',
\tstatic function ($url, $path) {
\t\t$replacement = get_option('wordpresshx_admin_url_probe');
\t\tif (!is_string($replacement) || '' === $replacement || 'options-general.php?page=greeting-settings' !== $path) {
\t\t\treturn $url;
\t\t}
\t\treturn 'null' === $replacement ? null : $replacement;
\t},
\t10,
\t2
);
"""

# Each value that the admin_url probe returns, and the notice's href it gives, written from the run-time rule
# (UrlRule.PATTERN) and WordPress 7.0's esc_url and wp_kses_post. A value that does not start with https://, http://,
# mailto:, tel:, sms:, a single /, ? or #, or a PHP file's name, or that holds a byte esc_url deletes, %0a or %0d, &# or
# &amp;#, gives "". esc_url alone would already empty the javascript: URL; it would keep //other.test, and would turn the `"`, %0a,
# &#47; and &#9; values into links that a browser follows to //other.test. A filter that returns null gives "" too,
# without a TypeError. An admitted URL still goes through esc_url, which writes `&` as `&#038;`, and
# wp_kses_post, which prints the notice, writes that as `&amp;`.
ADMIN_URL_PROBES = (
    ("javascript:alert(1)", ""),
    ("mailto:greeting@example.test", "mailto:greeting@example.test"),
    ("?page=greeting-settings", "?page=greeting-settings"),
    ("//other.test/greeting", ""),
    ("/\\other.test/greeting", ""),
    ('/"/other.test/greeting', ""),
    ("/%0a/other.test/greeting", ""),
    ("/&#47;other.test/greeting", ""),
    ("/&#9;/other.test/greeting", ""),
    (f'{ADMIN_URL}options-general.php?page=greeting-settings&x="><script>alert(1)</script>', ""),
    ("null", ""),
    (f"{ADMIN_URL}options-general.php?page=greeting-settings&tab=one", f"{ADMIN_URL}options-general.php?page=greeting-settings&amp;tab=one"),
    ("https://wordpresshx.test/wp-admin/options-general.php?page=greeting-settings", "https://wordpresshx.test/wp-admin/options-general.php?page=greeting-settings"),
)


@contextmanager
def blog_admin(site: WordPressSite):
    """Exercise the same site and login below /blog/ for settings links and single-post edit links."""
    probe = "/opt/wordpresshx/plugin-settings-wordpress.php"
    # WordPress served from /blog/: admin_url() is <siteurl>/wp-admin/<path>, so every typed link follows it.
    run([*site.compose, "exec", "--no-TTY", "wordpress-mysql", "ln", "-s", "/var/www/html", "/var/www/html/blog"])
    try:
        for option in ("home", "siteurl"):
            stored = site.php(probe, "store", option, json.dumps("http://wordpresshx.test/blog"))
            require(stored == {"updated": True, "stored": "http://wordpresshx.test/blog"}, f"{option} stored {stored!r}")
        redirect = "http://wordpresshx.test/blog/wp-admin/"
        blog = Browser(site.port())
        blog.request("GET", "/blog/wp-login.php")
        status, _location, _content = blog.request(
            "POST",
            "/blog/wp-login.php",
            [("log", ADMIN[0]), ("pwd", ADMIN[1]), ("wp-submit", "Log In"), ("redirect_to", redirect), ("testcookie", "1")],
        )
        require(status == 302 and any(name.startswith("wordpress_logged_in_") for name in blog.cookies), f"log-in below /blog/ answered {status}")
        yield blog
    finally:
        for option in ("home", "siteurl"):
            site.php(probe, "store", option, json.dumps("http://wordpresshx.test"))
        run([*site.compose, "exec", "--no-TTY", "wordpress-mysql", "rm", "/var/www/html/blog"])


def check_admin_links(site: WordPressSite, scratch: Path) -> int:
    """The links of SettingsPage.url in WordPress 7.0, while the greeting "Hello" is shouted.

    An admin_url filter that returns something other than a link gives the notice's link an empty href, and
    one that returns another https URL keeps it. On a site served from the subdirectory /blog/ (WordPress
    files reachable there through a symbolic link, home and siteurl set to it, as for WordPress installed in
    a subdirectory), the notice and the intro link below /blog/wp-admin/, and each link opens its page.
    """
    probe = "/opt/wordpresshx/plugin-settings-wordpress.php"
    mu_plugin = scratch / "wordpresshx-admin-url-probe.php"
    mu_plugin.write_text(ADMIN_URL_PROBE_MU_PLUGIN, encoding="utf-8")
    run([*site.compose, "exec", "--no-TTY", "wordpress-mysql", "mkdir", "-p", "/var/www/html/wp-content/mu-plugins"])
    site.copy(mu_plugin, "/var/www/html/wp-content/mu-plugins/wordpresshx-admin-url-probe.php")
    admin = Browser(site.port())
    admin.log_in(ADMIN)
    for returned, link in ADMIN_URL_PROBES:
        stored = site.php(probe, "store", "wordpresshx_admin_url_probe", json.dumps(returned))
        require(stored == {"updated": True, "stored": returned}, f"the admin_url probe stored {stored!r}")
        status, _location, content = admin.request("GET", DASHBOARD)
        require(status == 200, f"the Dashboard answered {status} while admin_url returns {returned!r}")
        # The notice is on the page once, exactly as expected. (WordPress's own command palette data also calls
        # admin_url() for the page's menu entry, so the filter's value is in that JSON, as core writes it.)
        at = content.find(SHOUTED_NOTICE_ID)
        require(
            content.count(SHOUTED_NOTICE_ID) == 1 and shouted_notice("Hello", link) in content,
            f"admin_url returning {returned!r} does not give the link {link!r}: {content[at : at + 400]!r}",
        )
    site.php(probe, "store", "wordpresshx_admin_url_probe", json.dumps(""))

    with blog_admin(site) as blog:
        blog_admin_url = "http://wordpresshx.test/blog/wp-admin/"
        status, _location, content = blog.request("GET", "/blog/wp-admin/")
        notice_link = f"{blog_admin_url}options-general.php?page={SLUG}"
        require(status == 200 and shouted_notice("Hello", notice_link) in content, f"the Dashboard below /blog/ answered {status} without the notice's link")
        # Each link resolves: the notice's to the greeting page, whose intro links to the signature page.
        status, _location, page = blog.request("GET", urllib.parse.urlsplit(notice_link).path + "?" + urllib.parse.urlsplit(notice_link).query)
        require(
            status == 200 and '<div class="wrap"><h1>Greeting settings</h1>' + intro("Hello", True, blog_admin_url) in page,
            f"the notice's link below /blog/ answered {status} without the greeting page and its intro",
        )
        signature_link = f"{blog_admin_url}options-general.php?page={SLUG}-signature"
        status, _location, page = blog.request("GET", urllib.parse.urlsplit(signature_link).path + "?" + urllib.parse.urlsplit(signature_link).query)
        require(status == 200 and '<div class="wrap"><h1>Greeting signature</h1>' in page, f"the intro's link below /blog/ answered {status}")
    return len(ADMIN_URL_PROBES)


def exercise(site: WordPressSite, plugin: Path, scratch: Path) -> dict[str, object]:
    install = site.php("/opt/wordpresshx/install.php")
    require(install == {"freshInstall": True, "installed": True, "seed": "sdk-090"}, f"unexpected install: {install!r}")
    site.copy(plugin, f"/var/www/html/wp-content/plugins/{SLUG}")
    site.copy(ROOT / "compiler/wordpress/runtime/activate-plugin.php", "/opt/wordpresshx/activate-plugin.php")
    site.copy(ROOT / "scripts/scaffold/plugin-settings-wordpress.php", "/opt/wordpresshx/plugin-settings-wordpress.php")
    activation = site.php("/opt/wordpresshx/activate-plugin.php", f"{SLUG}/{SLUG}.php", "Greeting\\Settings\\Bootstrap")
    require(
        activation.get("active") is True and activation.get("booted") is True and activation.get("error") is None
        and activation.get("outputBytes") == 0,
        f"plugin did not activate cleanly: {activation!r}",
    )
    subscriber = site.php("/opt/wordpresshx/plugin-settings-wordpress.php", "subscriber", *SUBSCRIBER)
    require(subscriber == {"roles": ["subscriber"], "manageOptions": False}, f"unexpected subscriber: {subscriber!r}")
    probe = "/opt/wordpresshx/plugin-settings-wordpress.php"

    def stored() -> object:
        return site.php(probe, "options", "greeting_settings_text", "greeting_settings_shout")

    # A published post with the greeting block for the visitor Ada.
    post = site.php(probe, "post", "Hello", BLOCK_CONTENT)
    post_id = post["id"]
    visitor = Browser(site.port())

    def readers() -> tuple[object, str, object]:
        """What the route answers, the public page of the post, and its filtered title."""
        status, _location, body = visitor.request("GET", "/?rest_route=/greeting-settings/v1/greeting")
        require(status == 200, f"the greeting route answered {status}: {body}")
        status, _location, page = visitor.request("GET", f"/?p={post_id}")
        require(status == 200, f"the public post page answered {status}")
        title = site.php(probe, "title", str(post_id))
        return json.loads(body), page, title

    # Before anything is saved, each reader gets the declared defaults: the
    # text "Hello" and a checked box, so the filter shouts the title.
    route, public, title = readers()
    require(route == {"text": "Hello", "shout": True}, f"the route answered {route!r} before saving")
    require(block("Hello", True) in public, "the block does not render the default settings on the public page")
    require(title == {"title": "Hello!"}, f"the filtered title before saving is {title!r}")
    # Other PHP that calls get_option after init, without a default of its own,
    # gets the registered default with its PHP type.
    defaults = site.php(probe, "read", "greeting_settings_text", "greeting_settings_shout", "greeting_settings_signature")
    require(
        defaults == {
            "greeting_settings_text": {"type": "string", "value": "Hello"},
            "greeting_settings_shout": {"type": "boolean", "value": True},
            "greeting_settings_signature": {"type": "string", "value": ""},
        },
        f"get_option after init gave {defaults!r}",
    )

    admin = Browser(site.port())
    admin.log_in(ADMIN)

    # The administrator sees the page under Settings, with the title, the HXX
    # intro, the Settings API form, and both fields at their declared defaults.
    status, _location, page = admin.request("GET", PAGE)
    require(status == 200, f"administrator got {status} for the settings page")
    require("<title>Greeting settings &lsaquo; WordPressHx SDK Harness &#8212; WordPress</title>" in page, "page title differs")
    require(
        "<a href='options-general.php?page=greeting-settings'" in page and ">Greeting settings</a>" in page,
        "Settings menu entry is missing",
    )
    require(
        '<div class="wrap"><h1>Greeting settings</h1>' + intro("Hello", True) + '<form action="options.php" method="post">' in page,
        "page heading, HXX intro, or form differs",
    )
    require("<input type='hidden' name='option_page' value='greeting-settings' />" in page, "settings group field is missing")
    require('<input type="hidden" name="action" value="update" />' in page, "update action field is missing")
    require(text_field("Hello") in page and checkbox_field(True) in page, "default fields differ")
    require(stored() == {"greeting_settings_text": None, "greeting_settings_shout": None}, "options exist before saving")

    # The admin notices with the defaults, the text "Hello" shouted: the text notice for an administrator on
    # the Dashboard, the Plugins screen and the first settings page, the server HXX notice on every admin
    # screen, each in core's markup. The text notice is absent from the screens it does not name: the
    # profile screen and the second settings page.
    require(greeting_notice("Hello") in page and shouted_notice("Hello") in page, "the settings page lacks a notice")
    for screen in (DASHBOARD, PLUGINS):
        status, _location, content = admin.request("GET", screen)
        require(status == 200, f"administrator got {status} for {screen}")
        require(greeting_notice("Hello") in content and shouted_notice("Hello") in content, f"{screen} lacks a notice")
    for screen in (PROFILE, SIGNATURE_PAGE):
        status, _location, content = admin.request("GET", screen)
        require(status == 200, f"administrator got {status} for {screen}")
        require(GREETING_NOTICE_ID not in content, f"the text notice shows on {screen}, which it does not name")
        require(shouted_notice("Hello") in content, f"the server HXX notice is missing on {screen}")

    # Saving the page with the defaults stores no row: update_option compares
    # the value with what get_option returns, the default, and stops when they
    # are equal. Such a site keeps following the declared default, so changing
    # the default in a later version changes what it reads.
    status, location, _content = save(admin, nonce(page), [("greeting_settings_text", "Hello"), ("greeting_settings_shout", "1")])
    require(status == 302 and location.endswith(PAGE + "&settings-updated=true"), f"saving the defaults returned {status} {location}")
    require(stored() == {"greeting_settings_text": None, "greeting_settings_shout": None}, f"saving the defaults stored {stored()!r}")

    # The first save that changes them clears the text and unticks the box.
    # update_option sees the default as the old value, so it calls add_option,
    # which stores the empty text and '' for false. Each reader then gets the
    # saved values, not the defaults.
    status, _location, page = admin.request("GET", PAGE)
    status, location, _content = save(admin, nonce(page), [("greeting_settings_text", "")])
    require(status == 302 and location.endswith(PAGE + "&settings-updated=true"), f"clearing save returned {status} {location}")
    require(stored() == {"greeting_settings_text": "", "greeting_settings_shout": ""}, f"clearing save stored {stored()!r}")
    status, _location, page = admin.request("GET", PAGE + "&settings-updated=true")
    require(text_field("") in page and checkbox_field(False) in page and intro("", False) in page, "the page shows defaults after clearing")
    route, public, title = readers()
    require(route == {"text": "", "shout": False}, f"the route answered {route!r} after clearing")
    # Both message functions now return an empty message, so neither notice shows.
    dashboard = admin.request("GET", DASHBOARD)[2]
    require(GREETING_NOTICE_ID not in dashboard and SHOUTED_NOTICE_ID not in dashboard, "a notice shows for an empty message")
    require(block("", False) in public, "the block does not render the cleared settings")
    require(title == {"title": "Hello"}, f"the filtered title after unticking is {title!r}")

    # A valid save: options.php trims the text, the typed sanitizer keeps 40
    # characters, and the checked box is stored as "1".
    status, _location, page = admin.request("GET", PAGE)
    status, location, _content = save(
        admin,
        nonce(page),
        [("greeting_settings_text", "  Welcome to the WordPressHx greeting settings page  "), ("greeting_settings_shout", "1")],
    )
    require(status == 302 and location.endswith(PAGE + "&settings-updated=true"), f"valid save returned {status} {location}")
    require(
        stored() == {"greeting_settings_text": "Welcome to the WordPressHx greeting sett", "greeting_settings_shout": "1"},
        f"valid save stored {stored()!r}",
    )
    status, _location, page = admin.request("GET", PAGE + "&settings-updated=true")
    require(SAVED_NOTICE in page, "Settings saved. notice is missing")
    require(text_field("Welcome to the WordPressHx greeting sett") in page and checkbox_field(True) in page, "saved fields differ")
    require(intro("Welcome to the WordPressHx greeting sett", True) in page, "the HXX intro does not show the saved values")
    dashboard = admin.request("GET", DASHBOARD)[2]
    require(
        greeting_notice("Welcome to the WordPressHx greeting sett") in dashboard
        and shouted_notice("Welcome to the WordPressHx greeting sett") in dashboard,
        "the notices do not show the saved greeting",
    )

    # Saving the page changes what the route answers, what the block renders
    # on the public page, and the title the filter returns.
    route, public, title = readers()
    require(route == {"text": "Welcome to the WordPressHx greeting sett", "shout": True}, f"the route answered {route!r} after saving")
    require(block("Welcome to the WordPressHx greeting sett", True) in public, "the block does not render the saved settings")
    require(title == {"title": "Hello!"}, f"the filtered title after saving is {title!r}")

    # A forged nonce is refused before anything is stored.
    status, _location, content = save(admin, "0123456789", [("greeting_settings_text", "forged"), ("greeting_settings_shout", "1")])
    require(status == 403 and "The link you followed has expired." in content, f"invalid nonce returned {status}")
    require(stored()["greeting_settings_text"] == "Welcome to the WordPressHx greeting sett", "invalid nonce changed the option")

    # An array is not text: the stored text is kept and the page reports why.
    # The unchecked box (absent from the form) is stored as false, an empty string.
    status, _location, page = admin.request("GET", PAGE)
    status, location, _content = save(admin, nonce(page), [("greeting_settings_text[]", "array")])
    require(status == 302, f"array save returned {status}")
    require(
        stored() == {"greeting_settings_text": "Welcome to the WordPressHx greeting sett", "greeting_settings_shout": ""},
        f"array save stored {stored()!r}",
    )
    status, _location, page = admin.request("GET", PAGE + "&settings-updated=true")
    require(TEXT_ERROR in page and SAVED_NOTICE not in page, "settings error notice differs")
    require(checkbox_field(False) in page, "unchecked box still renders checked")

    # A setting without a sanitize method still has the generated callback: an
    # array is refused the same way, and text is stored as it is.
    status, _location, signature_page = admin.request("GET", SIGNATURE_PAGE)
    require(status == 200, f"administrator got {status} for the signature page")
    signature_save = {"group": f"{SLUG}-signature", "page": SIGNATURE_PAGE}
    status, _location, _content = save(admin, nonce(signature_page), [("greeting_settings_signature[]", "array")], **signature_save)
    require(status == 302, f"array save of the signature returned {status}")
    signature = site.php(probe, "options", "greeting_settings_signature")
    require(signature == {"greeting_settings_signature": None}, f"array save of the signature stored {signature!r}")
    status, _location, signature_page = admin.request("GET", SIGNATURE_PAGE + "&settings-updated=true")
    require(SIGNATURE_ERROR in signature_page and SAVED_NOTICE not in signature_page, "signature error notice differs")
    status, _location, _content = save(admin, nonce(signature_page), [("greeting_settings_signature", "  <em>Best wishes</em>  ")],
                                       **signature_save)
    signature = site.php(probe, "options", "greeting_settings_signature")
    require(status == 302 and signature == {"greeting_settings_signature": "<em>Best wishes</em>"}, f"signature save stored {signature!r}")
    status, _location, signature_page = admin.request("GET", SIGNATURE_PAGE)
    status, _location, _content = save(admin, nonce(signature_page), [("greeting_settings_signature[]", "array")], **signature_save)
    signature = site.php(probe, "options", "greeting_settings_signature")
    require(signature == {"greeting_settings_signature": "<em>Best wishes</em>"}, f"array save kept {signature!r}")
    require(
        '<input type="text" id="greeting_settings_signature" name="greeting_settings_signature" '
        'value="&lt;em&gt;Best wishes&lt;/em&gt;" class="regular-text">' in admin.request("GET", SIGNATURE_PAGE)[2],
        "the stored signature is not escaped in its field",
    )

    # A hostile stored value renders escaped.
    status, _location, page = admin.request("GET", PAGE)
    status, location, _content = save(admin, nonce(page), [("greeting_settings_text", HOSTILE)])
    require(status == 302, f"hostile save returned {status}")
    require(stored()["greeting_settings_text"] == HOSTILE, f"hostile save stored {stored()!r}")
    status, _location, page = admin.request("GET", PAGE)
    require(text_field("&quot;&gt;&lt;script&gt;alert(1)&lt;/script&gt;") in page, "hostile value is not escaped by esc_attr")
    require(
        intro("&quot;&gt;&lt;script&gt;alert(1)&lt;/script&gt;", False) in page,
        "hostile value is not escaped in the HXX intro's attribute and text",
    )
    require("<script>alert(1)</script>" not in page, "hostile value reached the page unescaped")
    route, public, title = readers()
    require(route == {"text": HOSTILE, "shout": False}, f"the route answered {route!r} for the hostile value")
    require(block("&quot;&gt;&lt;script&gt;alert(1)&lt;/script&gt;", False) in public, "the block does not escape the hostile value")
    require("<script>alert(1)</script>" not in public, "hostile value reached the public page unescaped")
    # The route sends the value as JSON data, with the quote escaped, as
    # application/json that browsers must not read as HTML.
    connection = http.client.HTTPConnection("127.0.0.1", site.port(), timeout=30)
    connection.request("GET", "/?rest_route=/greeting-settings/v1/greeting", headers={"Host": "wordpresshx.test"})
    response = connection.getresponse()
    raw_route = response.read().decode("utf-8")
    content_type = response.getheader("Content-Type") or ""
    no_sniff = response.getheader("X-Content-Type-Options") or ""
    connection.close()
    require(content_type.startswith("application/json") and no_sniff == "nosniff", f"the route answered as {content_type!r} ({no_sniff!r})")
    require('"text":"\\"><script>alert(1)<\\/script>"' in raw_route, f"the route's JSON does not escape the hostile value: {raw_route}")

    # The text notice escapes the hostile greeting; the box is unticked, so the server HXX notice is absent.
    # Shouted again, the server HXX notice escapes it too.
    escaped = "&quot;&gt;&lt;script&gt;alert(1)&lt;/script&gt;"
    dashboard = admin.request("GET", DASHBOARD)[2]
    require(greeting_notice(escaped) in dashboard and SHOUTED_NOTICE_ID not in dashboard, "the text notice does not escape the hostile value")
    status, _location, page = admin.request("GET", PAGE)
    status, _location, _content = save(admin, nonce(page), [("greeting_settings_text", HOSTILE), ("greeting_settings_shout", "1")])
    require(status == 302 and stored() == {"greeting_settings_text": HOSTILE, "greeting_settings_shout": "1"}, f"shouted hostile save stored {stored()!r}")
    dashboard = admin.request("GET", DASHBOARD)[2]
    require(greeting_notice(escaped) in dashboard and shouted_notice(escaped) in dashboard, "a notice does not escape the hostile value")
    require("<script>alert(1)</script>" not in dashboard, "hostile value reached the Dashboard unescaped")

    # A subscriber is refused the page and refused options.php.
    reader = Browser(site.port())
    reader.log_in(SUBSCRIBER)
    # A subscriber lacks manage_options: no text notice on the Dashboard. The server HXX notice names no
    # capability and no screen, so a subscriber sees it on the Dashboard and the profile screen.
    for screen in (DASHBOARD, PROFILE):
        status, _location, content = reader.request("GET", screen)
        require(status == 200, f"subscriber got {status} for {screen}")
        require(GREETING_NOTICE_ID not in content, f"a subscriber sees the text notice on {screen}")
        require(shouted_notice(escaped) in content, f"a subscriber does not see the server HXX notice on {screen}")
    status, _location, content = reader.request("GET", PAGE)
    require(status == 403 and "Sorry, you are not allowed to access this page." in content, f"subscriber got {status} for the page")
    status, _location, content = reader.request(
        "POST",
        "/wp-admin/options.php",
        [("option_page", SLUG), ("action", "update"), ("_wpnonce", nonce(page)), ("greeting_settings_text", "subscriber")],
    )
    require(status == 403 and "You need a higher level of permission." in content, f"subscriber got {status} from options.php")
    require(stored()["greeting_settings_text"] == HOSTILE, "subscriber changed the option")

    # Outside the admin (here WP-CLI-style PHP, as for cron or REST code), the
    # setting is registered on init, so update_option still runs the typed
    # sanitizer. A non-text value keeps the stored value without calling
    # add_settings_error, which WordPress loads only in the admin.
    outside = site.php(probe, "update", "greeting_settings_text", '["array"]')
    require(outside == {"updated": False, "stored": HOSTILE, "settingsErrorsLoaded": False}, f"non-text update outside the admin: {outside!r}")
    outside = site.php(probe, "update", "greeting_settings_text", json.dumps("Saved outside the admin by a scheduled task"))
    require(
        outside == {"updated": True, "stored": "Saved outside the admin by a scheduled t", "settingsErrorsLoaded": False},
        f"text update outside the admin: {outside!r}",
    )

    # The same page in Chromium, with the keyboard alone.
    run_playwright(site, scratch, "plugin-settings-playwright.mjs", "http://wordpresshx.test" + PAGE)
    require(
        stored() == {"greeting_settings_text": "Good morning", "greeting_settings_shout": ""},
        f"the keyboard stored {stored()!r}",
    )

    # Values of another PHP type, stored without the sanitize callbacks: an
    # array for the text and "yes" for the checkbox. Each reader gets the
    # declared default, "Hello" and a checked box, and no strictly typed Haxe
    # method sees an array or a string where it takes a String or a Bool.
    for name, value, raw in (
        ("greeting_settings_text", ["not", "text"], 'a:2:{i:0;s:3:"not";i:1;s:4:"text";}'),
        ("greeting_settings_shout", "yes", "yes"),
    ):
        written = site.php(probe, "store", name, json.dumps(value))
        require(written == {"updated": True, "stored": raw}, f"storing {value!r} in {name} gave {written!r}")
    route, public, title = readers()
    require(route == {"text": "Hello", "shout": True}, f"the route answered {route!r} for values of other types")
    require(block("Hello", True) in public, "the block does not render values of other types as the defaults")
    require(title == {"title": "Hello!"}, f"the filtered title for values of other types is {title!r}")
    status, _location, page = admin.request("GET", PAGE)
    require(status == 200, f"the settings page answered {status} for values of other types")
    require(
        text_field("Hello") in page and checkbox_field(True) in page and intro("Hello", True) in page,
        "the page does not show the defaults for values of other types",
    )

    admin_url_probes = check_admin_links(site, scratch)

    error_handling = check_error_handling(site, plugin, post_id)

    return {
        "errorHandling": error_handling,
        "check": "wordpresshx-settings-page-wordpress-v7",
        "cases": [
            "readers-get-declared-defaults-before-saving",
            "get-option-after-init-gets-typed-default",
            "administrator-sees-page-with-hxx-intro",
            "saving-defaults-stores-no-row",
            "cleared-text-and-unticked-default-read-back",
            "hxx-intro-shows-saved-values",
            "valid-nonce-saves-sanitized-values",
            "invalid-nonce-refused",
            "non-text-value-kept-with-error",
            "setting-without-sanitizer-refuses-array",
            "hostile-value-escaped-in-field-and-hxx-intro",
            "hostile-value-escaped-in-block-and-rest-json",
            "subscriber-refused-page",
            "subscriber-refused-options-php",
            "sanitizer-runs-outside-admin",
            "saving-changes-route-block-and-filter",
            "values-of-other-types-read-as-defaults",
            "admin-notices-core-markup-on-their-screens",
            "admin-notices-absent-for-empty-message",
            "admin-notices-show-saved-settings",
            "admin-notices-escape-hostile-value",
            "admin-notice-capability-refuses-subscriber",
            "keyboard-and-axe-in-chromium",
            "typed-admin-links-in-notice-and-intro",
            "admin-url-filter-result-checked",
            "typed-admin-links-below-blog-subdirectory-resolve",
        ],
        "adminUrlFilterResults": admin_url_probes,
        "outcome": "passed",
        "tamperedPlansRefused": len(PLAN_TAMPERING) + len(SOURCE_PATH_TAMPERING) + len(RENDER_TAMPERING),
        "compileRewritesRefused": len(COMPILE_TAMPERING),
        "introDriftRefused": True,
    }


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-plugin-settings.py <compiled-wphx-runtime>")
    shared_runtime = Path(sys.argv[1])
    with tempfile.TemporaryDirectory(prefix="wordpresshx-settings-page-") as raw:
        # The intro's markup package compiles with the SDK exposed next to the CLI.
        runtime_root = plugin_blocks.private_runtime(shared_runtime, Path(raw))
        projects = Path(raw) / "projects"
        projects.mkdir()
        plugin = build_plugin(runtime_root, projects)
        with WordPressSite(f"wordpresshx-settings-{Path(raw).name[-8:].lower()}") as site:
            result = exercise(site, plugin, Path(raw))
    print(json.dumps(result, sort_keys=True))


if __name__ == "__main__":
    main()
