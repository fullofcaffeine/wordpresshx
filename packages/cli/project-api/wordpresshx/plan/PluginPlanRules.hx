package wordpresshx.plan;

import wordpresshx.plan.PluginPlan;
import wordpresshx.plan.PluginPlanCodec.PlanCodec;
import wordpresshx.plan.PluginPlanCodec.PlanJson;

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

	/**
		The longest post type name that WordPress registers. It comes before
		`POST_TYPE`, which reads it: an editor's usages request types the
		macro's modules without inlining, and the macro interpreter then sets
		the statics in the order they are declared.
	**/
	public static inline final MAX_POST_TYPE = 20;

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
	static final EDITOR_PLUGIN_NAME = ~/^[a-z][a-z0-9]*(?:-[a-z0-9]+)+$/;
	static final POST_TYPE = new EReg("^[a-z][a-z0-9_]{0," + (MAX_POST_TYPE - 1) + "}$", "");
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

	/** The longest option name that WordPress stores: `option_name` is a `varchar(191)` column. */
	public static inline final MAX_OPTION_NAME = 191;

	/** An option the plugin owns: lowercase letters, digits, and underscores after its prefix, at most `MAX_OPTION_NAME` characters. */
	public static function validOptionName(name:String, prefix:String):Bool {
		return whole(OPTION_NAME, name)
			&& StringTools.startsWith(name, prefix)
			&& name.length > prefix.length
			&& name.length <= MAX_OPTION_NAME;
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

	/** The most characters of text that WordPress prints as HTML, such as a page title or a field label. */
	public static inline final MAX_DISPLAY_TEXT = 100;

	/** Text that WordPress prints as HTML (page titles, menu titles, field labels): 1 to `MAX_DISPLAY_TEXT` characters of a plain-text alphabet. */
	public static function validDisplayText(value:String):Bool {
		return StringTools.trim(value) == value && value.length > 0 && value.length <= MAX_DISPLAY_TEXT && whole(DISPLAY_TEXT, value);
	}

	/**
		Why a loader's result cannot be a markup function's parameter, or
		null when it can. reflaxe.php takes a record whose fields are String,
		Int, Bool, or enum abstracts over String or Int (a REST answer's
		scalar values), and an Array of such records. Nested records, arrays
		inside records, and a whole result that is a scalar or an enum are
		refused, as reflaxe.php refuses them as parameters. So is an
		`Array<String>`: reflaxe.php declares that parameter without the
		PHPDoc value type that the plugin's PHPStan gate requires.
	**/
	public static function markupValue(result:PluginResponse):Null<String> {
		return switch result {
			case ResponseRecord(fields): flatRecord(fields);
			case ResponseList(ResponseRecord(fields)): flatRecord(fields);
			case ResponseList(ResponseValue(HookString)): "an Array holds records, and an Array<String> is not supported yet: return an Array of records, such as Array<{final title:String;}>";
			case ResponseList(_): "an Array holds records";
			case ResponseValue(_) | ResponseStringEnum(_) | ResponseIntEnum(_): "a loader returns a record or an Array";
		};
	}

	static function flatRecord(fields:Array<PluginResponseField>):Null<String> {
		for (field in fields) {
			switch field.type {
				case ResponseValue(HookString | HookInt | HookBool) | ResponseStringEnum(_) | ResponseIntEnum(_):
				case ResponseValue(_) | ResponseRecord(_) | ResponseList(_):
					return "field " + field.name + " of a record is a record or an Array, and a record holds String, Int, Bool, and enum abstract values";
			}
		}
		return null;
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
		and `Card2` is `card2`. A plural acronym splits before its last
		capital (`PDFs` is `pd-fs`), and other characters stay, so `My_Card`
		is `my_-card`, which is not a valid name: give such a block a `name`.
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
		A valid block name to suggest when the derived one is not: the plugin
		slug, or `my-` and the slug when the slug does not start with a
		letter, then the class name's words with every other character as a
		hyphen, starting with a letter. `My_Card` in `2fa-tools` suggests
		`my-2fa-tools/my-card`.
	**/
	public static function suggestedBlockName(slug:String, className:String):String {
		final namespace = ~/^[a-z]/.match(slug) ? slug : "my-" + slug;
		var local = ~/-+/g.replace(~/[^a-z0-9-]/g.replace(blockSlug(className), "-"), "-");
		local = ~/^[^a-z]+|-+$/g.replace(local, "");
		final name = namespace + "/" + (local.length == 0 ? "block" : local);
		return validBlockName(name) ? name : namespace + "/block";
	}

	/**
		A sidebar's name in WordPress's editor plugin registry, which is also
		the name of its sidebar: lowercase words of letters and digits joined
		by hyphens, at least two, starting with a letter, as
		`wordpress.hx.gutenberg.editor.PluginName` requires. WordPress's own
		rule (`registerPlugin` in @wordpress/plugins) accepts one word too; two
		keep the name apart from other plugins' sidebars.
	**/
	public static function validEditorPluginName(value:String):Bool {
		return whole(EDITOR_PLUGIN_NAME, value);
	}

	/** The sidebar name derived from the plugin slug and the class of its view: `todo-readiness` and `Runway` give `todo-readiness-runway`. */
	public static function editorPluginName(slug:String, className:String):String {
		return slug + "-" + blockSlug(className);
	}

	/**
		A valid sidebar name to suggest when the derived one is not: the
		suggested block name for the same slug and class with a hyphen in place
		of the slash.
	**/
	public static function suggestedEditorPluginName(slug:String, className:String):String {
		return StringTools.replace(suggestedBlockName(slug, className), "/", "-");
	}

	/** A post type name as WordPress's `register_post_type` accepts it: a lowercase letter, then up to 19 lowercase letters, digits or underscores. */
	public static function validPostType(value:String):Bool {
		return whole(POST_TYPE, value);
	}

	/** The longest sidebar title. */
	public static inline final MAX_SIDEBAR_TITLE = 100;

	/**
		A sidebar title: 1 to 100 characters without control characters or
		spaces at either end. The editor script shows it translated through
		`__` with the plugin's text domain, in the sidebar's header and its
		entry in the Options menu.
	**/
	public static function validSidebarTitle(value:String):Bool {
		if (value.length == 0 || value.length > MAX_SIDEBAR_TITLE || StringTools.trim(value) != value) {
			return false;
		}
		for (index in 0...value.length) {
			final code = StringTools.fastCodeAt(value, index);
			if (code < 0x20 || code == 0x7f) {
				return false;
			}
		}
		return true;
	}

	/**
		Whether WordPress 7.0 itself uses an option of this name, so that a
		setting with it would overwrite core data when its page is saved and
		delete it when the plugin is deleted: each name that WordPress names
		literally in its own source (`CoreOptions`, generated from the pinned
		WordPress 7.0 image), each name it reads through a property
		(`PROPERTY_OPTIONS`), and the names it builds from a variable part
		(`CORE_OPTION_PREFIXES` and `CORE_OPTION_SUFFIXES`). The comparison
		ignores case, as the options table's collation does on MySQL and
		MariaDB, so `wplang` matches core's `WPLANG`.

		A name that core builds another way, or that a later WordPress
		release adds, is not covered.
	**/
	public static function coreOption(name:String):Bool {
		final lower = name.toLowerCase();
		return Lambda.exists(CoreOptions.NAMES, core -> core.toLowerCase() == lower)
			|| PROPERTY_OPTIONS.indexOf(lower) >= 0
			|| coreOptionStart(name) != null
			|| Lambda.exists(CORE_OPTION_SUFFIXES, suffix -> StringTools.endsWith(lower, suffix));
	}

	/**
		The start of `name`, ignoring case, from which WordPress 7.0 builds
		option names of its own (`CORE_OPTION_PREFIXES`), or null. When the
		plugin's option prefix has one, every option of the plugin has it.
	**/
	public static function coreOptionStart(name:String):Null<String> {
		final lower = name.toLowerCase();
		return Lambda.find(CORE_OPTION_PREFIXES, prefix -> StringTools.startsWith(lower, prefix));
	}

	/**
		Options that WordPress 7.0 reads through a property, which
		`CoreOptions` cannot see: `WP_Recovery_Mode_Key_Service` keeps its
		keys in `$this->option_name` (wp-includes/class-wp-recovery-mode-key-service.php).
	**/
	static final PROPERTY_OPTIONS = ["recovery_keys"];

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

	/** The first rule of a template that the path breaks. */
	InvalidTemplate(problem:RestTemplateProblem);
}

/** A rule of a route path template that a path breaks; `RestRules.template` checks them in path order. */
enum RestTemplateProblem {
	/** The path does not start with `/`. */
	NoLeadingSlash;

	/** A `{` is not followed by a value name. */
	ValueWithoutName;

	/** `{name` reaches the end of the path. */
	UnclosedValue(name:String);

	/** `{name` is followed by `character`, which is neither `}` nor `:`. */
	ValueCharacter(name:String, character:String);

	/** Two values have the name `name`. */
	ValueTwice(name:String);

	/** No `}` closes the pattern of `{name:`. */
	UnclosedPattern(name:String);

	/** `{name:}` has an empty pattern. */
	EmptyPattern(name:String);

	/** The pattern of `{name:...}` cannot stand on its own as the value's group. */
	PatternProblem(name:String, problem:RestPatternProblem);

	/** A `}` without a `{` before it. */
	CloseWithoutOpen;

	/** `character`, outside braces, is not in the alphabet of literal text. */
	LiteralCharacter(character:String);
}

/** Why a value's own pattern cannot stand on its own as the value's group. */
enum RestPatternProblem {
	/** It uses `\c`, which PCRE reads together with the next character as one control character. */
	ControlEscape;

	/** It names a group, which starts with `opening`, such as `(?P<digits>`; the value is itself the group. */
	NamedGroup(opening:String);

	/** It closes a group that it did not open, which would end the value early. */
	UnopenedGroup;

	/** It leaves a character class open. */
	OpenClass;

	/** It leaves a group open. */
	OpenGroup;
}

/** The result of checking one route path against the rules of this profile. */
enum RestPathCheck {
	/** The named groups, in pattern order. */
	ValidPath(groups:Array<String>);

	/** The first rule that the path breaks; `RestRules.pathReason` words it to follow the word "path". */
	InvalidPath(problem:RestPathProblem);
}

/** A rule of a route path, the regular expression that WordPress matches, that a path breaks. */
enum RestPathProblem {
	/** It does not start with `/`, or it holds fewer than 2 or more than 240 characters. */
	PathLength;

	/** It starts with `//` or ends with `/`, which WordPress removes when it registers the route. */
	EdgeSlash;

	/** It holds `character`, a space or a character outside printable ASCII. */
	NotPrintable(character:String);

	/** It holds `@`, which WordPress uses to delimit the route pattern. */
	AtSign;

	/** It ends with a backslash that escapes nothing. */
	LoneBackslash;

	/** It quotes text with `\Q...\E`. */
	QuotedText;

	/** It uses `\c`, which PCRE reads together with the next character as one control character. */
	PathControlEscape;

	/** It uses a POSIX class, such as `[:alpha:]`. */
	PosixClass;

	/** A named group's name is not an identifier. */
	GroupName;

	/** It names the group `name` twice. */
	GroupTwice(name:String);

	/** It opens a group, starting with `opening`, other than `(?P<name>...)`, `(...)`, `(?:...)` and the lookaround groups. */
	GroupKind(opening:String);

	/** It closes a group that it never opened. */
	PathUnopenedGroup;

	/** A named group may not capture on every match: after `|`, under `?`, `*` or `{0`, or inside a negative lookaround. */
	OptionalGroup;

	/** It leaves a character class open. */
	PathOpenClass;

	/** It leaves a group open. */
	PathOpenGroup;
}

/** Why a capability may not guard a route. */
enum RestCapabilityRefusal {
	/** `exist`: every user has it, so the route would be public. */
	EveryUser;

	/** `do_not_allow`: no user has it, so nobody could call the route. */
	NoUser;

	/** A meta capability that WordPress checks for one object, whose ID a route's permission check does not pass, so the check always fails. */
	ObjectCapability;

	/** A meta capability that WordPress checks for one object, and as the primitive capability `primitive` without one. */
	PrimitiveWithoutObject(primitive:String);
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
	static final CONTROL_ESCAPE = "\\c, which PCRE reads together with the next character as one control character, so the ( of \\c( opens no group; write the character as \\xHH";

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
		The meta capabilities that `map_meta_cap` in WordPress 7.0
		(wp-includes/capabilities.php) checks for one object, whose ID it
		reads from the first argument, and that always fail without one. A
		REST permission check passes none, so WordPress refuses the request,
		for most of them with `_doing_it_wrong`. The last six are the meta
		capabilities of the `wp_block` and `wp_template` post types
		(`capability_type` `block` and `template`, `map_meta_cap` true, in
		wp-includes/post.php), which `get_post_type_capabilities` records for
		`map_meta_cap` to read as `edit_post`, `read_post`, and `delete_post`.
		The core post types not named here have the `post` capability type,
		or capabilities of their own that are primitive.
	**/
	public static final OBJECT_CAPABILITIES:Array<String> = [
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
		"edit_block_binding",
		"edit_block",
		"read_block",
		"delete_block",
		"edit_template",
		"read_template",
		"delete_template"
	];

	/**
		The meta capabilities that `map_meta_cap` in WordPress 7.0 checks for
		one object, but maps to a primitive capability when it gets no object
		ID: each to the primitive capability that a route should check
		instead. Without an ID, `remove_user`, `promote_user`, `edit_user`,
		and `delete_user` become the plural primitive, `activate_plugin` and
		`deactivate_plugin` `activate_plugins`, and `resume_plugin` and
		`resume_theme` the plural primitive. The six application password
		capabilities check `edit_user` for the user in the first argument,
		which they read without testing that it exists (a PHP warning), and
		`edit_user` without one is `edit_users`.
	**/
	public static final PRIMITIVE_CAPABILITIES:Map<String, String> = [
		"remove_user" => "remove_users",
		"promote_user" => "promote_users",
		"edit_user" => "edit_users",
		"delete_user" => "delete_users",
		"activate_plugin" => "activate_plugins",
		"deactivate_plugin" => "activate_plugins",
		"resume_plugin" => "resume_plugins",
		"resume_theme" => "resume_themes",
		"create_app_password" => "edit_users",
		"list_app_passwords" => "edit_users",
		"read_app_password" => "edit_users",
		"edit_app_password" => "edit_users",
		"delete_app_passwords" => "edit_users",
		"delete_app_password" => "edit_users"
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
		An enum abstract is its value type and its constants, such as
		`String in ["light","dark"]`: each string as JSON writes it, with
		`;` as `\u003b`, because `;` separates the entries of the define that
		carries the signatures to the private compile.
	**/
	public static function responseSignature(response:PluginResponse, nullable:Bool):String {
		final written = switch response {
			case ResponseValue(type): (type : String);
			case ResponseStringEnum(values):
				"String in " + PlanCodec.print(PlanArray([for (value in values) PlanString(value)])).split(";").join("\\u003b");
			case ResponseIntEnum(values): "Int in [" + values.join(",") + "]";
			case ResponseList(item): "Array<" + responseSignature(item, false) + ">";
			case ResponseRecord(fields):
				final entries = [for (field in fields) field.name + ":" + responseSignature(field.type, false)];
				entries.sort((left, right) -> left < right ? -1 : left > right ? 1 : 0);
				"{" + entries.join(",") + "}";
		};
		return nullable ? "Null<" + written + ">" : written;
	}

	/**
		A route's JSON body record written as `responseSignature` writes a
		record, with `?` before each optional field, such as
		`{done:Bool,?note:String,title:String}`: what the plan says the
		handler's `body` parameter takes. The private compile writes the real
		parameter's type the same way and compares the two.
	**/
	public static function bodySignature(fields:Array<PluginBodyField>):String {
		final entries = [
			for (field in fields)
				(field.optional ? "?" : "") + field.name + ":" + responseSignature(field.type, false)
		];
		entries.sort((left, right) -> {
			final leftName = StringTools.startsWith(left, "?") ? left.substr(1) : left;
			final rightName = StringTools.startsWith(right, "?") ? right.substr(1) : right;
			return leftName < rightName ? -1 : leftName > rightName ? 1 : 0;
		});
		return "{" + entries.join(",") + "}";
	}

	/**
		A route's query values record written as `bodySignature` writes a
		body, with `=` and its default as JSON after each field that has one,
		such as `{?done:Bool,page:Int=1,text:String}`: what the plan says the
		handler's `query` parameter takes. The private compile writes the real
		parameter's type the same way and compares the two. A string default
		has `;` written as `;`, as in `responseSignature`.
	**/
	public static function querySignature(fields:Array<PluginQueryField>):String {
		final sorted = fields.copy();
		sorted.sort((left, right) -> left.name < right.name ? -1 : left.name > right.name ? 1 : 0);
		return "{" + [
			for (field in sorted)
				switch field.presence {
					case QueryRequired:
						field.name + ":" + responseSignature(field.type, false);
					case QueryOptional:
						"?" + field.name + ":" + responseSignature(field.type, false);
					case QueryDefault(value):
						field.name + ":" + responseSignature(field.type, false) + "=" + defaultSignature(value);
				}
		].join(",") + "}";
	}

	static function defaultSignature(value:PluginQueryDefault):String {
		return switch value {
			case DefaultString(text): PlanCodec.print(PlanString(text)).split(";").join("\\u003b");
			case DefaultInt(number): Std.string(number);
			case DefaultBool(flag): flag ? "true" : "false";
		};
	}

	/**
		Whether WordPress reads a query value of this name itself, so that a
		route's query field may not have it: `rest_route`, which names the
		route when the site has no pretty permalinks, and every name that
		starts with `_`, such as `_method`, `_wpnonce`, `_envelope`, `_jsonp`,
		`_embed`, `_fields` and `_locale` in WordPress 7.0, which a later
		release may add to.
	**/
	public static function reservedQueryName(name:String):Bool {
		return name == "rest_route" || StringTools.startsWith(name, "_");
	}

	/** Whether a query field's type is one that a query string carries: a `String`, `Int` or `Bool`, or an enum abstract over `String` or `Int`. */
	public static function queryValueType(type:PluginResponse):Bool {
		return switch type {
			case ResponseValue(HookString | HookInt | HookBool) | ResponseStringEnum(_) | ResponseIntEnum(_): true;
			case ResponseValue(_) | ResponseRecord(_) | ResponseList(_): false;
		};
	}

	/** Whether a query default is a value of the field's type: for an enum abstract, one of its constants' values. */
	public static function queryDefaultFits(type:PluginResponse, value:PluginQueryDefault):Bool {
		return switch [type, value] {
			case [ResponseValue(HookString), DefaultString(_)]: true;
			case [ResponseValue(HookInt), DefaultInt(_)]: true;
			case [ResponseValue(HookBool), DefaultBool(_)]: true;
			case [ResponseStringEnum(values), DefaultString(text)]: values.indexOf(text) >= 0;
			case [ResponseIntEnum(values), DefaultInt(number)]: values.indexOf(number) >= 0;
			case _: false;
		};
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
	public static function capabilityRefusal(name:String):Null<RestCapabilityRefusal> {
		if (name == "exist") {
			return EveryUser;
		}
		if (name == "do_not_allow") {
			return NoUser;
		}
		if (OBJECT_CAPABILITIES.indexOf(name) >= 0) {
			return ObjectCapability;
		}
		final primitive = PRIMITIVE_CAPABILITIES.get(name);
		return primitive == null ? null : PrimitiveWithoutObject(primitive);
	}

	/** `capabilityRefusal` in words that follow "is refused: ", or null. */
	public static function refusedCapability(name:String):Null<String> {
		return switch capabilityRefusal(name) {
			case null: null;
			case EveryUser: "every user has it, so the route would be public; use Public";
			case NoUser: "no user has it, so nobody could call the route";
			case ObjectCapability:
				"WordPress checks it for one object, whose ID a route's permission check does not pass, so the check always fails";
			case PrimitiveWithoutObject(primitive):
				"WordPress checks it for one object, whose ID a route's permission check does not pass; without one it checks the primitive capability "
				+ primitive
				+ ", so require "
				+ primitive
				+ " instead";
		};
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
			return InvalidTemplate(NoLeadingSlash);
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
					return InvalidTemplate(ValueWithoutName);
				}
				if (end >= path.length) {
					return InvalidTemplate(UnclosedValue(name));
				}
				if (path.charAt(end) != "}" && path.charAt(end) != ":") {
					return InvalidTemplate(ValueCharacter(name, path.charAt(end)));
				}
				if (names.indexOf(name) >= 0) {
					return InvalidTemplate(ValueTwice(name));
				}
				names.push(name);
				var pattern:Null<String> = null;
				if (path.charAt(end) == ":") {
					final close = patternEnd(path, end + 1);
					if (close < 0) {
						return InvalidTemplate(UnclosedPattern(name));
					}
					pattern = path.substring(end + 1, close);
					if (pattern.length == 0) {
						return InvalidTemplate(EmptyPattern(name));
					}
					final problem = patternProblem(pattern);
					if (problem != null) {
						return InvalidTemplate(PatternProblem(name, problem));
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
				return InvalidTemplate(CloseWithoutOpen);
			}
			if (!LITERAL.match(character)) {
				return InvalidTemplate(LiteralCharacter(character));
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
		Lookbehinds, `(?<=` and `(?<!`, are ordinary groups. It may not use
		`\c`, which PCRE reads with the character after it as one control
		character, so `\c(` would hide a `(` from this check.
	**/
	static function patternProblem(pattern:String):Null<RestPatternProblem> {
		var depth = 0;
		var inClass = false;
		var index = 0;
		while (index < pattern.length) {
			final character = pattern.charAt(index);
			if (character == "\\") {
				if (pattern.charAt(index + 1) == "c") {
					return ControlEscape;
				}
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
						// The group's opening up to the end of its name: `(?P<digits>`, `(?<digits>` or `(?'digits'`.
						final close = StringTools.startsWith(rest, "(?'") ? rest.indexOf("'", 3) : rest.indexOf(">");
						return NamedGroup(close < 0 ? rest.substr(0, 4) : rest.substr(0, close + 1));
					}
					depth++;
				case ")":
					depth--;
					if (depth < 0) {
						return UnopenedGroup;
					}
				case _:
			}
			index++;
		}
		if (inClass) {
			return OpenClass;
		}
		if (depth != 0) {
			return OpenGroup;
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

	/** `problem` in words that follow the word "path", as the plan reader reports a planned route. */
	public static function pathReason(problem:RestPathProblem):String {
		return switch problem {
			case PathLength: "must start with / and hold 2 to 240 characters";
			case EdgeSlash: "must not start with // or end with /; WordPress removes those slashes when it registers the route";
			case NotPrintable(_): "must use printable ASCII without spaces";
			case AtSign: "must not contain @: WordPress uses @ to delimit the route pattern";
			case LoneBackslash: "must not end with a lone backslash";
			case QuotedText: "must not quote text with \\Q...\\E; escape each character instead";
			case PathControlEscape: "must not use " + CONTROL_ESCAPE;
			case PosixClass: "must not use POSIX classes such as [:alpha:]; list the characters instead";
			case GroupName: "group names must be identifiers, as in (?P<id>\\d+)";
			case GroupTwice(name): "names the group " + name + " twice";
			case GroupKind(_): "may use only (?P<name>...), (...), (?:...), and lookaround groups";
			case PathUnopenedGroup: "closes a group that it never opened";
			case OptionalGroup: OPTIONAL_GROUP;
			case PathOpenClass: "leaves a character class open";
			case PathOpenGroup: "leaves a group open";
		};
	}

	/**
		Check a route pattern and return its named groups. WordPress matches the
		pattern with `preg_match( '@^' . $route . '$@i', ... )` and passes each
		named group to the route as the parameter of the same name. This admits
		a subset of PCRE in which the groups found here are exactly the groups
		PCRE captures on every match: plain, `(?:...)`, and lookaround groups,
		character classes without POSIX names, and no `\Q...\E`, comments, inline
		flags, `\c` control escapes, or verbs.
	**/
	public static function check(path:String):RestPathCheck {
		if (path.length < 2 || path.length > 240 || !StringTools.startsWith(path, "/")) {
			return InvalidPath(PathLength);
		}
		if (StringTools.startsWith(path, "//") || StringTools.endsWith(path, "/")) {
			return InvalidPath(EdgeSlash);
		}
		for (index in 0...path.length) {
			final code = path.charCodeAt(index);
			if (code <= 32 || code >= 127) {
				return InvalidPath(NotPrintable(path.charAt(index)));
			}
			if (code == "@".code) {
				return InvalidPath(AtSign);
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
					return InvalidPath(LoneBackslash);
				}
				if (rest.charAt(1) == "Q" || rest.charAt(1) == "E") {
					return InvalidPath(QuotedText);
				}
				if (rest.charAt(1) == "c") {
					return InvalidPath(PathControlEscape);
				}
				index += 2;
				continue;
			}
			if (inClass) {
				if (character == "[" && rest.length > 1 && ":.=".indexOf(rest.charAt(1)) >= 0) {
					return InvalidPath(PosixClass);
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
							return InvalidPath(GroupName);
						}
						if (groups.indexOf(name) >= 0) {
							return InvalidPath(GroupTwice(name));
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
						return InvalidPath(GroupKind(rest.substr(0, 3)));
					} else {
						frames.push(new RestPathFrame(false, false));
						index++;
					}
				case ")":
					final frame = frames.pop();
					if (frame == null || frames.length == 0) {
						return InvalidPath(PathUnopenedGroup);
					}
					index++;
					final quantifier = path.substr(index);
					final optional = StringTools.startsWith(quantifier, "?")
						|| StringTools.startsWith(quantifier, "*")
						|| StringTools.startsWith(quantifier, "{0")
						|| StringTools.startsWith(quantifier, "{,");
					final holdsNamed = frame.named || frame.containsNamed;
					if (holdsNamed && (optional || frame.negative)) {
						return InvalidPath(OptionalGroup);
					}
					if (frame.alternation && frame.containsNamed) {
						return InvalidPath(OptionalGroup);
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
			return InvalidPath(PathOpenClass);
		}
		if (frames.length != 1) {
			return InvalidPath(PathOpenGroup);
		}
		if (frames[0].alternation && frames[0].containsNamed) {
			return InvalidPath(OptionalGroup);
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
