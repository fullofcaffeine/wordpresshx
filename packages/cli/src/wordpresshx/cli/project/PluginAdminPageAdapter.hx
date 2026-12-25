package wordpresshx.cli.project;

import reflaxe.php.ir.PhpArrayEntry;
import reflaxe.php.ir.PhpExpr;
import reflaxe.php.ir.PhpIdentifier;
import reflaxe.php.ir.PhpMethod;
import reflaxe.php.ir.PhpMethodDoc;
import reflaxe.php.ir.PhpParameter;
import reflaxe.php.ir.PhpStmt;
import reflaxe.php.ir.PhpType;
import reflaxe.php.ir.PhpVisibility;
import wordpress.hx.compiler.php.profile.WordPressHookKind;
import wordpress.hx.compiler.php.profile.WordPressHookRegistration;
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
	nonce (`check_admin_referer()`), the page's capability and the action's
	own, that the form was sent with POST and has a value of its type for
	every field, and that each post that a `PostOf` field names exists, is of
	the field's post type and may be edited by the user (`edit_post`); only
	then does it call the Haxe function. A post that is refused gets one
	answer, whatever the reason, so the answer does not tell whether it
	exists. It keeps the function's answer for this user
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

	/** The prefix of the locals that hold the posts that fields name. */
	static inline final POST_PREFIX = "post_";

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
				result.push(PluginLoaderAdapter.method(loader, "the admin page " + page.slug, PhpTargetRules.adminPageLoadMethod(page.slug), null,
					privateClass, settingsObject));
			}
			for (action in page.actions) {
				result.push(run(plan, page, action, privateClass));
				final form = {className: privateClass(action.form), fields: [for (field in action.fields) {name: field.name, type: phpType(field)}]};
				result.push(PluginLoaderAdapter.method(action.handler, "the action " + action.name, PhpTargetRules.adminActionRunMethod(action.name), form,
					privateClass, settingsObject));
			}
		}
		for (postType in plan.formPostTypes()) {
			result.push(editablePost(plan, postType, privateClass));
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

	/**
		Show the answer that this user's last action left for the page, once.
		The message is text, escaped here. `wp_admin_notice()` gives a notice
		no role, so a screen reader would say nothing about the answer; `alert`
		interrupts what it reads, and `status` waits for a pause.
	**/
	static function notice(page:PluginAdminPage):Array<PhpStmt> {
		final part = (key:String) -> PhpArrayRead(PhpVar(RESULT), PhpString(key));
		final interrupts = PhpBinop("||", PhpBinop("===", PhpString("error"), part("type")), PhpBinop("===", PhpString("warning"), part("type")));
		final role = PhpParenthesized(PhpTernary(interrupts, PhpString("alert"), PhpString("status")));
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
					PhpLongArray([
						entry("type", part("type")),
						entry("dismissible", PhpBool(true)),
						entry("attributes", PhpLongArray([entry("role", role)]))
					])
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

	/** The method that `admin-post.php` calls for one form: nonce, capabilities, values, posts, the Haxe function, then the redirect. */
	static function run(plan:PluginPlan, page:PluginAdminPage, action:PluginAdminAction, privateClass:String->String):PhpMethod {
		final name = PhpTargetRules.adminActionMethod(action.name);
		final capabilities = action.requiredCapabilities(page);
		final lacking = [
			for (capability in capabilities)
				PhpNot(PhpFunctionCall("\\current_user_can", [PhpString(capability)]))
		];
		final body:Array<PhpStmt> = [
			PhpExprStmt(PhpFunctionCall("\\check_admin_referer", [PhpString(action.name)])),
			PhpIf(lacking.length == 1 ? lacking[0] : PhpBinop("||", lacking[0], lacking[1]), [refuse(plan, "Sorry, you are not allowed to do this.", 403)]),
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
		for (field in action.fields) {
			switch field.type {
				case FormValue(_):
				case FormPost(className):
					final method = PhpTargetRules.formPostMethod(plan.postTypeOf(className).name);
					body.push(PhpLocal(POST_PREFIX + field.name, PhpStaticCall("self", method, [PhpCastInt(PhpVar(FIELD_PREFIX + field.name))])));
					body.push(PhpIf(PhpBinop("===", PhpNull, PhpVar(POST_PREFIX + field.name)), [
						refuse(plan, "Nothing was changed, because the item does not exist or you are not allowed to edit it.", 403)
					]));
			}
		}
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
		final documentation = new PhpMethodDoc("Runs "
			+ action.handler.identity()
			+ " for the form "
			+ action.form
			+ " of the admin page "
			+ page.slug
			+ " after checking its nonce, the "
			+ (capabilities.length == 1 ? "capability " : "capabilities ")
			+ capabilities.join(" and ")
			+ (Lambda.exists(action.fields,
				field ->
					field.type.match(FormPost(_))) ? ", the type of every value, and that the user may edit each post that the form names." : " and the type of every value."),
			[]);
		return new PhpMethod(PhpPublic, true, false, id(name), [], PluginPhpTarget.source(action.handler.location), PhpVoidType, body, null, documentation);
	}

	/**
		The post of the type `postType` with the ID that a form sent, or null
		when the user may not edit it (`edit_post`, WordPress's check for one
		post) or `Posts.find` gives none: it does not exist, is of another
		post type or is in the trash.
	**/
	static function editablePost(plan:PluginPlan, postType:PluginPostType, privateClass:String->String):PhpMethod {
		final postId = PhpVar("id");
		final found = PhpStaticCall("\\" + privateClass(PhpTargetRules.FORM_POSTS_CLASS), PhpTargetRules.formPostFunction(postType.name), [postId]);
		return new PhpMethod(PhpPrivate, true, false, id(PhpTargetRules.formPostMethod(postType.name)), [PhpParameter.named(id("id"), PhpIntType)],
			PluginPhpTarget.source(plan.adminPages[0].location), PhpNullableType(PhpObjectType), [
				PhpReturn(PhpTernary(PhpFunctionCall("\\current_user_can", [PhpString("edit_post"), postId]), found, PhpNull))
			], null,
			new PhpMethodDoc("The " + postType.name + " post with this ID, or null when it does not exist or the current user may not edit it.", []));
	}

	/**
		Whether a submitted value is one that the form's control for the field
		sends: valid UTF-8 text for a `String`; for an `Int` the canonical
		decimal form of a 32-bit number, as `PluginHookAdapter.hookIntCheck`
		reads it, also for a post's ID; for a `Bool` nothing (an unchecked
		box) or `1`.
	**/
	static function accepted(field:PluginFormField):PhpExpr {
		final value = PhpVar(FIELD_PREFIX + field.name);
		return switch field.type {
			case FormValue(HookString): all([
					PhpFunctionCall("\\is_string", [value]),
					PhpBinop("===", PhpInt(1), PhpFunctionCall("\\preg_match", [PhpString("//u"), value]))
				]);
			case FormValue(HookInt) | FormPost(_): PluginHookAdapter.hookIntCheck(null, value);
			case FormValue(HookBool): PhpParenthesized(PhpBinop("||", PhpBinop("===", PhpNull, value), PhpBinop("===", PhpString("1"), value)));
			case FormValue(HookVoid | HookWpPost | HookMarkup): throw unsupported(field);
		};
	}

	/** An accepted value as the field's PHP type. */
	static function converted(field:PluginFormField):PhpExpr {
		final value = PhpVar(FIELD_PREFIX + field.name);
		return switch field.type {
			case FormValue(HookString): value;
			case FormValue(HookInt): PhpCastInt(value);
			case FormValue(HookBool): PhpBinop("===", PhpString("1"), value);
			case FormPost(_): PhpVar(POST_PREFIX + field.name);
			case FormValue(HookVoid | HookWpPost | HookMarkup): throw unsupported(field);
		};
	}

	/** The PHP type of the field's converted value; a post is an anonymous object of the private runtime. */
	static function phpType(field:PluginFormField):PhpType {
		return switch field.type {
			case FormValue(HookString): PhpStringType;
			case FormValue(HookInt): PhpIntType;
			case FormValue(HookBool): PhpBoolType;
			case FormPost(_): PhpObjectType;
			case FormValue(HookVoid | HookWpPost | HookMarkup): throw unsupported(field);
		};
	}

	static function unsupported(field:PluginFormField):wordpresshx.cli.CliFailure {
		return new wordpresshx.cli.CliFailure("WPHX5200", "form field " + field.name + " has the type " + PluginPlanRules.formTypeName(field.type), 6,
			"private-php-emission");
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
