package wordpresshx.plan;

import wordpresshx.plan.PluginPlan;

/**
	The WordPress rules for the values of a plugin plan, shared by the
	`WordPress.plugin` macro, which reports a broken rule at the source, and
	the wphx plan reader, which checks a plan again because a project macro
	can rewrite it. Each side words its own message.

	These rules do not depend on the emitter; the PHP emitter's own rules are
	in `PhpTargetRules`.
**/
final class PluginPlanRules {
	/** The `Update URI` header that WordPress 5.8+ documents for a plugin that no update server may update. */
	public static inline final NO_UPDATE_URI = "false";

	static final SLUG = ~/^[a-z0-9]+(?:-[a-z0-9]+)*$/;
	static final VERSION = ~/^[0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?$/;
	static final SOURCE_PATH = ~/^[A-Za-z0-9._@+\/-]+$/;
	static final HAXE_TYPE = ~/^[A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)*$/;
	static final HAXE_IDENTIFIER = ~/^[A-Za-z_][A-Za-z0-9_]*$/;
	static final HOOK_NAME = ~/^[a-z0-9_]+$/;
	static final OPTION_NAME = ~/^[a-z][a-z0-9_]*$/;
	static final SETTING_FIELD = ~/^[a-z]+(?:[A-Z][a-z]+)*[A-Z]?$/;
	static final DISPLAY_TEXT = ~/^[A-Za-z0-9 .,:;!?()'_\/-]+$/;
	static final BLOCK_NAME = ~/^[a-z][a-z0-9-]*\/[a-z][a-z0-9-]*$/;
	static final UPDATE_URI = ~/^https:\/\/[A-Za-z0-9.-]+(?::[0-9]+)?(?:[\/?#][!-~]*)?$/;

	/** The capabilities a settings page may require, of `wordpresshx.WordPress.Capability`: options.php checks manage_options. */
	public static final SETTINGS_CAPABILITIES:Array<String> = [wordpresshx.WordPress.Capability.ManageOptions];

	/**
		True when `pattern` matches all of `value`. In the macro interpreter
		`$` also matches before a final newline, so the match must also end at
		the end of the value.
	**/
	public static function whole(pattern:EReg, value:String):Bool {
		return pattern.match(value) && pattern.matchedPos().pos == 0 && pattern.matchedPos().len == value.length;
	}

	/** A plugin or settings page slug: lowercase words of letters and digits joined by hyphens. */
	public static function validSlug(value:String):Bool {
		return whole(SLUG, value);
	}

	/** A slug that the plugin owns: its own slug, or its slug followed by `-` and more words. */
	public static function ownedSlug(value:String, pluginSlug:String):Bool {
		return validSlug(value) && (value == pluginSlug || StringTools.startsWith(value, pluginSlug + "-"));
	}

	/** An exact semantic version, such as `1.2.0` or `1.2.0-beta.1`. */
	public static function validVersion(value:String):Bool {
		return whole(VERSION, value);
	}

	/** A header value that cannot end the PHP comment holding the plugin header: not empty, not padded, and without a star followed by a slash. */
	public static function safeHeaderValue(value:String):Bool {
		return value.length > 0 && StringTools.trim(value) == value && value.indexOf("*/") < 0;
	}

	/** Printable ASCII only, which the current profile requires of header values. */
	public static function printableAscii(value:String):Bool {
		for (index in 0...value.length) {
			final code = value.charCodeAt(index);
			if (code < 0x20 || code > 0x7e) {
				return false;
			}
		}
		return true;
	}

	/**
		An `Update URI`: an https URI with a host, in printable ASCII without
		spaces. WordPress names the `update_plugins_<host>` filter after the
		host, and a star followed by a slash would end the PHP comment that
		holds the header.
	**/
	public static function validUpdateUri(value:String):Bool {
		return value.indexOf("*/") < 0 && whole(UPDATE_URI, value);
	}

	/** A project-relative path with `/` separators that does not leave the project. */
	public static function validSourcePath(value:String):Bool {
		return whole(SOURCE_PATH, value) && !StringTools.startsWith(value, "/") && value.split("/").indexOf("..") < 0;
	}

	/** Whether a project-relative path is in one of the project's source roots. */
	public static function inSourceRoot(path:String, roots:Array<String>):Bool {
		for (root in roots) {
			if (root.length > 0 && (path == root || StringTools.startsWith(path, root + "/"))) {
				return true;
			}
		}
		return false;
	}

	/** A dotted Haxe type path, such as `recipe.cards.Site`. */
	public static function haxeTypePath(value:String):Bool {
		return whole(HAXE_TYPE, value);
	}

	/** A Haxe identifier: a method, parameter, or field name. */
	public static function haxeIdentifier(value:String):Bool {
		return whole(HAXE_IDENTIFIER, value);
	}

	/** The hook name alphabet: lowercase letters, digits, and underscores, for reviewed and declared hooks alike. */
	public static function validHookName(value:String):Bool {
		return whole(HOOK_NAME, value);
	}

	/**
		Hooks that a contract may not declare. A generated adapter reports a
		mismatched call with `_doing_it_wrong()`, which in WordPress 7.0 fires
		`doing_it_wrong_run`, then `doing_it_wrong_trigger_error` when
		`WP_DEBUG` is on, and `all` for both. A callback on one of them runs
		inside the report it makes, so a mismatch repeats until PHP runs out of
		memory. `all` also passes the hook name first and every argument,
		whatever `accepted_args` says.
	**/
	public static final UNDECLARABLE_HOOKS:Array<String> = ["all", "doing_it_wrong_run", "doing_it_wrong_trigger_error"];

	/** The prefix of every option the plugin owns: its slug written with underscores, followed by `_`. */
	public static function optionPrefix(pluginSlug:String):String {
		return pluginSlug.split("-").join("_") + "_";
	}

	/** An option the plugin owns: lowercase letters, digits, and underscores after its prefix, at most 191 characters. */
	public static function validOptionName(name:String, prefix:String):Bool {
		return whole(OPTION_NAME, name) && StringTools.startsWith(name, prefix) && name.length > prefix.length && name.length <= 191;
	}

	/**
		A field of a settings class: letters only, starting with a lowercase
		one, and never two capitals in a row, so `settingOptionName`, which
		writes each capital as `_` and its lowercase letter, maps two fields
		to two options and reads back as the field.
	**/
	public static function validSettingField(field:String):Bool {
		return whole(SETTING_FIELD, field);
	}

	/** The adapter value type of a setting's kind: `HookString` for a text field, `HookBool` for a checkbox. */
	public static function settingValue(kind:PluginSettingKind):PluginHookValue {
		return switch kind {
			case TextSetting(_): HookString;
			case CheckboxSetting(_): HookBool;
		};
	}

	/**
		The option that stores a settings field: the option prefix, then the
		field in snake case, so `showTime` of the plugin `recipe-cards` is
		`recipe_cards_show_time`. Renaming the field renames the option.
	**/
	public static function settingOptionName(pluginSlug:String, field:String):String {
		final snake = new StringBuf();
		for (index in 0...field.length) {
			final character = field.charAt(index);
			final lower = character.toLowerCase();
			if (character != lower) {
				snake.add("_");
			}
			snake.add(lower);
		}
		return optionPrefix(pluginSlug) + snake.toString();
	}

	/** The label of a settings field without `@:label`: its words, the first capitalized, so `showTime` reads "Show time". */
	public static function settingLabel(field:String):String {
		final words = new StringBuf();
		for (index in 0...field.length) {
			final character = field.charAt(index);
			final lower = character.toLowerCase();
			if (index == 0) {
				words.add(character.toUpperCase());
			} else if (character != lower) {
				words.add(" ");
				words.add(lower);
			} else {
				words.add(character);
			}
		}
		return words.toString();
	}

	/**
		The slug of a settings page. The first page listed takes the plugin
		slug; a further one adds the class name without a final `Settings`,
		in lowercase words joined by hyphens, so `AdvancedSettings` of the
		plugin `recipe-cards` is `recipe-cards-advanced`. Null when that
		name is empty.
	**/
	public static function settingsPageSlug(pluginSlug:String, className:String, first:Bool):Null<String> {
		if (first) {
			return pluginSlug;
		}
		final simple = className.substr(className.lastIndexOf(".") + 1);
		final stem = StringTools.endsWith(simple, "Settings") ? simple.substr(0, simple.length - "Settings".length) : simple;
		if (stem.length == 0) {
			return null;
		}
		final kebab = new StringBuf();
		for (index in 0...stem.length) {
			final character = stem.charAt(index);
			final lower = character.toLowerCase();
			if (index > 0 && character != lower) {
				kebab.add("-");
			}
			kebab.add(lower);
		}
		return pluginSlug + "-" + kebab.toString();
	}

	/** Text that WordPress prints as HTML (page titles, menu titles, field labels): 1 to 100 characters of a plain-text alphabet. */
	public static function validDisplayText(value:String):Bool {
		return StringTools.trim(value) == value && value.length > 0 && value.length <= 100 && whole(DISPLAY_TEXT, value);
	}

	/** Gutenberg's block name rule, `namespace/slug`. */
	public static function validBlockName(value:String):Bool {
		return whole(BLOCK_NAME, value);
	}

	/**
		The name after the slash that a block gets from its attributes class:
		the class name in lowercase words joined by hyphens. A word starts at a
		capital after a lowercase letter or a digit, and at the last capital
		of a run that a lowercase letter follows: `RecipeCard` is
		`recipe-card`, `FAQItem` is `faq-item`, `HTMLBlock` is `html-block`,
		and `Card2` is `card2`.
	**/
	public static function blockSlug(className:String):String {
		final words = new StringBuf();
		for (index in 0...className.length) {
			final character = className.charAt(index);
			final upper = character != character.toLowerCase();
			if (upper && index > 0) {
				final previous = className.charAt(index - 1);
				final next = index + 1 < className.length ? className.charAt(index + 1) : "";
				final previousLower = previous == previous.toLowerCase();
				final nextLower = next.length > 0 && next != next.toUpperCase();
				if (previousLower || nextLower) {
					words.add("-");
				}
			}
			words.add(character.toLowerCase());
		}
		return words.toString();
	}

	/**
		Whether WordPress 7.0 itself stores an option under this name, so a
		setting with it would overwrite core data: each option that
		`populate_options()` in `wp-admin/includes/schema.php` creates
		(`CORE_OPTIONS`), the other options core writes (`OTHER_CORE_OPTIONS`),
		and the names core builds from a variable part (`CORE_OPTION_PREFIXES`
		and `CORE_OPTION_SUFFIXES`).
	**/
	public static function coreOption(name:String):Bool {
		return CORE_OPTIONS.indexOf(name) >= 0
			|| OTHER_CORE_OPTIONS.indexOf(name) >= 0
			|| Lambda.exists(CORE_OPTION_PREFIXES, prefix -> StringTools.startsWith(name, prefix))
			|| Lambda.exists(CORE_OPTION_SUFFIXES, suffix -> StringTools.endsWith(name, suffix));
	}

	/** Options that WordPress 7.0 writes outside `populate_options()`, each with the file that writes or reads it. */
	static final OTHER_CORE_OPTIONS = [
		"widget_block", // wp-admin/includes/upgrade.php (wp_install_defaults)
		"auto_update_plugins", // wp-admin/plugins.php, a site option, which a single site stores as an option
		"auto_update_themes", // wp-admin/themes.php, wp-admin/includes/theme.php, a site option
		"sidebars_widgets", // wp-includes/widgets.php
		"recently_activated", // wp-admin/plugins.php
		"nav_menu_options", // wp-includes/nav-menu.php
		"theme_switched", // wp-includes/theme.php
		"current_theme", // wp-includes/theme.php
		"fresh_site", // wp-admin/includes/upgrade.php (wp_install)
		"db_upgraded", // wp-admin/includes/upgrade.php
		"can_compress_scripts", // wp-includes/script-loader.php
		"stylesheet_root", // wp-includes/theme.php
		"template_root", // wp-includes/theme.php
		"site_logo", // wp-includes/blocks/site-logo.php
		"recovery_keys" // wp-includes/class-wp-recovery-mode-key-service.php
	];

	/**
		Starts of option names that WordPress 7.0 builds: `widget_` and a
		widget's id base (`WP_Widget`, wp-includes/class-wp-widget.php), and
		`theme_mods_` and a theme's stylesheet (wp-includes/theme.php).
	**/
	static final CORE_OPTION_PREFIXES = ["widget_", "theme_mods_"];

	/**
		Ends of option names that WordPress 7.0 builds: the database table
		prefix and `user_roles`, where `WP_Roles` keeps the roles
		(wp-includes/class-wp-roles.php; the table prefix is each site's own
		configuration), and a taxonomy and `_children`, its term hierarchy
		(`_get_term_hierarchy`, wp-includes/taxonomy.php).
	**/
	static final CORE_OPTION_SUFFIXES = ["user_roles", "_children"];

	/**
		The options `populate_options()` creates in WordPress 7.0, in its
		order: the keys of its `$defaults` array, then `initial_db_version`,
		which it adds on a single site. Read from the pinned
		`docker.io/library/wordpress` 7.0 image that the WordPress lanes run.
	**/
	static final CORE_OPTIONS = [
		"siteurl",
		"home",
		"blogname",
		"blogdescription",
		"users_can_register",
		"admin_email",
		"start_of_week",
		"use_balanceTags",
		"use_smilies",
		"require_name_email",
		"comments_notify",
		"posts_per_rss",
		"rss_use_excerpt",
		"mailserver_url",
		"mailserver_login",
		"mailserver_pass",
		"mailserver_port",
		"default_category",
		"default_comment_status",
		"default_ping_status",
		"default_pingback_flag",
		"posts_per_page",
		"date_format",
		"time_format",
		"links_updated_date_format",
		"comment_moderation",
		"moderation_notify",
		"permalink_structure",
		"rewrite_rules",
		"hack_file",
		"blog_charset",
		"moderation_keys",
		"active_plugins",
		"category_base",
		"ping_sites",
		"comment_max_links",
		"gmt_offset",
		"default_email_category",
		"recently_edited",
		"template",
		"stylesheet",
		"comment_registration",
		"html_type",
		"use_trackback",
		"default_role",
		"db_version",
		"uploads_use_yearmonth_folders",
		"upload_path",
		"blog_public",
		"default_link_category",
		"show_on_front",
		"tag_base",
		"show_avatars",
		"avatar_rating",
		"upload_url_path",
		"thumbnail_size_w",
		"thumbnail_size_h",
		"thumbnail_crop",
		"medium_size_w",
		"medium_size_h",
		"avatar_default",
		"large_size_w",
		"large_size_h",
		"image_default_link_type",
		"image_default_size",
		"image_default_align",
		"close_comments_for_old_posts",
		"close_comments_days_old",
		"thread_comments",
		"thread_comments_depth",
		"page_comments",
		"comments_per_page",
		"default_comments_page",
		"comment_order",
		"sticky_posts",
		"widget_categories",
		"widget_text",
		"widget_rss",
		"uninstall_plugins",
		"timezone_string",
		"page_for_posts",
		"page_on_front",
		"default_post_format",
		"link_manager_enabled",
		"finished_splitting_shared_terms",
		"site_icon",
		"medium_large_size_w",
		"medium_large_size_h",
		"wp_page_for_privacy_policy",
		"show_comments_cookies_opt_in",
		"admin_email_lifespan",
		"disallowed_keys",
		"comment_previously_approved",
		"auto_plugin_theme_update_emails",
		"auto_update_core_dev",
		"auto_update_core_minor",
		"auto_update_core_major",
		"wp_force_deactivated_plugins",
		"wp_attachment_pages_enabled",
		"wp_notes_notify",
		"initial_db_version"
	];

	/**
		WordPress's own settings groups (`wp-admin/options.php` in WordPress
		7.0). `register_setting` adds an option to an existing group, and
		saving a page saves every option in its group, so a plugin page may
		not use one of these as its slug.
	**/
	public static function coreSettingsGroups():Array<String> {
		return [
			"general",
			"discussion",
			"media",
			"reading",
			"writing",
			"misc",
			"options",
			"privacy"
		];
	}
}

/** One part of a route path template, such as `/convert/{grams}`. */
enum RestTemplatePart {
	/** Literal text, matched as written (WordPress ignores case). */
	Literal(text:String);

	/** A path value, `{name}` or `{name:pattern}`; the pattern is null when the handler parameter's type gives it. */
	Value(name:String, pattern:Null<String>);
}

/** The result of reading one route path template. */
enum RestTemplateCheck {
	/** The parts, in path order. */
	ValidTemplate(parts:Array<RestTemplatePart>);

	/** Why the template is not valid, written to follow the word "path". */
	InvalidTemplate(reason:String);
}

/** The result of checking one route path against the rules of this profile. */
enum RestPathCheck {
	/** The named groups, in pattern order. */
	ValidPath(groups:Array<String>);

	/** Why the path is outside this profile, written to follow the word "path". */
	InvalidPath(reason:String);
}

/** WordPress REST route rules. */
final class RestRules {
	static final NAMESPACE = ~/^[a-z0-9]+(?:-[a-z0-9]+)*\/v[0-9]+$/;
	static final IDENTIFIER = ~/^[A-Za-z_][A-Za-z0-9_]*$/;
	static final IDENTIFIER_CHARACTER = ~/^[A-Za-z0-9_]$/;
	static final NAMED_GROUP = ~/^\(\?<[A-Za-z_]/;
	static final CAPABILITY = ~/^[a-z][a-z0-9_]*$/;
	static final OPTIONAL_GROUP = "makes a named group optional; every named group must capture whenever the route matches, so do not put it after |, under ?, * or {0, or inside (?!...) or (?<!...)";

	static final LITERAL = ~/^[A-Za-z0-9\/_.~-]$/;

	/** The pattern of an `Int` path value: digits. WordPress then checks the 32-bit range. */
	public static inline final INT_PATTERN = "\\d+";

	/** The pattern of a `String` path value: one path segment, any characters except `/`. */
	public static inline final STRING_PATTERN = "[^/]+";

	/**
		The vendors under which WordPress 7.0 registers its own REST routes
		(`wp/v2`, `oembed/1.0`, `wp-site-health/v1`, `wp-block-editor/v1`,
		`wp-abilities/v1`), found by reading its `register_rest_route` calls.
	**/
	public static final CORE_VENDORS:Array<String> = ["wp", "oembed", "wp-site-health", "wp-block-editor", "wp-abilities"];

	/** The batch route that WordPress 7.0 registers, `/batch/v1`. */
	public static inline final CORE_BATCH = "batch/v1";

	/**
		The meta capabilities that `map_meta_cap` in WordPress 7.0 checks for
		one object, whose ID it reads from the first argument. A REST
		permission check passes none, so WordPress reports `_doing_it_wrong`
		and refuses the request.
	**/
	public static final OBJECT_CAPABILITIES:Array<String> = [
		"remove_user",
		"promote_user",
		"edit_user",
		"delete_user",
		"delete_post",
		"delete_page",
		"edit_post",
		"edit_page",
		"read_post",
		"read_page",
		"publish_post",
		"edit_post_meta",
		"delete_post_meta",
		"add_post_meta",
		"edit_comment_meta",
		"delete_comment_meta",
		"add_comment_meta",
		"edit_term_meta",
		"delete_term_meta",
		"add_term_meta",
		"edit_user_meta",
		"delete_user_meta",
		"add_user_meta",
		"edit_comment",
		"edit_term",
		"delete_term",
		"assign_term",
		"activate_plugin",
		"deactivate_plugin",
		"resume_plugin",
		"resume_theme",
		"create_app_password",
		"list_app_passwords",
		"read_app_password",
		"edit_app_password",
		"delete_app_passwords",
		"delete_app_password",
		"edit_block_binding"
	];

	/** A plugin namespace: lowercase words joined by hyphens, a `/`, and a version such as `v1`, as in `todo/v1`. */
	public static function validNamespace(namespace:String):Bool {
		return PluginPlanRules.whole(NAMESPACE, namespace);
	}

	/**
		A route answer written as a Haxe type, with each record's fields in
		name order, such as `Null<{id:Int,tags:Array<String>}>`: what the plan
		says a handler returns. The private compile writes the real method's
		type the same way and compares the two; name order keeps the
		comparison free of the order in which a record's fields are listed.
	**/
	public static function responseSignature(response:PluginResponse, nullable:Bool):String {
		final written = switch response {
			case ResponseValue(type): (type : String);
			case ResponseList(item): "Array<" + responseSignature(item, false) + ">";
			case ResponseRecord(fields):
				final entries = [for (field in fields) field.name + ":" + responseSignature(field.type, false)];
				entries.sort((left, right) -> left < right ? -1 : left > right ? 1 : 0);
				"{" + entries.join(",") + "}";
		};
		return nullable ? "Null<" + written + ">" : written;
	}

	/** The namespace of a plugin that names none: its slug and the first version, as WordPress's REST handbook advises. */
	public static function defaultNamespace(pluginSlug:String):String {
		return pluginSlug + "/v1";
	}

	/**
		A namespace in which WordPress 7.0 registers its own routes: one of
		`CORE_VENDORS`, or `batch/v1`. A plugin route there would sit beside
		core's routes, and WordPress calls the first route that matches a
		request. Other `wp-` names, such as `wp-mail-smtp/v1`, are allowed: a
		later WordPress release could still take one.
	**/
	public static function coreNamespace(namespace:String):Bool {
		return CORE_VENDORS.indexOf(namespace.split("/")[0]) >= 0 || namespace == CORE_BATCH;
	}

	/**
		Why a capability name may not guard a route, or null: one that every
		user has, one that no user has, or one that needs an object ID.
	**/
	public static function refusedCapability(name:String):Null<String> {
		if (name == "exist") {
			return "every user has it, so the route would be public; use Public";
		}
		if (name == "do_not_allow") {
			return "no user has it, so nobody could call the route";
		}
		if (OBJECT_CAPABILITIES.indexOf(name) >= 0) {
			return "WordPress checks it for one object, whose ID a route's permission check does not pass, so the check always fails";
		}
		return null;
	}

	/**
		Read a route path template such as `/todos/{id}` or
		`/greetings/{name:[a-z-]+}`. Text outside braces is literal, in the
		alphabet of letters, digits, `/`, `-`, `_`, `.`, and `~`. A value is
		`{name}`, whose pattern the handler parameter's type gives, or
		`{name:pattern}` with a PCRE pattern that may not name a group.
	**/
	public static function template(path:String):RestTemplateCheck {
		if (!StringTools.startsWith(path, "/")) {
			return InvalidTemplate("must start with /");
		}
		final parts:Array<RestTemplatePart> = [];
		final names:Array<String> = [];
		var literal = new StringBuf();
		var index = 0;
		while (index < path.length) {
			final character = path.charAt(index);
			if (character == "{") {
				var end = index + 1;
				while (end < path.length && IDENTIFIER_CHARACTER.match(path.charAt(end))) {
					end++;
				}
				final name = path.substring(index + 1, end);
				if (!PluginPlanRules.whole(IDENTIFIER, name)) {
					return InvalidTemplate("has { without a value name; write {name} or {name:pattern}, with a Haxe identifier as the name");
				}
				if (end >= path.length) {
					return InvalidTemplate("leaves {" + name + " open; close it with }");
				}
				if (path.charAt(end) != "}" && path.charAt(end) != ":") {
					return InvalidTemplate("has `"
						+ path.charAt(end)
						+ "` in {"
						+ name
						+ "...}; write {name} or {name:pattern}, with a Haxe identifier as the name");
				}
				if (names.indexOf(name) >= 0) {
					return InvalidTemplate("names {" + name + "} twice");
				}
				names.push(name);
				var pattern:Null<String> = null;
				if (path.charAt(end) == ":") {
					final close = patternEnd(path, end + 1);
					if (close < 0) {
						return InvalidTemplate("leaves {" + name + ": open; close the pattern with }");
					}
					pattern = path.substring(end + 1, close);
					if (pattern.length == 0) {
						return InvalidTemplate("gives {" + name + ":} an empty pattern; write {" + name + "} for the pattern of its type");
					}
					final problem = patternProblem(pattern);
					if (problem != null) {
						return InvalidTemplate("gives {" + name + "} a pattern that " + problem);
					}
					end = close;
				}
				if (literal.length > 0) {
					parts.push(Literal(literal.toString()));
					literal = new StringBuf();
				}
				parts.push(Value(name, pattern));
				index = end + 1;
				continue;
			}
			if (character == "}") {
				return InvalidTemplate("has } without {");
			}
			if (!LITERAL.match(character)) {
				return InvalidTemplate("has `"
					+ character
					+ "` outside braces; text outside braces is literal and uses letters, digits, /, -, _, . and ~, so write a pattern as {name:pattern}");
			}
			literal.add(character);
			index++;
		}
		if (literal.length > 0) {
			parts.push(Literal(literal.toString()));
		}
		return ValidTemplate(parts);
	}

	/**
		The route pattern WordPress receives for a template: literal text with
		`.` escaped, and each value as a named group with its own pattern or
		the one `typePattern` gives for its name.
	**/
	public static function pattern(parts:Array<RestTemplatePart>, typePattern:String->String):String {
		final route = new StringBuf();
		for (part in parts) {
			switch part {
				case Literal(text):
					route.add(text.split(".").join("\\."));
				case Value(name, own):
					route.add("(?P<" + name + ">" + (own == null ? typePattern(name) : own) + ")");
			}
		}
		return route.toString();
	}

	/**
		Why a value's pattern cannot stand on its own as one group, or null:
		it must close every group and character class it opens, so that it
		cannot end the value's group early, and it may not name a group
		(`(?P<x>`, `(?<x>`, `(?'x'`), because the value is the group.
		Lookbehinds, `(?<=` and `(?<!`, are ordinary groups.
	**/
	static function patternProblem(pattern:String):Null<String> {
		var depth = 0;
		var inClass = false;
		var index = 0;
		while (index < pattern.length) {
			final character = pattern.charAt(index);
			if (character == "\\") {
				index += 2;
				continue;
			}
			if (inClass) {
				if (character == "]") {
					inClass = false;
				}
				index++;
				continue;
			}
			switch character {
				case "[":
					inClass = true;
					// A ] right after [ or [^ is a literal member of the class.
					if (pattern.charAt(index + 1) == "^") {
						index++;
					}
					if (pattern.charAt(index + 1) == "]") {
						index++;
					}
				case "(":
					final rest = pattern.substr(index);
					if (StringTools.startsWith(rest, "(?P<") || StringTools.startsWith(rest, "(?'") || NAMED_GROUP.match(rest)) {
						return "names a group; the value is the group, so use (?:...) inside it";
					}
					depth++;
				case ")":
					depth--;
					if (depth < 0) {
						return "closes a group that it did not open, which would end the value early";
					}
				case _:
			}
			index++;
		}
		if (inClass) {
			return "leaves a character class open";
		}
		if (depth != 0) {
			return "leaves a group open";
		}
		return null;
	}

	/** The index of the `}` that ends a value pattern starting at `start`, or -1; braces of quantifiers nest, and escapes and classes do not count. */
	static function patternEnd(path:String, start:Int):Int {
		var depth = 0;
		var inClass = false;
		var index = start;
		while (index < path.length) {
			final character = path.charAt(index);
			if (character == "\\") {
				index += 2;
				continue;
			}
			if (inClass) {
				if (character == "]") {
					inClass = false;
				}
			} else if (character == "[") {
				inClass = true;
				// A ] right after [ or [^ is a literal member of the class.
				if (path.charAt(index + 1) == "^") {
					index++;
				}
				if (path.charAt(index + 1) == "]") {
					index++;
				}
			} else if (character == "{") {
				depth++;
			} else if (character == "}") {
				if (depth == 0) {
					return index;
				}
				depth--;
			}
			index++;
		}
		return -1;
	}

	/** A capability name of lowercase letters, digits, and underscores, such as `edit_posts`. */
	public static function validCapability(name:String):Bool {
		return PluginPlanRules.whole(CAPABILITY, name);
	}

	/**
		The key under which WordPress stores and matches a checked route:
		`'/' . $namespace . '/' . trim( $path, '/' )`, matched with the `i` flag.
		Letters outside escapes are lowercased, and the names of named groups
		are left out, so two routes that match the same requests get the same
		key: WordPress calls only the first.
	**/
	public static function routeKey(namespace:String, path:String):String {
		final full = "/" + namespace + path;
		final key = new StringBuf();
		var escaped = false;
		var index = 0;
		while (index < full.length) {
			final character = full.charAt(index);
			if (!escaped && StringTools.startsWith(full.substr(index), "(?P<")) {
				final end = full.indexOf(">", index);
				if (end > index) {
					key.add("(?P<>");
					index = end + 1;
					continue;
				}
			}
			key.add(escaped ? character : character.toLowerCase());
			escaped = !escaped && character == "\\";
			index++;
		}
		return key.toString();
	}

	/**
		Check a route pattern and return its named groups. WordPress matches the
		pattern with `preg_match( '@^' . $route . '$@i', ... )` and passes each
		named group to the route as the parameter of the same name. This admits
		a subset of PCRE in which the groups found here are exactly the groups
		PCRE captures on every match: plain, `(?:...)`, and lookaround groups,
		character classes without POSIX names, and no `\Q...\E`, comments, inline
		flags, or verbs.
	**/
	public static function check(path:String):RestPathCheck {
		if (path.length < 2 || path.length > 240 || !StringTools.startsWith(path, "/")) {
			return InvalidPath("must start with / and hold 2 to 240 characters");
		}
		if (StringTools.startsWith(path, "//") || StringTools.endsWith(path, "/")) {
			return InvalidPath("must not start with // or end with /; WordPress removes those slashes when it registers the route");
		}
		for (index in 0...path.length) {
			final code = path.charCodeAt(index);
			if (code <= 32 || code >= 127) {
				return InvalidPath("must use printable ASCII without spaces");
			}
			if (code == "@".code) {
				return InvalidPath("must not contain @: WordPress uses @ to delimit the route pattern");
			}
		}
		final groups:Array<String> = [];
		// One frame per open group. The first frame is the whole pattern.
		final frames:Array<RestPathFrame> = [new RestPathFrame(false, false)];
		var index = 0;
		var inClass = false;
		while (index < path.length) {
			final character = path.charAt(index);
			final rest = path.substr(index);
			if (character == "\\") {
				if (index + 1 >= path.length) {
					return InvalidPath("must not end with a lone backslash");
				}
				if (rest.charAt(1) == "Q" || rest.charAt(1) == "E") {
					return InvalidPath("must not quote text with \\Q...\\E; escape each character instead");
				}
				index += 2;
				continue;
			}
			if (inClass) {
				if (character == "[" && rest.length > 1 && ":.=".indexOf(rest.charAt(1)) >= 0) {
					return InvalidPath("must not use POSIX classes such as [:alpha:]; list the characters instead");
				}
				if (character == "]") {
					inClass = false;
				}
				index++;
				continue;
			}
			switch character {
				case "[":
					inClass = true;
					index++;
					// A ] right after [ or [^ is a literal member of the class.
					if (path.charAt(index) == "^") {
						index++;
					}
					if (path.charAt(index) == "]") {
						index++;
					}
				case "(":
					if (StringTools.startsWith(rest, "(?P<")) {
						final end = path.indexOf(">", index + 4);
						final name = end < 0 ? "" : path.substring(index + 4, end);
						if (!IDENTIFIER.match(name)) {
							return InvalidPath("group names must be identifiers, as in (?P<id>\\d+)");
						}
						if (groups.indexOf(name) >= 0) {
							return InvalidPath("names the group " + name + " twice");
						}
						groups.push(name);
						frames.push(new RestPathFrame(true, false));
						index = end + 1;
					} else if (StringTools.startsWith(rest, "(?:") || StringTools.startsWith(rest, "(?=")) {
						frames.push(new RestPathFrame(false, false));
						index += 3;
					} else if (StringTools.startsWith(rest, "(?<=")) {
						frames.push(new RestPathFrame(false, false));
						index += 4;
					} else if (StringTools.startsWith(rest, "(?!")) {
						frames.push(new RestPathFrame(false, true));
						index += 3;
					} else if (StringTools.startsWith(rest, "(?<!")) {
						frames.push(new RestPathFrame(false, true));
						index += 4;
					} else if (StringTools.startsWith(rest, "(?") || StringTools.startsWith(rest, "(*")) {
						return InvalidPath("may use only (?P<name>...), (...), (?:...), and lookaround groups");
					} else {
						frames.push(new RestPathFrame(false, false));
						index++;
					}
				case ")":
					final frame = frames.pop();
					if (frame == null || frames.length == 0) {
						return InvalidPath("closes a group that it never opened");
					}
					index++;
					final quantifier = path.substr(index);
					final optional = StringTools.startsWith(quantifier, "?")
						|| StringTools.startsWith(quantifier, "*")
						|| StringTools.startsWith(quantifier, "{0")
						|| StringTools.startsWith(quantifier, "{,");
					final holdsNamed = frame.named || frame.containsNamed;
					if (holdsNamed && (optional || frame.negative)) {
						return InvalidPath(OPTIONAL_GROUP);
					}
					if (frame.alternation && frame.containsNamed) {
						return InvalidPath(OPTIONAL_GROUP);
					}
					if (holdsNamed) {
						frames[frames.length - 1].containsNamed = true;
					}
				case "|":
					frames[frames.length - 1].alternation = true;
					index++;
				case _:
					index++;
			}
		}
		if (inClass) {
			return InvalidPath("leaves a character class open");
		}
		if (frames.length != 1) {
			return InvalidPath("leaves a group open");
		}
		if (frames[0].alternation && frames[0].containsNamed) {
			return InvalidPath(OPTIONAL_GROUP);
		}
		return ValidPath(groups);
	}
}

/** One open group while `RestRules.check` scans a route pattern. */
private final class RestPathFrame {
	public final named:Bool;
	public final negative:Bool;
	public var containsNamed = false;
	public var alternation = false;

	public function new(named:Bool, negative:Bool) {
		this.named = named;
		this.negative = negative;
	}
}
