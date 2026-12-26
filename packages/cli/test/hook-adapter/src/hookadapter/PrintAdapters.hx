package hookadapter;

import reflaxe.php.ir.PhpClass;
import reflaxe.php.ir.PhpClassKind;
import reflaxe.php.ir.PhpDeclaration;
import reflaxe.php.ir.PhpExpr;
import reflaxe.php.ir.PhpFile;
import reflaxe.php.ir.PhpIdentifier;
import reflaxe.php.ir.PhpSourceRange;
import wordpress.hx.compiler.php.profile.WordPressPhpPrinter;
import wordpresshx.cli.project.PluginHookAdapter;
import wordpresshx.cli.project.PluginPhpTarget;
import wordpresshx.plan.PluginPlan;
import wordpresshx.plan.PluginPlanRules;

using wordpresshx.cli.project.PluginPlanTools;

/**
	Prints the adapter class for a test-only action with parameters, a
	String filter, an Int filter, a filter whose Int argument comes before
	a settings object, and the actions of `PostTypes.saved` with the update
	flag (one of them named as the skipped argument would be) and of
	`PostTypes.restSaved` with and without the creating flag, whose
	contracts place an argument that no callback takes, and of
	`PostTypes.afterSave` with the update flag, with nothing (on core's
	posts), and with a parameter named as the adapter's `WP_Post` would be,
	whose adapters skip a post of another type, and an action and a filter
	of another plugin that pass a `WP_Post`, which their callbacks take. `test_save` and `test_count` are not reviewed contracts; the generator does not read contracts, so the public
	`Hooks` list stays unchanged. The typed methods are in
	`Acme\Probe\Runtime`: PHP 7.4, on which the adapters also run, reads
	`Private` in a namespace name as the keyword.
**/
final class PrintAdapters {
	static function main():Void {
		final onSave:PluginHookCallback = {
			className: "probe.Site",
			methodName: "onSave",
			parameters: [{name: "postId", type: HookInt}, {name: "update", type: HookBool}],
			settings: [],
			returnType: HookVoid,
			location: range(3, 2, 5, 3)
		};
		final shout:PluginHookCallback = {
			className: "probe.Site",
			methodName: "shout",
			parameters: [{name: "title", type: HookString}],
			settings: [],
			returnType: HookString,
			location: range(7, 2, 9, 3)
		};
		final keepCount:PluginHookCallback = {
			className: "probe.Site",
			methodName: "keepCount",
			parameters: [{name: "count", type: HookInt}],
			settings: [],
			returnType: HookInt,
			location: range(11, 2, 13, 3)
		};
		final stamp:PluginHookCallback = {
			className: "probe.Site",
			methodName: "stamp",
			parameters: [{name: "title", type: HookString}, {name: "postId", type: HookInt}],
			settings: [{name: "settings", className: "probe.Settings"}],
			returnType: HookString,
			location: range(15, 2, 17, 3)
		};
		// PostTypes.saved with the update flag, and PostTypes.restSaved: WordPress passes an argument that
		// no callback takes between their parameters, and restSaved a WP_Post whose ID the callback takes.
		final noteSave:PluginHookCallback = {
			className: "probe.Site",
			methodName: "noteSave",
			parameters: [{name: "postId", type: HookInt}, {name: "update", type: HookBool}],
			settings: [],
			returnType: HookVoid,
			location: range(19, 2, 21, 3)
		};
		final restSaved:PluginHookCallback = {
			className: "probe.Site",
			methodName: "restSaved",
			parameters: [{name: "postId", type: HookInt}, {name: "creating", type: HookBool}],
			settings: [],
			returnType: HookVoid,
			location: range(23, 2, 25, 3)
		};
		final firstRestSave:PluginHookCallback = {
			className: "probe.Site",
			methodName: "firstRestSave",
			parameters: [{name: "postId", type: HookInt}],
			settings: [],
			returnType: HookVoid,
			location: range(27, 2, 29, 3)
		};
		// A callback whose flag has the name that the skipped argument would get.
		final keepSave:PluginHookCallback = {
			className: "probe.Site",
			methodName: "keepSave",
			parameters: [{name: "postId", type: HookInt}, {name: "unused2", type: HookBool}],
			settings: [],
			returnType: HookVoid,
			location: range(31, 2, 33, 3)
		};
		// PostTypes.afterSave: WordPress fires wp_after_insert_post for a save of every post type, with the
		// post ID, the WP_Post, the update flag and the post before the save; the adapter receives the
		// WP_Post also when the callback takes nothing, to skip a post of another type.
		final afterSave:PluginHookCallback = {
			className: "probe.Site",
			methodName: "afterSave",
			parameters: [{name: "postId", type: HookInt}, {name: "update", type: HookBool}],
			settings: [],
			returnType: HookVoid,
			location: range(35, 2, 37, 3)
		};
		final countAfterSave:PluginHookCallback = {
			className: "probe.Site",
			methodName: "countAfterSave",
			parameters: [],
			settings: [],
			returnType: HookVoid,
			location: range(39, 2, 41, 3)
		};
		// A callback whose post ID has the name that the adapter's WP_Post would get.
		final keepPost:PluginHookCallback = {
			className: "probe.Site",
			methodName: "keepPost",
			parameters: [{name: "post", type: HookInt}],
			settings: [],
			returnType: HookVoid,
			location: range(43, 2, 45, 3)
		};
		// A WP_Post that a callback takes: transition_post_status, and a filter of another plugin with a / in its name.
		final onStatus:PluginHookCallback = {
			className: "probe.Site",
			methodName: "onStatus",
			parameters: [
				{name: "newStatus", type: HookString},
				{name: "oldStatus", type: HookString},
				{name: "post", type: HookWpPost}
			],
			settings: [],
			returnType: HookVoid,
			location: range(47, 2, 49, 3)
		};
		final labelPost:PluginHookCallback = {
			className: "probe.Site",
			methodName: "labelPost",
			parameters: [{name: "label", type: HookString}, {name: "post", type: HookWpPost}],
			settings: [{name: "settings", className: "probe.Settings"}],
			returnType: HookString,
			location: range(51, 2, 53, 3)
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
			location: range(1, 1, 1, 2),
			hookContracts: [
				{kind: Action, hookName: "save_post_probe_task", parameters: PluginPlanRules.SAVED_HOOK_ARGUMENTS},
				{kind: Action, hookName: "rest_after_insert_probe_task", parameters: PluginPlanRules.REST_SAVED_HOOK_ARGUMENTS}
			],
			hooks: [
				{
					kind: Action,
					hookName: "test_save",
					priority: 10,
					callback: onSave,
					postType: null
				},
				{
					kind: Filter,
					hookName: "the_title",
					priority: 10,
					callback: shout,
					postType: null
				},
				{
					kind: Filter,
					hookName: "test_count",
					priority: 10,
					callback: keepCount,
					postType: null
				},
				{
					kind: Filter,
					hookName: "test_stamp",
					priority: 10,
					callback: stamp,
					postType: null
				},
				{
					kind: Action,
					hookName: "save_post_probe_task",
					priority: 10,
					callback: noteSave,
					postType: null
				},
				{
					kind: Action,
					hookName: "rest_after_insert_probe_task",
					priority: 10,
					callback: restSaved,
					postType: null
				},
				{
					kind: Action,
					hookName: "rest_after_insert_probe_task",
					priority: 10,
					callback: firstRestSave,
					postType: null
				},
				{
					kind: Action,
					hookName: "save_post_probe_task",
					priority: 10,
					callback: keepSave,
					postType: null
				},
				{
					kind: Action,
					hookName: "wp_after_insert_post",
					priority: 10,
					callback: afterSave,
					postType: "probe_task"
				},
				{
					kind: Action,
					hookName: "wp_after_insert_post",
					priority: 10,
					callback: countAfterSave,
					postType: "post"
				},
				{
					kind: Action,
					hookName: "wp_after_insert_post",
					priority: 10,
					callback: keepPost,
					postType: "probe_task"
				},
				{
					kind: Action,
					hookName: "transition_post_status",
					priority: 10,
					callback: onStatus,
					postType: null
				},
				{
					kind: Filter,
					hookName: "other-plugin/post.label",
					priority: 10,
					callback: labelPost,
					postType: null
				}
			],
			routes: [],
			settingsPages: [],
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
		// The settings object a callback gets, as PluginSettingsAdapter would build it.
		final settingsObject = (settings:PluginSettingsParameter) -> PhpNew("\\Acme\\Probe\\Runtime\\" + settings.className.split(".").pop(), []);
		final methods = [
			for (callback in plan.callbacks())
				PluginHookAdapter.method(plan, callback, "Acme\\Probe\\Runtime\\Site", settingsObject, "Acme\\Probe\\Runtime\\HookPosts")
		];
		final bridge = new PhpClass(PhpClassKindClass, PhpIdentifier.named("PrivateBridge"), PhpSourceRange.at("src/probe/Site.hx", 1, 1, 1, 2), null, [],
			PluginHookAdapter.properties(plan), methods);
		final file = new PhpFile("includes/PrivateBridge.php", PluginPhpTarget.namespace(plan), true, [PhpClassDeclaration(bridge)]);
		Sys.print(new WordPressPhpPrinter().print(file).source);
	}

	static function range(startLine:Int, startColumn:Int, endLine:Int, endColumn:Int):PluginSourceRange {
		return {
			path: "src/probe/Site.hx",
			startLine: startLine,
			startColumn: startColumn,
			endLine: endLine,
			endColumn: endColumn
		};
	}
}
