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
import wordpresshx.WordPress.Setting;
import wordpresshx.WordPress.SettingsPage;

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
	`checked` attribute. Titles and labels are compile-time plain text.

	Each setting also gets a private `setting_<option>` method that returns
	its stored value as its field shows it: a string (or `''` when the
	stored value is not one) for a text field, and true only for `true` or
	`"1"` for a checkbox. It is the one place that reads an option back:
	the field, the sanitize fallback, a page's intro, and every hook
	callback, route handler, and render function parameter named after the
	setting go through it, so each receives exactly its Haxe type.

	A page with an intro prints, between its heading and its form, the
	`ServerMarkup` that its markup-package function returns for the values
	the form shows. Server HXX escaped every value in it, so the page
	prints it as is; the form stays the native one.

	A sanitize callback accepts its value loosely, like a hook adapter: a form
	can submit an array, and other code can call `update_option` with any
	value. When the value has the setting's type, the typed Haxe method
	decides what to store. Otherwise the adapter keeps the stored value and,
	where `add_settings_error` is loaded (admin requests), reports a settings
	error, as WordPress core's own `sanitize_option` does for invalid values.
**/
class PluginSettingsAdapter {
	/**
		The annotation before the statement that prints an intro: the one
		escaping-sniff exception in generated public PHP
		(tooling/php-quality/toolchain.json, `server-hxx-settings-intro`).
	**/
	static inline final INTRO_OUTPUT_ANNOTATION = "phpcs:ignore WordPress.Security.EscapeOutput.OutputNotEscaped -- server HXX escaped every value in this markup";

	/** The native registrations for the generated methods; empty when the plugin has no settings page. */
	public static function registrations(plan:PluginPlan):Array<WordPressHookRegistration> {
		if (plan.settingsPages.length == 0) {
			return [];
		}
		final names = SettingsPage.registrationMethods();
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
		final result = [for (name in SettingsPage.registrationMethods()) name + "():void"];
		for (page in plan.settingsPages) {
			final generated = SettingsPage.adapterMethods(page.slug, [for (setting in page.settings) setting.name]);
			result.push(generated[0] + "():void");
			for (setting in page.settings) {
				final type = setting.valueType() == HookBool ? "bool" : "string";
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
		final pluginSource = PhpSourceRange.at(plan.sourcePath, plan.startLine, plan.startColumn, plan.endLine, plan.endColumn);
		final names = SettingsPage.registrationMethods();
		final pages:Array<PhpStmt> = [];
		final settings:Array<PhpStmt> = [];
		final fields:Array<PhpStmt> = [];
		final methods:Array<PhpMethod> = [];
		for (page in plan.settingsPages) {
			final generated = SettingsPage.adapterMethods(page.slug, [for (setting in page.settings) setting.name]);
			final renderMethod = generated[0];
			pages.push(PhpExprStmt(PhpFunctionCall("\\add_options_page", [
				PhpString(page.title),
				PhpString(page.menuTitle),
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
			methods.push(renderPage(page, renderMethod, markupClass));
			for (setting in page.settings) {
				final fieldMethod = "field_" + setting.name;
				final sanitizeMethod = "sanitize_" + setting.name;
				settings.push(PhpExprStmt(PhpFunctionCall("\\register_setting", [
					PhpString(page.slug),
					PhpString(setting.name),
					PhpLongArray([
						entry("type", PhpString(setting.valueType() == HookBool ? "boolean" : "string")),
						entry("sanitize_callback", selfCallable(sanitizeMethod)),
						entry("default", defaultValue(setting))
					])
				])));
				fields.push(PhpExprStmt(PhpFunctionCall("\\add_settings_field", [
					PhpString(setting.name),
					PhpString(setting.label),
					selfCallable(fieldMethod),
					PhpString(page.slug),
					PhpString(page.slug),
					PhpLongArray([entry("label_for", PhpString(setting.name))])
				])));
				methods.push(renderField(setting, fieldMethod));
				methods.push(sanitize(plan, setting, sanitizeMethod, privateClass(setting.sanitize.className)));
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

		An intro gets each setting's value as its field shows it, from the
		setting's generated method. Its result is server HXX, in which every
		value is already escaped, so it is printed as is. The escaping sniff
		cannot see that a markup class returns escaped HTML, so that one
		statement carries a fixed `phpcs:ignore` for it.
	**/
	static function renderPage(page:PluginSettingsPage, name:String, markupClass:String->String):PhpMethod {
		final source = PhpSourceRange.at(page.sourcePath, page.startLine, page.startColumn, page.endLine, page.endColumn);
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
			body.push(PhpComment(INTRO_OUTPUT_ANNOTATION));
			body.push(PhpEcho(PhpStaticCall("\\" + markupClass(intro.className), intro.methodName, [for (setting in page.settings) read(setting.name)])));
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
		final source = PhpSourceRange.at(setting.sourcePath, setting.startLine, setting.startColumn, setting.endLine, setting.endColumn);
		final attributes = "id=\"" + setting.name + "\" name=\"" + setting.name + "\"";
		final output = switch setting.valueType() {
			case HookBool:
				PhpEcho(concat([
					PhpString("<input type=\"checkbox\" " + attributes + " value=\"1\""),
					PhpParenthesized(PhpTernary(read(setting.name), PhpString(" checked"), PhpString(""))),
					PhpString(">")
				]));
			case _:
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
		it. WordPress returns whatever is stored, and other code can store any
		value with `update_option`, so a text that is not a PHP string reads
		as `''` and a checkbox is checked only for the two ways WordPress
		stores a checked box. This is the only definition of that rule. It is
		private: WordPress never calls it, and it is not part of the
		plugin's public PHP.
	**/
	static function readSetting(setting:PluginSetting):PhpMethod {
		final source = PhpSourceRange.at(setting.sourcePath, setting.startLine, setting.startColumn, setting.endLine, setting.endColumn);
		final isBool = setting.valueType() == HookBool;
		final value = PhpVar("value");
		final shown = isBool ? storedBool(value) : PhpTernary(PhpFunctionCall("\\is_string", [value]), value, PhpString(""));
		final documentation = new PhpMethodDoc("The stored value of "
			+ setting.name
			+ " as its field shows it: "
			+ (isBool ? "true only when WordPress stored true or '1'." : "the stored string, or '' when the stored value is not a string."),
			[]);
		return new PhpMethod(PhpPrivate, true, false, id(Setting.readMethod(setting.name)), [], source, isBool ? PhpBoolType : PhpStringType, [
			PhpLocal("value", PhpFunctionCall("\\get_option", [PhpString(setting.name), defaultValue(setting)])),
			PhpReturn(shown)
		], null, documentation);
	}

	/** A call of the setting's generated method, from another method of the same adapter class. */
	public static function read(optionName:String):PhpExpr {
		return PhpStaticCall("self", Setting.readMethod(optionName), []);
	}

	/**
		The sanitize callback. A checkbox submits `1` when it is checked and
		nothing when it is not, which options.php passes as null; a stored
		false reads back as an empty string.
	**/
	static function sanitize(plan:PluginPlan, setting:PluginSetting, name:String, privateClass:String):PhpMethod {
		final callback = setting.sanitize;
		final source = PhpSourceRange.at(callback.sourcePath, callback.startLine, callback.startColumn, callback.endLine, callback.endColumn);
		final call = (value:PhpExpr) -> PhpStaticCall("\\" + privateClass, callback.methodName, [value]);
		final isBool = setting.valueType() == HookBool;
		final kind = isBool ? "a checkbox value" : "text";
		final report = PhpIf(PhpFunctionCall("\\function_exists", [PhpString("add_settings_error")]), [
			PhpExprStmt(PhpFunctionCall("\\add_settings_error", [
				PhpString(setting.name),
				PhpString(setting.name),
				PhpString(setting.label + ": the submitted value is not " + kind + "; the saved value was kept.")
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
					[PhpReturn(PhpCastBool(call(PhpBool(false))))]),
				PhpIf(storedBool(PhpVar("value")), [PhpReturn(PhpCastBool(call(PhpBool(true))))]),
				report,
				PhpReturn(read(setting.name))
			];
		} else {
			[
				PhpIf(PhpFunctionCall("\\is_string", [PhpVar("value")]), [PhpReturn(PhpCastString(call(PhpVar("value"))))]),
				report,
				PhpReturn(read(setting.name))
			];
		};
		final documentation = new PhpMethodDoc("Calls " + callback.methodName + " when " + setting.name + " receives " + kind
			+ "; otherwise keeps the stored value.", [
				new PhpDocParameter(id("value"), PhpDocType.mixed(), "Value submitted for the option.")
			]);
		return new PhpMethod(PhpPublic, true, false, id(name), [PhpParameter.named(id("value"), null, false, false, PhpNull)], source,
			isBool ? PhpBoolType : PhpStringType, body, null, documentation);
	}

	/** True only for the two ways WordPress stores a checked box: true in the request that saved it, "1" when read back. */
	static function storedBool(value:PhpExpr):PhpExpr {
		return any([PhpBinop("===", PhpBool(true), value), PhpBinop("===", PhpString("1"), value)]);
	}

	static function any(conditions:Array<PhpExpr>):PhpExpr {
		var result = conditions[0];
		for (index in 1...conditions.length) {
			result = PhpBinop("||", result, conditions[index]);
		}
		return result;
	}

	static function defaultValue(setting:PluginSetting):PhpExpr {
		return setting.valueType() == HookBool ? PhpBool(false) : PhpString("");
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

	static function entry(key:String, value:PhpExpr):PhpArrayEntry {
		return {key: PhpString(key), value: value};
	}

	static function id(value:String):PhpIdentifier {
		return PhpIdentifier.named(value);
	}
}
