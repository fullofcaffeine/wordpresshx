package wordpresshx.cli.project;

import reflaxe.php.ir.PhpArrayEntry;
import reflaxe.php.ir.PhpExpr;
import reflaxe.php.ir.PhpIdentifier;
import reflaxe.php.ir.PhpMethod;
import reflaxe.php.ir.PhpMethodDoc;
import reflaxe.php.ir.PhpStmt;
import reflaxe.php.ir.PhpVisibility;
import wordpress.hx.compiler.php.profile.WordPressHookKind;
import wordpress.hx.compiler.php.profile.WordPressHookRegistration;
import wordpresshx.cli.project.PluginBlockRender.PluginBlockAttribute;
import wordpresshx.plan.PhpTargetRules;
import wordpresshx.plan.PluginPlan;
import wordpresshx.plan.PluginPlanRules;
import wordpresshx.plan.PluginPlanRules.RestRules;

using wordpresshx.cli.project.PluginPlanTools;

/**
	Native admin pages whose body is server HXX, and the actions that their
	forms run.

	`admin_menu` adds each page below Tools with `add_management_page()`, so
	WordPress refuses the page to a user without its capability. The page
	method checks the capability again, prints WordPress's `wrap` element and
	heading, the notice of the action that the user just ran, and the markup
	that the page's body function returns. Server HXX escaped every value in
	that markup.

	WordPress fires `admin_post_<name>` when a logged-in user sends a form to
	`admin-post.php`. The action method checks, in this order, the form's
	nonce (`check_admin_referer()`), the page's capability, and that the form
	was sent with POST and has a value of its type for every field; only then does
	it call the Haxe function. It keeps the function's answer for this user
	and redirects to the page, so reloading the page does not send the form
	again. Nobody who is not logged in reaches the method: the plugin adds
	nothing to `admin_post_nopriv_<name>`.

	The answer goes through a transient that lives for a minute and that the
	page deletes when it shows it. It is not in the URL, where a link could
	put any text into the notice.
**/
class PluginAdminPageAdapter {
	/** The prefix of the locals that hold submitted values, so that a field name cannot be another local's. */
	static inline final FIELD_PREFIX = "field_";

	static inline final RESULT = "result";
	static inline final SUBMITTED = "submitted";

	/** How many seconds an action's answer waits for the page to show it. */
	static inline final RESULT_SECONDS = 60;

	/** `admin_menu` for the pages, then `admin_post_<name>` for each action, in declared order. */
	public static function registrations(plan:PluginPlan):Array<WordPressHookRegistration> {
		if (plan.adminPages.length == 0) {
			return [];
		}
		return [
			new WordPressHookRegistration(Action, "admin_menu", id(PhpTargetRules.ADMIN_PAGES_METHOD), 10, 0)
		].concat([
			for (action in plan.adminActions())
				new WordPressHookRegistration(Action, "admin_post_" + action.name, id(PhpTargetRules.adminActionMethod(action.name)), 10, 0)
		]);
	}

	/** The public methods' logical signatures, in declaration order, for the private runtime manifest. */
	public static function signatures(plan:PluginPlan):Array<String> {
		if (plan.adminPages.length == 0) {
			return [];
		}
		final result = [PhpTargetRules.ADMIN_PAGES_METHOD + "():void"];
		for (page in plan.adminPages) {
			result.push(PhpTargetRules.adminPageMethod(page.slug) + "():void");
			for (action in page.actions) {
				result.push(PhpTargetRules.adminActionMethod(action.name) + "():void");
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
		if (plan.adminPages.length == 0) {
			return [];
		}
		final settingsObject = parameter -> PluginSettingsAdapter.instance(plan, parameter, privateClass);
		final result = [register(plan)];
		for (page in plan.adminPages) {
			result.push(show(plan, page, markupClass));
			final loader = page.loader;
			if (loader != null) {
				result.push(PluginLoaderAdapter.method(loader, PhpTargetRules.adminPageLoadMethod(page.slug), null, privateClass, settingsObject));
			}
			for (action in page.actions) {
				result.push(run(plan, page, action));
				final form = {className: privateClass(action.form), fields: [for (field in action.fields) attribute(field)]};
				result.push(PluginLoaderAdapter.method(action.handler, PhpTargetRules.adminActionRunMethod(action.name), form, privateClass, settingsObject));
			}
		}
		return result;
	}

	static function register(plan:PluginPlan):PhpMethod {
		final body:Array<PhpStmt> = [
			for (page in plan.adminPages)
				PhpExprStmt(PhpFunctionCall("\\add_management_page", [
					// The page method escapes the heading; WordPress prints the menu title as it is.
					PhpFunctionCall("\\__", [PhpString(page.title), PhpString(plan.slug)]),
					escapedTranslation(plan, page.title),
					PhpString(page.capability),
					PhpString(page.slug),
					PhpCallableArray(PhpClassConst("self", "class"), id(PhpTargetRules.adminPageMethod(page.slug)))
				]))
		];
		return new PhpMethod(PhpPublic, true, false, id(PhpTargetRules.ADMIN_PAGES_METHOD), [], PluginPhpTarget.source(plan.adminPages[0].location),
			PhpVoidType, body);
	}

	/** The page: capability, heading, the last action's notice, then the body, or a report when its loader's value does not match. */
	static function show(plan:PluginPlan, page:PluginAdminPage, markupClass:String->String):PhpMethod {
		final name = PhpTargetRules.adminPageMethod(page.slug);
		final body:Array<PhpStmt> = [
			PhpIf(PhpNot(PhpFunctionCall("\\current_user_can", [PhpString(page.capability)])), [PhpReturnVoid]),
			PhpEcho(concat([
				PhpString("<div class=\"wrap\"><h1>"),
				PhpFunctionCall("\\esc_html", [PhpFunctionCall("\\get_admin_page_title", [])]),
				PhpString("</h1>")
			]))
		];
		if (page.actions.length > 0) {
			for (statement in notice(page)) {
				body.push(statement);
			}
		}
		final arguments:Array<PhpExpr> = [];
		final printed:Array<PhpStmt> = [];
		final loader = page.loader;
		if (loader != null) {
			arguments.push(PhpVar("data"));
		}
		for (index => parameter in page.body.settings) {
			// Each record goes into a local first, so the escaping exception covers the one line that echoes.
			final local = "settings_" + (index + 1);
			printed.push(PhpLocal(local, PluginSettingsAdapter.record(plan, parameter)));
			arguments.push(PhpVar(local));
		}
		printed.push(PhpComment(PluginSettingsAdapter.INTRO_OUTPUT_ANNOTATION));
		printed.push(PhpEcho(PhpStaticCall("\\" + markupClass(page.body.className), page.body.methodName, arguments)));
		if (loader == null) {
			for (statement in printed) {
				body.push(statement);
			}
		} else {
			body.push(PhpLocal("data", PhpStaticCall("self", PhpTargetRules.adminPageLoadMethod(page.slug), [])));
			body.push(PhpIfElse(PhpBinop("!==", PhpNull, PhpVar("data")), printed, [
				report(plan, name, PluginLoaderAdapter.mismatch(plan, loader, "the admin page " + page.slug, "the page shows no body."))
			]));
		}
		body.push(PhpEcho(PhpString("</div>")));
		return new PhpMethod(PhpPublic, true, false, id(name), [], PluginPhpTarget.source(page.location), PhpVoidType, body);
	}

	/** Show the answer that this user's last action left for the page, once. The message is text, escaped here. */
	static function notice(page:PluginAdminPage):Array<PhpStmt> {
		final part = (key:String) -> PhpArrayRead(PhpVar(RESULT), PhpString(key));
		return [
			PhpLocal(RESULT, PhpFunctionCall("\\get_transient", [resultKey(page)])),
			PhpIf(all([
				PhpFunctionCall("\\is_array", [PhpVar(RESULT)]),
				PhpFunctionCall("\\is_string", [PhpNullCoalesce(part("type"), PhpNull)]),
				PhpFunctionCall("\\is_string", [PhpNullCoalesce(part("message"), PhpNull)])
			]), [
				PhpExprStmt(PhpFunctionCall("\\delete_transient", [resultKey(page)])),
				PhpExprStmt(PhpFunctionCall("\\wp_admin_notice", [
					PhpFunctionCall("\\esc_html", [part("message")]),
					PhpLongArray([entry("type", part("type")), entry("dismissible", PhpBool(true))])
				]))
			])
		];
	}

	/**
		The transient of this user's answer for the page. The page's slug is
		hashed because WordPress limits a transient's name to 172 characters.
	**/
	static function resultKey(page:PluginAdminPage):PhpExpr {
		return PhpBinop(".", PhpString("wphx_result_" + haxe.crypto.Md5.encode(page.slug) + "_"), PhpFunctionCall("\\get_current_user_id", []));
	}

	/** The method that `admin-post.php` calls for one form: nonce, capability, values, the Haxe function, then the redirect. */
	static function run(plan:PluginPlan, page:PluginAdminPage, action:PluginAdminAction):PhpMethod {
		final name = PhpTargetRules.adminActionMethod(action.name);
		final body:Array<PhpStmt> = [
			PhpExprStmt(PhpFunctionCall("\\check_admin_referer", [PhpString(action.name)])),
			PhpIf(PhpNot(PhpFunctionCall("\\current_user_can", [PhpString(page.capability)])), [refuse(plan, "Sorry, you are not allowed to do this.", 403)]),
			PhpLocal(SUBMITTED, PhpFunctionCall("\\wp_unslash", [PhpVar("_POST")]))
		];
		for (field in action.fields) {
			body.push(PhpLocal(FIELD_PREFIX + field.name, PhpNullCoalesce(PhpArrayRead(PhpVar(SUBMITTED), PhpString(field.name)), PhpNull)));
		}
		// check_admin_referer() also takes a nonce from the URL, so a link could otherwise run an action whose boxes are all unticked.
		final posted = PhpBinop("===", PhpString("POST"),
			PhpParenthesized(PhpNullCoalesce(PhpArrayRead(PhpVar("_SERVER"), PhpString("REQUEST_METHOD")), PhpNull)));
		body.push(PhpIf(PhpNot(PhpParenthesized(all([posted].concat([for (field in action.fields) accepted(field)])))), [
			refuse(plan, "The form was not saved, because a value is missing or is not of the kind that the page expects.", 400)
		]));
		body.push(PhpLocal(RESULT, PhpStaticCall("self", PhpTargetRules.adminActionRunMethod(action.name), [
			for (field in action.fields)
				converted(field)
		])));
		body.push(PhpIf(PhpBinop("===", PhpNull, PhpVar(RESULT)), [
			report(plan, name,
				plan.name
				+ " ("
				+ plan.slug
				+ "): "
				+ action.handler.identity()
				+ " returned a value that does not match "
				+ RestRules.responseSignature(action.handler.result, false)
				+ "; the page shows no notice.")
		]));
		body.push(PhpIf(PhpBinop("&&", PhpBinop("!==", PhpNull, PhpVar(RESULT)),
			PhpBinop("!==", PhpString(""), PhpArrayRead(PhpVar(RESULT), PhpString("message")))), [
				PhpExprStmt(PhpFunctionCall("\\set_transient", [resultKey(page), PhpVar(RESULT), PhpInt(RESULT_SECONDS)]))
			]));
		body.push(PhpExprStmt(PhpFunctionCall("\\wp_safe_redirect", [
			PhpFunctionCall("\\admin_url", [PhpString(PluginPlanRules.adminPagePath(page.slug))])
		])));
		final documentation = new PhpMethodDoc("Runs " + action.handler.identity() + " for the form " + action.form + " of the admin page " + page.slug
			+ " after checking its nonce, the capability " + page.capability + " and the type of every value.",
			[]);
		return new PhpMethod(PhpPublic, true, false, id(name), [], PluginPhpTarget.source(action.handler.location), PhpVoidType, body, null, documentation);
	}

	/**
		Whether a submitted value is one that the form's control for the field
		sends: valid UTF-8 text for a `String`; for an `Int` the canonical
		decimal form of a 32-bit number, as `PluginHookAdapter.hookIntCheck`
		reads it; for a `Bool` nothing (an unchecked box) or `1`.
	**/
	static function accepted(field:PluginHookParameter):PhpExpr {
		final value = PhpVar(FIELD_PREFIX + field.name);
		return switch field.type {
			case HookString: all([
					PhpFunctionCall("\\is_string", [value]),
					PhpBinop("===", PhpInt(1), PhpFunctionCall("\\preg_match", [PhpString("//u"), value]))
				]);
			case HookInt: PluginHookAdapter.hookIntCheck(null, value);
			case HookBool: PhpParenthesized(PhpBinop("||", PhpBinop("===", PhpNull, value), PhpBinop("===", PhpString("1"), value)));
			case HookVoid | HookMarkup: throw unsupported(field);
		};
	}

	/** An accepted value as the field's PHP type. */
	static function converted(field:PluginHookParameter):PhpExpr {
		final value = PhpVar(FIELD_PREFIX + field.name);
		return switch field.type {
			case HookString: value;
			case HookInt: PhpCastInt(value);
			case HookBool: PhpBinop("===", PhpString("1"), value);
			case HookVoid | HookMarkup: throw unsupported(field);
		};
	}

	/** The field as `PluginLoaderAdapter` types a parameter; no default is read. */
	static function attribute(field:PluginHookParameter):PluginBlockAttribute {
		return {
			name: field.name,
			value: switch field.type {
				case HookString: BlockString("");
				case HookInt: BlockInt(0);
				case HookBool: BlockBool(false);
				case HookVoid | HookMarkup: throw unsupported(field);
			}
		};
	}

	static function unsupported(field:PluginHookParameter):wordpresshx.cli.CliFailure {
		return new wordpresshx.cli.CliFailure("WPHX5200", "form field " + field.name + " has the type " + field.type, 6, "private-php-emission");
	}

	/** `wp_die()` ends the request, so nothing after it runs. */
	static function refuse(plan:PluginPlan, text:String, status:Int):PhpStmt {
		return PhpExprStmt(PhpFunctionCall("\\wp_die", [
			escapedTranslation(plan, text),
			PhpString(""),
			PhpLongArray([entry("response", PhpInt(status)), entry("back_link", PhpBool(true))])
		]));
	}

	static function report(plan:PluginPlan, method:String, message:String):PhpStmt {
		return PhpExprStmt(PhpFunctionCall("\\_doing_it_wrong", [
			PhpString(plan.php.namespace + "\\PrivateBridge::" + method),
			PhpString(message),
			PhpString(plan.version)
		]));
	}

	static function all(conditions:Array<PhpExpr>):PhpExpr {
		var result = conditions[0];
		for (index in 1...conditions.length) {
			result = PhpBinop("&&", result, conditions[index]);
		}
		return result;
	}

	static function concat(parts:Array<PhpExpr>):PhpExpr {
		var result = parts[0];
		for (index in 1...parts.length) {
			result = PhpBinop(".", result, parts[index]);
		}
		return result;
	}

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
