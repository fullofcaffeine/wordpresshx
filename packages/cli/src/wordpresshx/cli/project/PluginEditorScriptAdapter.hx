package wordpresshx.cli.project;

import reflaxe.php.ir.PhpExpr;
import reflaxe.php.ir.PhpIdentifier;
import reflaxe.php.ir.PhpMethod;
import reflaxe.php.ir.PhpMethodDoc;
import reflaxe.php.ir.PhpSourceRange;
import reflaxe.php.ir.PhpStmt;
import reflaxe.php.ir.PhpType;
import reflaxe.php.ir.PhpVisibility;
import wordpress.hx.compiler.php.profile.WordPressHookRegistration;
import wordpresshx.plan.PluginPlan;

/**
	The PHP that loads the plugin's editor extensions script,
	`editor/extensions.js`, which runs its `editor` entries, in the block
	editor.

	`enqueueEditorExtensions` runs on `enqueue_block_editor_assets`, which
	WordPress 7.0 fires in every block editor: the post editor, the site
	editor, and the widgets editors of Appearance > Widgets and the
	Customizer. Those two enqueue `wp-edit-widgets` or `wp-customize-widgets`
	first, and beside them WordPress refuses `wp-editor`
	(wp_check_widget_editor_deps in wp-includes/widgets.php), which a sidebar
	needs; so the script is skipped there, on the same test. Elsewhere it is
	enqueued under the handle `wphx-<slug>-editor-extensions`, with the
	dependencies and version of its asset file, in the footer, and with the
	plugin's translations, its slug as the text domain, when it depends on
	`wp-i18n`: the rule WordPress applies to a `block.json` script that names
	a text domain. The block script is separate and registered by its
	`block.json` (PluginEditorBuild).
**/
class PluginEditorScriptAdapter {
	public static inline final ENQUEUE_METHOD = "enqueueEditorExtensions";

	/** The adapter method, or none for a plugin without `editor` entries. */
	public static function methods(plan:PluginPlan, source:PhpSourceRange):Array<PhpMethod> {
		if (plan.editor.length == 0) {
			return [];
		}
		final handle = PhpString(handleOf(plan));
		final asset = PhpVar("asset");
		final dependencies = PhpArrayRead(asset, PhpString("dependencies"));
		final body:Array<PhpStmt> = [
			PhpIf(PhpBinop("||", PhpFunctionCall("\\wp_script_is", [PhpString("wp-edit-widgets"), PhpString("enqueued")]),
				PhpFunctionCall("\\wp_script_is", [PhpString("wp-customize-widgets"), PhpString("enqueued")])),
				[PhpReturnVoid]),
			PhpAssign(asset, PhpRequire(PhpBinop(".", PhpMagicConst("__DIR__"), PhpString("/../" + PluginEditorBuild.EXTENSIONS_ASSET)), false)),
			PhpExprStmt(PhpFunctionCall("\\wp_enqueue_script", [
				handle,
				PhpFunctionCall("\\plugins_url", [
					PhpString(PluginEditorBuild.EXTENSIONS_SCRIPT),
					PhpBinop(".", PhpFunctionCall("\\dirname", [PhpMagicConst("__DIR__")]), PhpString("/" + plan.slug + ".php"))
				]),
				dependencies,
				PhpArrayRead(asset, PhpString("version")),
				PhpLongArray([
					{
						key: PhpString("in_footer"),
						value: PhpBool(true)
					}
				])
			])),
			PhpIf(PhpFunctionCall("\\in_array", [PhpString("wp-i18n"), dependencies, PhpBool(true)]), [
				PhpExprStmt(PhpFunctionCall("\\wp_set_script_translations", [handle, PhpString(plan.slug)]))
			])
		];
		return [
			new PhpMethod(PhpPublic, true, false, id(ENQUEUE_METHOD), [], source, PhpVoidType, body, null,
				new PhpMethodDoc("Loads the plugin's editor extensions script, with its translations, in every block editor except the widgets editors.", []))
		];
	}

	/** The adapter's hook registration. */
	public static function registrations(plan:PluginPlan):Array<WordPressHookRegistration> {
		return plan.editor.length == 0 ? [] : [
			new WordPressHookRegistration(Action, "enqueue_block_editor_assets", id(ENQUEUE_METHOD), 10, 0)
		];
	}

	/** The editor extensions script's handle: `wphx-` and the plugin slug, then `-editor-extensions`. */
	public static function handleOf(plan:PluginPlan):String {
		return "wphx-" + plan.slug + "-editor-extensions";
	}

	static function id(value:String):PhpIdentifier {
		return PhpIdentifier.named(value);
	}
}
