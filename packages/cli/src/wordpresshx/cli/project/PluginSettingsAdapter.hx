package wordpresshx.cli.project;

import reflaxe.php.ir.PhpArrayEntry;
import reflaxe.php.ir.PhpDocParameter;
import reflaxe.php.ir.PhpDocType;
import reflaxe.php.ir.PhpExpr;
import reflaxe.php.ir.PhpIdentifier;
import reflaxe.php.ir.PhpMethod;
import reflaxe.php.ir.PhpMethodDoc;
import reflaxe.php.ir.PhpParameter;
import reflaxe.php.ir.PhpSourceRange;
import reflaxe.php.ir.PhpStmt;
import reflaxe.php.ir.PhpType;
import reflaxe.php.ir.PhpVisibility;
import wordpress.hx.compiler.php.profile.WordPressHookKind;
import wordpress.hx.compiler.php.profile.WordPressHookRegistration;
import wordpresshx.plan.PhpTargetRules;
import wordpresshx.plan.PluginPlan;

/**
	Native Settings API methods for a plugin's settings pages.

	The generated PHP follows the WordPress Plugin Handbook's Settings API
	pattern. `admin_menu` adds each page with `add_options_page`, so WordPress
	refuses the page to a user without its capability. `init` registers each
	setting with `register_setting`, its sanitize callback, and its default,
	as core registers its own settings, so they apply in every request and
	not only in the admin. `admin_init` adds one section per page and one
	field per setting. The page prints the standard form:
	`settings_fields` writes the settings group, the `update` action, and the
	`<group>-options` nonce; `do_settings_sections` prints the fields;
	`options.php` checks the capability and the nonce, passes each submitted
	value through `sanitize_option`, and stores it.

	Every value WordPress reads back is escaped where it is printed. A text
	field's value goes through `esc_attr`; a checkbox prints only a fixed
	`checked` attribute. Titles, labels, and the sanitize error are
	translatable, with the plugin's slug as the text domain, and escaped by
	where WordPress prints them: the page title, which the page prints
	through `esc_html( get_admin_page_title() )`, with `__()`; the menu title
	and the field label, which WordPress prints as they are, with
	`esc_html__()`; and the sanitize error, which `settings_errors()` prints
	as it is, with `esc_html( sprintf( __( ... ) ) )`. A translation can hold
	any characters, so it is escaped like any other text.

	Each setting also gets a private `setting_<option>` method that returns
	its stored value as its field shows it (the setting's default when the
	option was never saved): a string (or `''` when the stored value is not
	one) for a text field, and true only for `true` or `"1"` for a
	checkbox. It is the one place that reads an option back:
	the field, the sanitize fallback, and every settings object go through
	it, so each field receives exactly its Haxe type.

	A settings object is what a hook callback, route handler, render
	function, or intro receives for a parameter typed with a settings
	class: one value per setting of the page, read through those methods.
	Code compiled by stock Haxe gets an instance of the settings class,
	built with the constructor that `@:structInit` gives it, whose
	parameters are the fields in declaration order; the setting methods
	never return null, so no field falls back to its initializer.
	Markup-package code, compiled by reflaxe.php, gets a record: a PHP array
	keyed by field name. The two lanes never pass a settings value to each
	other: each adapter builds the value for the one function it calls.

	A page with an intro prints, between its heading and its form, the
	`ServerMarkup` that its markup-package function returns for the values
	the form shows. Server HXX escaped every value in it, so the page
	prints it as is; the form stays the native one.

	Every setting is registered with a sanitize callback, the adapter's
	`sanitize_<option>` method. It accepts its value loosely, like a hook
	adapter: a form can submit an array, and other code can call
	`update_option` with any value. When the value has the setting's type,
	the setting's typed Haxe method decides what to store, or, without one,
	the value is stored as it is. Otherwise the adapter keeps the stored
	value and, where `add_settings_error` is loaded (admin requests),
	reports a settings error, as WordPress core's own `sanitize_option` does
	for invalid values.
**/
class PluginSettingsAdapter {
	/**
		The annotation before the statement that prints an intro: the one
		escaping-sniff exception in generated public PHP
		(tooling/php-quality/toolchain.json, `server-hxx-settings-intro`).
	**/
	public static inline final INTRO_OUTPUT_ANNOTATION = "phpcs:ignore WordPress.Security.EscapeOutput.OutputNotEscaped -- server HXX escaped every value in this markup";

	/** The page method's local that holds the settings record its intro takes. */
	static inline final INTRO_SETTINGS = "settings";

	/** The local that holds the rebuilt result of the intro's loader. */
	static inline final INTRO_DATA = "intro_data";

	/** The native registrations for the generated methods; empty when the plugin has no settings page. */
	public static function registrations(plan:PluginPlan):Array<WordPressHookRegistration> {
		if (plan.settingsPages.length == 0) {
			return [];
		}
		final names = PhpTargetRules.settingsRegistrationMethods();
		return [
			new WordPressHookRegistration(Action, "admin_menu", id(names[0]), 10, 0),
			new WordPressHookRegistration(Action, "init", id(names[1]), 10, 0),
			new WordPressHookRegistration(Action, "admin_init", id(names[2]), 10, 0)
		];
	}

	/** The generated methods' logical signatures, in declaration order, for the private runtime manifest. */
	public static function signatures(plan:PluginPlan):Array<String> {
		if (plan.settingsPages.length == 0) {
			return [];
		}
		final result = [for (name in PhpTargetRules.settingsRegistrationMethods()) name + "():void"];
		for (page in plan.settingsPages) {
			final generated = PhpTargetRules.settingsPageMethods(page.slug, [for (setting in page.settings) setting.name], page.introLoader != null);
			result.push(generated[0] + "():void");
			for (setting in page.settings) {
				final type = isCheckbox(setting) ? "bool" : "string";
				result.push("field_" + setting.name + "():void");
				result.push("sanitize_" + setting.name + "(" + type + "):" + type);
			}
		}
		return result;
	}

	/**
		Every generated method; `privateClass` maps a Haxe class to its PHP
		class in the private runtime, and `markupClass` a markup-package class
		to its reflaxe.php class.
	**/
	public static function methods(plan:PluginPlan, privateClass:String->String, markupClass:String->String):Array<PhpMethod> {
		if (plan.settingsPages.length == 0) {
			return [];
		}
		final pluginSource = PluginPhpTarget.source(plan.location);
		final names = PhpTargetRules.settingsRegistrationMethods();
		final pages:Array<PhpStmt> = [];
		final settings:Array<PhpStmt> = [];
		final fields:Array<PhpStmt> = [];
		final methods:Array<PhpMethod> = [];
		for (page in plan.settingsPages) {
			final generated = PhpTargetRules.settingsPageMethods(page.slug, [for (setting in page.settings) setting.name], page.introLoader != null);
			final renderMethod = generated[0];
			// The page title reaches HTML through esc_html( get_admin_page_title() ) in the page;
			// WordPress prints the menu title as it is, so it is escaped here.
			pages.push(PhpExprStmt(PhpFunctionCall("\\add_options_page", [
				translated(plan, page.title),
				escapedTranslation(plan, page.menuTitle),
				PhpString(page.capability),
				PhpString(page.slug),
				selfCallable(renderMethod)
			])));
			fields.push(PhpExprStmt(PhpFunctionCall("\\add_settings_section", [
				PhpString(page.slug),
				PhpString(""),
				PhpString("__return_false"),
				PhpString(page.slug)
			])));
			methods.push(renderPage(plan, page, renderMethod, markupClass));
			final introLoader = page.introLoader;
			if (introLoader != null) {
				methods.push(PluginLoaderAdapter.method(introLoader, "the intro of the settings page " + page.slug, PhpTargetRules.introLoadMethod(page.slug),
					null, privateClass, parameter -> instance(plan, parameter, privateClass)));
			}
			for (setting in page.settings) {
				final fieldMethod = "field_" + setting.name;
				final sanitizeMethod = "sanitize_" + setting.name;
				settings.push(PhpExprStmt(PhpFunctionCall("\\register_setting", [
					PhpString(page.slug),
					PhpString(setting.name),
					PhpLongArray([
						entry("type", PhpString(isCheckbox(setting) ? "boolean" : "string")),
						entry("sanitize_callback", selfCallable(sanitizeMethod)),
						entry("default", defaultValue(setting))
					])
				])));
				// do_settings_fields() prints the label as it is.
				fields.push(PhpExprStmt(PhpFunctionCall("\\add_settings_field", [
					PhpString(setting.name),
					escapedTranslation(plan, setting.label),
					selfCallable(fieldMethod),
					PhpString(page.slug),
					PhpString(page.slug),
					PhpLongArray([entry("label_for", PhpString(setting.name))])
				])));
				methods.push(renderField(setting, fieldMethod));
				final callback = setting.sanitize;
				methods.push(sanitize(plan, setting, sanitizeMethod, callback == null ? null : privateClass(callback.className)));
				methods.push(readSetting(setting));
			}
		}
		return [
			new PhpMethod(PhpPublic, true, false, id(names[0]), [], pluginSource, PhpVoidType, pages),
			new PhpMethod(PhpPublic, true, false, id(names[1]), [], pluginSource, PhpVoidType, settings),
			new PhpMethod(PhpPublic, true, false, id(names[2]), [], pluginSource, PhpVoidType, fields)
		].concat(methods);
	}

	/**
		The page: WordPress already refused it to a user without the
		capability; the method checks again, as the Handbook recommends,
		before it prints the form.

		An intro gets the page's settings object, a record of each setting's
		value as its field shows it. Its result is server HXX, in which every
		value is already escaped, so it is printed as is. The escaping sniff
		cannot see that a markup class returns escaped HTML, so that one
		statement carries a fixed `phpcs:ignore` for it.

		An intro with a loader also gets the loader's result, rebuilt and
		checked by the page's loader method (PluginLoaderAdapter). When the
		result does not match its declared type, the page prints no intro,
		still prints the form, and reports it through `_doing_it_wrong()`.
	**/
	static function renderPage(plan:PluginPlan, page:PluginSettingsPage, name:String, markupClass:String->String):PhpMethod {
		final source = PluginPhpTarget.source(page.location);
		final heading = PhpFunctionCall("\\esc_html", [PhpFunctionCall("\\get_admin_page_title", [])]);
		final form = "<form action=\"options.php\" method=\"post\">";
		final body:Array<PhpStmt> = [
			PhpIf(PhpNot(PhpFunctionCall("\\current_user_can", [PhpString(page.capability)])), [PhpReturnVoid])
		];
		final intro = page.intro;
		if (intro == null) {
			body.push(PhpEcho(concat([PhpString("<div class=\"wrap\"><h1>"), heading, PhpString("</h1>" + form)])));
		} else {
			body.push(PhpEcho(concat([PhpString("<div class=\"wrap\"><h1>"), heading, PhpString("</h1>")])));
			// The record goes into a local first, so the escaping exception covers the one line that echoes.
			final printed:Array<PhpStmt> = [
				PhpLocal(INTRO_SETTINGS, record(plan, intro.settings[0])),
				PhpComment(INTRO_OUTPUT_ANNOTATION)
			];
			final loader = page.introLoader;
			if (loader == null) {
				printed.push(PhpEcho(PhpStaticCall("\\" + markupClass(intro.className), intro.methodName, [PhpVar(INTRO_SETTINGS)])));
				for (statement in printed) {
					body.push(statement);
				}
			} else {
				printed.push(PhpEcho(PhpStaticCall("\\" + markupClass(intro.className), intro.methodName, [PhpVar(INTRO_SETTINGS), PhpVar(INTRO_DATA)])));
				body.push(PhpLocal(INTRO_DATA, PhpStaticCall("self", PhpTargetRules.introLoadMethod(page.slug), [])));
				body.push(PhpIfElse(PhpBinop("!==", PhpNull, PhpVar(INTRO_DATA)), printed, [
					PhpExprStmt(PhpFunctionCall("\\_doing_it_wrong", [
						PhpString(plan.php.namespace + "\\PrivateBridge::" + name),
						PhpString(PluginLoaderAdapter.mismatch(plan, loader, "the intro of the settings page " + page.slug, "the page shows no intro.")),
						PhpString(plan.version)
					]))
				]));
			}
			body.push(PhpEcho(PhpString(form)));
		}
		return new PhpMethod(PhpPublic, true, false, id(name), [], source, PhpVoidType, body.concat([
			PhpExprStmt(PhpFunctionCall("\\settings_fields", [PhpString(page.slug)])),
			PhpExprStmt(PhpFunctionCall("\\do_settings_sections", [PhpString(page.slug)])),
			PhpExprStmt(PhpFunctionCall("\\submit_button", [])),
			PhpEcho(PhpString("</form></div>"))
		]));
	}

	/** One field, showing the setting's value from its generated method. The option name is the input's id and name, so the field label points at it and options.php reads it. */
	static function renderField(setting:PluginSetting, name:String):PhpMethod {
		final source = PluginPhpTarget.source(setting.location);
		final attributes = "id=\"" + setting.name + "\" name=\"" + setting.name + "\"";
		final output = switch setting.kind {
			case CheckboxSetting(_):
				PhpEcho(concat([
					PhpString("<input type=\"checkbox\" " + attributes + " value=\"1\""),
					PhpParenthesized(PhpTernary(read(setting.name), PhpString(" checked"), PhpString(""))),
					PhpString(">")
				]));
			case TextSetting(_):
				PhpEcho(concat([
					PhpString("<input type=\"text\" " + attributes + " value=\""),
					PhpFunctionCall("\\esc_attr", [read(setting.name)]),
					PhpString("\" class=\"regular-text\">")
				]));
		};
		return new PhpMethod(PhpPublic, true, false, id(name), [], source, PhpVoidType, [output]);
	}

	/**
		The setting's generated method: its stored value as its field shows
		it. `get_option` returns the setting's default when the option was
		never saved; the default is passed to it as well as registered, so a
		read before `init` registers the setting gets it too. WordPress
		returns whatever is stored, and other code can store any value with
		`update_option`. A text field reads a stored string; a checkbox reads
		true for the two ways WordPress stores a checked box (true in the
		request that saved it, `"1"` when read back) and false for an
		unchecked one (false, `""`, or `"0"`). Every other stored value has the
		wrong PHP type and reads as the default. This is the only definition
		of that rule. It is private: WordPress never calls it, and it is not
		part of the plugin's public PHP.
	**/
	static function readSetting(setting:PluginSetting):PhpMethod {
		final source = PluginPhpTarget.source(setting.location);
		final value = PhpVar("value");
		final stored = PhpLocal("value", PhpFunctionCall("\\get_option", [PhpString(setting.name), defaultValue(setting)]));
		final body:Array<PhpStmt> = switch setting.kind {
			case TextSetting(_): [
					stored,
					PhpReturn(PhpTernary(PhpFunctionCall("\\is_string", [value]), value, defaultValue(setting)))
				];
			// Unchecked by default: only a checked box reads true. Checked by
			// default: only an unchecked box reads false.
			case CheckboxSetting(false): [stored, PhpReturn(storedBool(value))];
			case CheckboxSetting(true): [
					stored,
					PhpReturn(all([
						PhpBinop("!==", PhpBool(false), value),
						PhpBinop("!==", PhpString(""), value),
						PhpBinop("!==", PhpString("0"), value)
					]))
				];
		};
		final documentation = new PhpMethodDoc("The stored value of "
			+ setting.name
			+ " as its field shows it: "
			+
			(isCheckbox(setting) ? "true for a checked box (true or '1'), false for an unchecked one (false, '' or '0'), and the default otherwise." : "the stored string, or the default when it is missing or not a string."),
			[]);
		return new PhpMethod(PhpPrivate, true, false, id(PhpTargetRules.settingReadMethod(setting.name)), [], source,
			isCheckbox(setting) ? PhpBoolType : PhpStringType, body, null, documentation);
	}

	/** A call of the setting's generated method, from another method of the same adapter class. */
	public static function read(optionName:String):PhpExpr {
		return PhpStaticCall("self", PhpTargetRules.settingReadMethod(optionName), []);
	}

	/**
		The settings object for a parameter of code that stock Haxe compiled:
		a new instance of the settings class, whose PHP class `phpClass`
		names. The constructor that `@:structInit` gives the class takes one
		value per field, in declaration order, which is the order of the
		page's settings.
	**/
	public static function instance(plan:PluginPlan, parameter:PluginSettingsParameter, phpClass:String->String):PhpExpr {
		final page = settingsPage(plan, parameter);
		return PhpNew("\\" + phpClass(page.className), [for (setting in page.settings) read(setting.name)]);
	}

	/**
		The settings object for a parameter of markup-package code, which
		reflaxe.php compiled: a record, the PHP array that reflaxe.php reads
		as `$settings['field']`, with one entry per field.
	**/
	public static function record(plan:PluginPlan, parameter:PluginSettingsParameter):PhpExpr {
		return PhpLongArray([
			for (setting in settingsPage(plan, parameter).settings)
				entry(setting.field, read(setting.name))
		]);
	}

	static function settingsPage(plan:PluginPlan, parameter:PluginSettingsParameter):PluginSettingsPage {
		for (page in plan.settingsPages) {
			if (page.className == parameter.className) {
				return page;
			}
		}
		throw new wordpresshx.cli.CliFailure("WPHX5200",
			"settings parameter "
			+ parameter.name
			+ " names "
			+ parameter.className
			+ ", which is not a settings class of the plugin", 6,
			"private-php-emission");
	}

	/**
		The sanitize callback. A checkbox submits `1` when it is checked and
		nothing when it is not, which options.php passes as null; a stored
		false reads back as an empty string. A value of the setting's type
		goes through the setting's typed Haxe method, in `privateClass`, or
		is stored as it is when the setting has none.
	**/
	static function sanitize(plan:PluginPlan, setting:PluginSetting, name:String, privateClass:Null<String>):PhpMethod {
		final callback = setting.sanitize;
		final source = PluginPhpTarget.source(callback == null ? setting.location : callback.location);
		final isBool = isCheckbox(setting);
		final typed = (value:PhpExpr) -> if (callback == null || privateClass == null) {
			value;
		} else {
			final call = PhpStaticCall("\\" + privateClass, callback.methodName, [value]);
			isBool ? PhpCastBool(call) : PhpCastString(call);
		};
		final kind = isBool ? "a checkbox value" : "text";
		final report = PhpIf(PhpFunctionCall("\\function_exists", [PhpString("add_settings_error")]), [
			PhpExprStmt(PhpFunctionCall("\\add_settings_error", [
				PhpString(setting.name),
				PhpString(setting.name),
				// settings_errors() prints the message as it is.
				PhpFunctionCall("\\esc_html", [
					PhpFunctionCall("\\sprintf", [
						PhpCommented("translators: %1$s: the label of a settings field", PhpFunctionCall("\\__", [
							PhpString("%1$s: the submitted value is not " + kind + "; the saved value was kept."),
							PhpString(plan.slug)
						])),
						translated(plan, setting.label)
					])
				])
			]))
		]);
		final body:Array<PhpStmt> = if (isBool) {
			[
				PhpIf(any([
					PhpBinop("===", PhpNull, PhpVar("value")),
					PhpBinop("===", PhpBool(false), PhpVar("value")),
					PhpBinop("===", PhpString(""), PhpVar("value")),
					PhpBinop("===", PhpString("0"), PhpVar("value"))
				]),
					[PhpReturn(typed(PhpBool(false)))]),
				PhpIf(storedBool(PhpVar("value")), [PhpReturn(typed(PhpBool(true)))]),
				report,
				PhpReturn(read(setting.name))
			];
		} else {
			[
				PhpIf(PhpFunctionCall("\\is_string", [PhpVar("value")]), [PhpReturn(typed(PhpVar("value")))]),
				report,
				PhpReturn(read(setting.name))
			];
		};
		final summary = callback == null ? "Stores " + kind + " given to " + setting.name : "Calls "
			+ callback.methodName
			+ " when "
			+ setting.name
			+ " receives "
			+ kind;
		final documentation = new PhpMethodDoc(summary + "; otherwise keeps the stored value.", [
			new PhpDocParameter(id("value"), PhpDocType.mixed(), "Value submitted for the option.")
		]);
		return new PhpMethod(PhpPublic, true, false, id(name), [PhpParameter.named(id("value"), null, false, false, PhpNull)], source,
			isBool ? PhpBoolType : PhpStringType, body, null, documentation);
	}

	/** True only for the two ways WordPress stores a checked box: true in the request that saved it, "1" when read back. */
	static function storedBool(value:PhpExpr):PhpExpr {
		return any([PhpBinop("===", PhpBool(true), value), PhpBinop("===", PhpString("1"), value)]);
	}

	static function all(conditions:Array<PhpExpr>):PhpExpr {
		var result = conditions[0];
		for (index in 1...conditions.length) {
			result = PhpBinop("&&", result, conditions[index]);
		}
		return result;
	}

	static function any(conditions:Array<PhpExpr>):PhpExpr {
		var result = conditions[0];
		for (index in 1...conditions.length) {
			result = PhpBinop("||", result, conditions[index]);
		}
		return result;
	}

	static function defaultValue(setting:PluginSetting):PhpExpr {
		return switch setting.kind {
			case TextSetting(text): PhpString(text);
			case CheckboxSetting(checked): PhpBool(checked);
		};
	}

	static function isCheckbox(setting:PluginSetting):Bool {
		return setting.kind.match(CheckboxSetting(_));
	}

	static function concat(parts:Array<PhpExpr>):PhpExpr {
		var result = parts[0];
		for (index in 1...parts.length) {
			result = PhpBinop(".", result, parts[index]);
		}
		return result;
	}

	static function selfCallable(method:String):PhpExpr {
		return PhpCallableArray(PhpClassConst("self", "class"), id(method));
	}

	/** `__( text, slug )`: the text in the site's language, for a consumer that escapes it. */
	static function translated(plan:PluginPlan, text:String):PhpExpr {
		return PhpFunctionCall("\\__", [PhpString(text), PhpString(plan.slug)]);
	}

	/** `esc_html__( text, slug )`: the text in the site's language, escaped for HTML, for a consumer that prints it as it is. */
	static function escapedTranslation(plan:PluginPlan, text:String):PhpExpr {
		return PhpFunctionCall("\\esc_html__", [PhpString(text), PhpString(plan.slug)]);
	}

	static function entry(key:String, value:PhpExpr):PhpArrayEntry {
		return {key: PhpString(key), value: value};
	}

	static function id(value:String):PhpIdentifier {
		return PhpIdentifier.named(value);
	}
}
