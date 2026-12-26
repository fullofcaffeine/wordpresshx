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
import wordpresshx.plan.PhpTargetRules;
import wordpresshx.plan.PluginPlan;
import wordpresshx.plan.PluginPlanRules;

/**
	Native admin notices: one adapter method per notice, added to the
	`admin_notices` action in declared order, so WordPress shows the
	notices in that order.

	The method returns without output when the user lacks the notice's
	capability (`current_user_can()`), or, for a notice with screens, when
	the current screen (`get_current_screen()`) is none of them. Only then
	does it call the notice's message function, with the settings objects it
	takes, so a notice that is not shown costs no Haxe call. An empty
	message shows nothing. Otherwise `wp_admin_notice()` prints the notice:
	core writes `<div id="<id>" class="notice notice-<type>[ is-dismissible]"><p>...</p></div>`
	around the message and passes the whole notice through `wp_kses_post`.

	The message is never trusted as HTML unless server HXX made it: the text
	of a private-runtime function goes through `esc_html`, and the markup of
	a markup-package function is the string that reflaxe.php built, in
	which server HXX escaped every value. `wp_admin_notice()` takes the
	message as HTML, so the escaping sniff does not treat it as output and
	no `phpcs:ignore` is needed. The notice's id is made of lowercase
	letters, digits and hyphens (`PluginPlanRules.noticeId`), because core
	writes it into the markup without escaping it.

	`dismissible` adds core's `is-dismissible` class, which core's admin
	script turns into a dismiss button that removes the notice from the
	page. Nothing stores that the user dismissed it.
**/
class PluginNoticeAdapter {
	/** The local that holds the notice's message. */
	static inline final MESSAGE = "message";

	/** The local that holds the current screen. */
	static inline final SCREEN = "screen";

	/** One `admin_notices` registration per notice, in declared order. */
	public static function registrations(plan:PluginPlan):Array<WordPressHookRegistration> {
		return [
			for (notice in plan.notices)
				new WordPressHookRegistration(Action, "admin_notices", id(PhpTargetRules.noticeMethod(notice.message.methodName)), 10, 0)
		];
	}

	/** The generated methods' logical signatures, in declaration order, for the private runtime manifest. */
	public static function signatures(plan:PluginPlan):Array<String> {
		return [
			for (notice in plan.notices)
				PhpTargetRules.noticeMethod(notice.message.methodName) + "():void"
		];
	}

	/**
		Every notice's method. `privateClass` maps a Haxe class of the
		private runtime to its PHP class, or is null when the plugin has no
		private runtime, and then no notice has a text function; `markupClass`
		maps a markup-package class to its reflaxe.php class.
	**/
	public static function methods(plan:PluginPlan, privateClass:Null<String->String>, markupClass:String->String):Array<PhpMethod> {
		return [for (notice in plan.notices) method(plan, notice, privateClass, markupClass)];
	}

	static function method(plan:PluginPlan, notice:PluginAdminNotice, privateClass:Null<String->String>, markupClass:String->String):PhpMethod {
		final message = notice.message;
		final markup = message.returnType == HookMarkup;
		final body:Array<PhpStmt> = [];
		final capability = notice.capability;
		if (capability != null) {
			body.push(PhpIf(PhpNot(PhpFunctionCall("\\current_user_can", [PhpString(capability)])), [PhpReturnVoid]));
		}
		if (notice.screens.length > 0) {
			// get_current_screen() is defined in the admin only; code that fires admin_notices elsewhere gets no notice that names screens.
			body.push(PhpLocal(SCREEN,
				PhpTernary(PhpFunctionCall("\\function_exists", [PhpString("get_current_screen")]), PhpFunctionCall("\\get_current_screen", []), PhpNull)));
			// The screen is none of the notice's when its ID differs from each of them.
			var other = PhpBinop("!==", PhpString(notice.screens[0]), PhpObjectProperty(PhpVar(SCREEN), "id"));
			for (index in 1...notice.screens.length) {
				other = PhpBinop("&&", other, PhpBinop("!==", PhpString(notice.screens[index]), PhpObjectProperty(PhpVar(SCREEN), "id")));
			}
			body.push(PhpIf(PhpBinop("||", PhpBinop("===", PhpNull, PhpVar(SCREEN)), PhpParenthesized(other)), [PhpReturnVoid]));
		}
		final call = if (markup) {
			PhpStaticCall("\\" + markupClass(message.className), message.methodName, [
				for (parameter in message.settings)
					PluginSettingsAdapter.record(plan, parameter)
			]);
		} else {
			final phpClass = requirePrivateClass(privateClass, message);
			// A Haxe String result may be null, which shows no notice as the empty string does.
			PhpCastString(PhpStaticCall("\\" + phpClass(message.className), message.methodName, [
				for (parameter in message.settings)
					PluginSettingsAdapter.instance(plan, parameter, phpClass)
			]));
		};
		body.push(PhpLocal(MESSAGE, call));
		body.push(PhpIf(PhpBinop("===", PhpString(""), PhpVar(MESSAGE)), [PhpReturnVoid]));
		body.push(PhpExprStmt(PhpFunctionCall("\\wp_admin_notice", [
			markup ? PhpVar(MESSAGE) : PhpFunctionCall("\\esc_html", [PhpVar(MESSAGE)]),
			PhpLongArray([
				entry("type", PhpString(notice.type)),
				entry("dismissible", PhpBool(notice.dismissible)),
				entry("id", PhpString(PluginPlanRules.noticeId(plan.slug, message.methodName)))
			])
		])));
		final who = capability == null ? "every user" : "users who have " + capability;
		final where = notice.screens.length == 0 ? "every admin screen" : "the screens " + notice.screens.join(", ");
		final documentation = new PhpMethodDoc("Shows the admin notice of "
			+ message.className
			+ "."
			+ message.methodName
			+ " to "
			+ who
			+ " on "
			+ where
			+ " when its message is not empty"
			+ (markup ? "; server HXX escaped the message." : "; the message is text, escaped here."),
			[]);
		return new PhpMethod(PhpPublic, true, false, id(PhpTargetRules.noticeMethod(message.methodName)), [], PluginPhpTarget.source(notice.location),
			PhpVoidType, body, null, documentation);
	}

	static function requirePrivateClass(privateClass:Null<String->String>, message:PluginHookCallback):String->String {
		if (privateClass == null) {
			throw new wordpresshx.cli.CliFailure("WPHX5200",
				"the admin notice message function "
				+ message.className
				+ "."
				+ message.methodName
				+ " has no private runtime", 5, "private-php-emission");
		}
		return privateClass;
	}

	static function entry(key:String, value:PhpExpr):PhpArrayEntry {
		return {key: PhpString(key), value: value};
	}

	static function id(value:String):PhpIdentifier {
		return PhpIdentifier.named(value);
	}
}
