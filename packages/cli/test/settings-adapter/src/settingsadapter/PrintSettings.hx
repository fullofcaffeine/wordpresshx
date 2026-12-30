package settingsadapter;

import reflaxe.php.ir.PhpClass;
import reflaxe.php.ir.PhpClassKind;
import reflaxe.php.ir.PhpDeclaration;
import reflaxe.php.ir.PhpFile;
import reflaxe.php.ir.PhpIdentifier;
import reflaxe.php.ir.PhpSourceRange;
import reflaxe.php.ir.PhpStmt;
import wordpress.hx.compiler.php.profile.WordPressHookKind;
import wordpress.hx.compiler.php.profile.WordPressHookRegistration;
import wordpress.hx.compiler.php.profile.WordPressPhpPrinter;
import wordpresshx.cli.project.PluginHookAdapter;
import wordpresshx.cli.project.PluginPhpTarget;
import wordpresshx.cli.project.PluginRestAdapter;
import wordpresshx.cli.project.PluginSettingsAdapter;
import wordpresshx.plan.PluginPlan;

using wordpresshx.cli.project.PluginPlanTools;

/**
	Prints the Settings API methods for three pages: two from a settings
	class with a text setting and a checkbox, the first sanitizing both, the
	second sanitizing neither and having a server HXX intro; and a third
	whose intro also takes the result of a loader, which takes the page's
	settings object and returns a list of records with an enum field. Then
	the native
	registrations, as the CLI's generator writes them into PrivateBridge.php
	and register-adapters.php. Then the adapters of a filter callback, an
	action that takes only a settings object, and two route handlers, which
	take settings classes after their WordPress values, and the hook
	registrations, whose accepted_args counts only the hook arguments. (The
	dynamic block lanes check a render adapter that takes settings; its block
	type needs the Node-only editor build.)
**/
final class PrintSettings {
	static function main():Void {
		final cleanText:PluginHookCallback = {
			className: "probe.Greeting",
			methodName: "cleanText",
			parameters: [{name: "value", type: HookString}],
			settings: [],
			returnType: HookString,
			location: range("src/probe/Greeting.hx", 4, 2, 6, 3)
		};
		final keepShout:PluginHookCallback = {
			className: "probe.Greeting",
			methodName: "keepShout",
			parameters: [{name: "value", type: HookBool}],
			settings: [],
			returnType: HookBool,
			location: range("src/probe/Greeting.hx", 8, 2, 10, 3)
		};
		final page:PluginSettingsPage = {
			className: "probe.GreetingSettings",
			slug: "probe-plugin",
			title: "Greeting settings",
			menuTitle: "Greeting settings",
			capability: "manage_options",
			settings: [
				setting("greeting", "probe_plugin_greeting", "Greeting text", TextSetting("Hello"), cleanText,
					range("src/probe/GreetingSettings.hx", 4, 25, 4, 51)),
				setting("shout", "probe_plugin_shout", "Shout it", CheckboxSetting(false), keepShout, range("src/probe/GreetingSettings.hx", 5, 20, 5, 43))
			],
			intro: null,
			introLoader: null,
			location: range("src/probe/Site.hx", 6, 4, 6, 90)
		};
		final intro:PluginHookCallback = {
			className: "probe.markup.WelcomeIntro",
			methodName: "render",
			parameters: [],
			settings: [{name: "settings", className: "probe.WelcomeSettings"}],
			returnType: HookMarkup,
			location: range("src/probe/markup/WelcomeIntro.hx", 6, 2, 8, 3)
		};
		final welcome:PluginSettingsPage = {
			className: "probe.WelcomeSettings",
			slug: "probe-plugin-welcome",
			title: "Welcome",
			menuTitle: "Welcome",
			capability: "manage_options",
			settings: [
				setting("welcome", "probe_plugin_welcome", "Welcome", TextSetting("Welcome!"), null, range("src/probe/WelcomeSettings.hx", 4, 2, 4, 33)),
				setting("loud", "probe_plugin_loud", "Loud", CheckboxSetting(true), null, range("src/probe/WelcomeSettings.hx", 5, 2, 5, 26))
			],
			intro: intro,
			introLoader: null,
			location: range("src/probe/Site.hx", 7, 4, 7, 74)
		};
		final recentSettings:PluginSettingsParameter = {name: "settings", className: "probe.RecentSettings"};
		final recent:PluginSettingsPage = {
			className: "probe.RecentSettings",
			slug: "probe-plugin-recent",
			title: "Recent notes",
			menuTitle: "Recent notes",
			capability: "manage_options",
			settings: [
				setting("heading", "probe_plugin_heading", "Heading", TextSetting("Recent"), null, range("src/probe/RecentSettings.hx", 4, 2, 4, 32))
			],
			intro: {
				className: "probe.markup.RecentIntro",
				methodName: "render",
				parameters: [],
				settings: [recentSettings],
				returnType: HookMarkup,
				location: range("src/probe/markup/RecentIntro.hx", 6, 2, 8, 3)
			},
			introLoader: {
				className: "probe.Notes",
				methodName: "recent",
				attributesName: null,
				contextName: null,
				settings: [recentSettings],
				result: ResponseList(ResponseRecord([
					{
						name: "title",
						type: ResponseValue(HookString)
					},
					{name: "status", type: ResponseStringEnum(["publish", "draft"])}
				])),
				parameter: "notes",
				location: range("src/probe/Notes.hx", 5, 2, 7, 3)
			},
			location: range("src/probe/Site.hx", 8, 4, 8, 96)
		};
		final greetingSettings:PluginSettingsParameter = {name: "settings", className: "probe.GreetingSettings"};
		final welcomeSettings:PluginSettingsParameter = {name: "welcome", className: "probe.WelcomeSettings"};
		final sign:PluginHookCallback = {
			className: "probe.Site",
			methodName: "sign",
			parameters: [{name: "title", type: HookString}],
			settings: [greetingSettings],
			returnType: HookString,
			location: range("src/probe/Site.hx", 30, 2, 32, 3)
		};
		final announce:PluginHookCallback = {
			className: "probe.Site",
			methodName: "announce",
			parameters: [],
			settings: [greetingSettings],
			returnType: HookVoid,
			location: range("src/probe/Site.hx", 42, 2, 44, 3)
		};
		final plan:PluginPlan = {
			slug: "probe-plugin",
			profile: "wp70-release",
			name: "Probe Plugin",
			description: "Probe Plugin generated by WordPressHx.",
			version: "1.0.0",
			author: "WordPressHx project",
			license: "GPL-2.0-or-later",
			updateUri: "false",
			php: {
				namespace: "Acme\\Probe"
			},
			location: range("src/probe/Site.hx", 1, 1, 1, 2),
			hookContracts: [],
			hooks: [
				{
					kind: Filter,
					hookName: "the_title",
					priority: 10,
					callback: sign,
					postType: null
				},
				{
					kind: Action,
					hookName: "admin_menu",
					priority: 10,
					callback: announce,
					postType: null
				}
			],
			routes: [],
			settingsPages: [page, welcome, recent],
			postTypes: [],
			taxonomies: [],
			blocks: [],
			editor: [],
			lifecycle: {
				activate: null,
				deactivate: null,
				uninstall: null,
				keepDataOnUninstall: false
			},
			notices: [],
			externPhp: [],
			adminPages: []
		};
		final privateClass = (className:String) -> "Private\\" + className.split(".").join("\\");
		final instance = (parameter:PluginSettingsParameter) -> PluginSettingsAdapter.instance(plan, parameter, privateClass);
		final methods = PluginSettingsAdapter.methods(plan, privateClass, className -> "Acme\\Probe\\Markup\\" + className.split(".").pop());
		methods.push(PluginHookAdapter.method(plan, sign, "Private\\probe\\Site", instance));
		methods.push(PluginHookAdapter.method(plan, announce, "Private\\probe\\Site", instance));
		final reply:Array<PluginResponseField> = [
			{name: "text", type: ResponseValue(HookString)},
			{name: "loud", type: ResponseValue(HookBool)}
		];
		methods.push(PluginRestAdapter.handlerMethod(plan, {
			className: "probe.Site",
			methodName: "greet",
			parameters: [{name: "name", type: HookString}],
			query: null,
			body: null,
			settings: [welcomeSettings],
			response: ResponseRecord(reply),
			nullable: false,
			location: range("src/probe/Site.hx", 34, 2, 36, 3)
		}, className -> "Private\\probe\\" + className.split(".").pop(), instance));
		methods.push(PluginRestAdapter.handlerMethod(plan, {
			className: "probe.Site",
			methodName: "current",
			parameters: [],
			query: null,
			body: null,
			settings: [welcomeSettings, greetingSettings],
			response: ResponseRecord(reply),
			nullable: false,
			location: range("src/probe/Site.hx", 38, 2, 40, 3)
		}, className -> "Private\\probe\\" + className.split(".").pop(), instance));
		// The intro loader's list arrives as the private runtime's Array, read through haxe_items.
		if (PluginRestAdapter.answersArrays(plan)) {
			methods.push(PluginRestAdapter.itemsMethod("\\Private\\" + PluginRestAdapter.ARRAY_CLASS, PluginPhpTarget.source(plan.location)));
		}

		final bridge = new PhpClass(PhpClassKindClass, PhpIdentifier.named("PrivateBridge"), PhpSourceRange.at("src/probe/Site.hx", 1, 1, 1, 2), null, [],
			PluginHookAdapter.properties(plan), methods);
		final printer = new WordPressPhpPrinter();
		Sys.print(printer.print(new PhpFile("includes/PrivateBridge.php", PluginPhpTarget.namespace(plan), true, [PhpClassDeclaration(bridge)])).source);
		final registrations:Array<PhpStmt> = [
			for (registration in PluginSettingsAdapter.registrations(plan).concat([
				new WordPressHookRegistration(WordPressHookKind.Filter, "the_title", PhpIdentifier.named("sign"), 10, plan.acceptedArgs(plan.hooks[0])),
				new WordPressHookRegistration(WordPressHookKind.Action, "admin_menu", PhpIdentifier.named("announce"), 10, plan.acceptedArgs(plan.hooks[1]))
			]))
				PhpExprStmt(PhpFunctionCall(registration.kind == WordPressHookKind.Filter ? "\\add_filter" : "\\add_action", [
					PhpString(registration.hookName),
					PhpCallableArray(PhpClassConst("\\Acme\\Probe\\PrivateBridge", "class"), registration.callback),
					PhpInt(registration.priority),
					PhpInt(registration.acceptedArgs)
				]))
		];
		Sys.print(printer.print(new PhpFile("includes/register-adapters.php", null, true, [], registrations)).source);
	}

	static function setting(field:String, name:String, label:String, kind:PluginSettingKind, sanitize:Null<PluginHookCallback>,
			location:PluginSourceRange):PluginSetting {
		return {
			field: field,
			name: name,
			namedOption: false,
			label: label,
			kind: kind,
			sanitize: sanitize,
			location: location
		};
	}

	static function range(path:String, startLine:Int, startColumn:Int, endLine:Int, endColumn:Int):PluginSourceRange {
		return {
			path: path,
			startLine: startLine,
			startColumn: startColumn,
			endLine: endLine,
			endColumn: endColumn
		};
	}
}
