package restadapter;

import reflaxe.php.ir.PhpClass;
import reflaxe.php.ir.PhpClassKind;
import reflaxe.php.ir.PhpDeclaration;
import reflaxe.php.ir.PhpFile;
import reflaxe.php.ir.PhpIdentifier;
import reflaxe.php.ir.PhpQualifiedName;
import reflaxe.php.ir.PhpSourceRange;
import wordpress.hx.compiler.php.profile.WordPressPhpPrinter;
import wordpresshx.cli.project.PluginRestAdapter;
import wordpresshx.plan.PluginPlan;

/**
	Prints the REST adapter methods for a capability route with an Int path
	parameter, a public route without parameters, a public route with a
	String path parameter, a public route whose handler returns
	`Null<Record>`, one that returns an array of records with an array
	field, one that returns a record with a nested record and an array
	field, and one whose answer holds enum abstracts over `String` and
	`Int` in a field, in an array, and in a nested record. The registration
	(`registerRestRoutes`) is checked by the compiler profile's own test.
**/
final class PrintRestAdapters {
	static function main():Void {
		final show:PluginRouteHandler = {
			className: "probe.Notes",
			methodName: "show",
			parameters: [{name: "id", type: HookInt}],
			settings: [],
			response: ResponseRecord([
				{name: "id", type: ResponseValue(HookInt)},
				{name: "title", type: ResponseValue(HookString)},
				{name: "done", type: ResponseValue(HookBool)}
			]),
			nullable: false,
			location: range(3, 2, 5, 3)
		};
		final status:PluginRouteHandler = {
			className: "probe.Notes",
			methodName: "status",
			parameters: [],
			settings: [],
			response: ResponseRecord([{name: "ok", type: ResponseValue(HookBool)}]),
			nullable: false,
			location: range(7, 2, 9, 3)
		};
		final greet:PluginRouteHandler = {
			className: "probe.Notes",
			methodName: "greet",
			parameters: [{name: "name", type: HookString}],
			settings: [],
			response: ResponseRecord([{name: "message", type: ResponseValue(HookString)}]),
			nullable: false,
			location: range(11, 2, 13, 3)
		};
		final find:PluginRouteHandler = {
			className: "probe.Notes",
			methodName: "find",
			parameters: [{name: "id", type: HookInt}],
			settings: [],
			response: ResponseRecord([
				{name: "id", type: ResponseValue(HookInt)},
				{name: "title", type: ResponseValue(HookString)}
			]),
			nullable: true,
			location: range(15, 2, 17, 3)
		};
		// Array<{id:Int, tags:Array<String>}>: a list of records, each with a list of strings.
		final recent:PluginRouteHandler = {
			className: "probe.Notes",
			methodName: "recent",
			parameters: [],
			settings: [],
			response: ResponseList(ResponseRecord([
				{name: "id", type: ResponseValue(HookInt)},
				{name: "tags", type: ResponseList(ResponseValue(HookString))}
			])),
			nullable: false,
			location: range(19, 2, 21, 3)
		};
		// {site:String, author:{name:String, posts:Int}, counts:Array<Int>}: a nested record and a list field.
		final summary:PluginRouteHandler = {
			className: "probe.Notes",
			methodName: "summary",
			parameters: [],
			settings: [],
			response: ResponseRecord([
				{name: "site", type: ResponseValue(HookString)},
				{
					name: "author",
					type: ResponseRecord([
						{name: "name", type: ResponseValue(HookString)},
						{name: "posts", type: ResponseValue(HookInt)}
					])
				},
				{name: "counts", type: ResponseList(ResponseValue(HookInt))}
			]),
			nullable: false,
			location: range(23, 2, 25, 3)
		};
		// {shade:Shade, ranks:Array<Rank>, owner:{name:String, rank:Rank}}, where
		// Shade is an enum abstract over String and Rank one over Int.
		final palette:PluginRouteHandler = {
			className: "probe.Notes",
			methodName: "palette",
			parameters: [],
			settings: [],
			response: ResponseRecord([
				{name: "shade", type: ResponseStringEnum(["light", "dark", "o'clock"])},
				{name: "ranks", type: ResponseList(ResponseIntEnum([-1, 2]))},
				{
					name: "owner",
					type: ResponseRecord([
						{name: "name", type: ResponseValue(HookString)},
						{name: "rank", type: ResponseIntEnum([-1, 2])}
					])
				}
			]),
			nullable: false,
			location: range(27, 2, 29, 3)
		};
		final routes:Array<PluginRoute> = [
			{
				namespace: "probe/v1",
				path: "/notes/(?P<id>\\d+)",
				permission: RouteCapability("edit_posts"),
				handler: show
			},
			{
				namespace: "probe/v1",
				path: "/status",
				permission: RoutePublic,
				handler: status
			},
			{
				namespace: "probe/v1",
				path: "/greetings/(?P<name>[^/]+)",
				permission: RoutePublic,
				handler: greet
			},
			{
				namespace: "probe/v1",
				path: "/found/(?P<id>\\d+)",
				permission: RoutePublic,
				handler: find
			},
			{
				namespace: "probe/v1",
				path: "/recent",
				permission: RoutePublic,
				handler: recent
			},
			{
				namespace: "probe/v1",
				path: "/summary",
				permission: RoutePublic,
				handler: summary
			},
			{
				namespace: "probe/v1",
				path: "/palette",
				permission: RoutePublic,
				handler: palette
			}
		];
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
			location: {
				path: "src/probe/Site.hx",
				startLine: 1,
				startColumn: 1,
				endLine: 1,
				endColumn: 2
			},
			hookContracts: [],
			hooks: [],
			routes: routes,
			settingsPages: [],
			postTypes: [],
			blocks: [],
			editor: [],
			lifecycle: {
				activate: null,
				deactivate: null,
				uninstall: null,
				keepDataOnUninstall: false
			}
		};
		final source = PhpSourceRange.at("src/probe/Site.hx", 1, 1, 1, 2);
		// The private runtime's classes, such as probe.Notes and the Haxe Array_hx, under one
		// prefix. Not Private\Probe: PHP 7.4, on which the adapters also run, reads `Private`
		// in a namespace name as the keyword.
		final privateClass = (className:String) -> "Acme\\Probe\\Runtime\\" + className.split(".").pop();
		final methods = [
			PluginRestAdapter.handlerMethod(plan, show, privateClass, _ -> throw "no settings"),
			PluginRestAdapter.handlerMethod(plan, status, privateClass, _ -> throw "no settings"),
			PluginRestAdapter.handlerMethod(plan, greet, privateClass, _ -> throw "no settings"),
			PluginRestAdapter.handlerMethod(plan, find, privateClass, _ -> throw "no settings"),
			PluginRestAdapter.handlerMethod(plan, recent, privateClass, _ -> throw "no settings"),
			PluginRestAdapter.handlerMethod(plan, summary, privateClass, _ -> throw "no settings"),
			PluginRestAdapter.handlerMethod(plan, palette, privateClass, _ -> throw "no settings"),
			PluginRestAdapter.itemsMethod("\\Acme\\Probe\\Runtime\\Array_hx", source),
			PluginRestAdapter.permissionMethod("edit_posts", source)
		];
		for (route in routes) {
			PluginRestAdapter.registration(route);
		}
		final bridge = new PhpClass(PhpClassKindClass, PhpIdentifier.named("PrivateBridge"), source, null, [], [], methods);
		final file = new PhpFile("includes/PrivateBridge.php", PhpQualifiedName.relative("Acme\\Probe"), true, [PhpClassDeclaration(bridge)]);
		Sys.print(new WordPressPhpPrinter().print(file).source);
	}

	static function range(startLine:Int, startColumn:Int, endLine:Int, endColumn:Int):PluginSourceRange {
		return {
			path: "src/probe/Notes.hx",
			startLine: startLine,
			startColumn: startColumn,
			endLine: endLine,
			endColumn: endColumn
		};
	}
}
