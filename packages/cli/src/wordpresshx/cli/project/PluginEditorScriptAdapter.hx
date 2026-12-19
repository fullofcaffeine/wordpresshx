package wordpresshx.cli.project;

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
import wordpress.hx.compiler.php.profile.WordPressHookRegistration;
import wordpresshx.plan.PluginPlan;
import wordpresshx.plan.PluginPlanRules;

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

	A plugin with `Editor.metaPanel` entries also filters the block editor's
	settings (`block_editor_settings_all`): when the editor opens a post of a
	type with a panel, `editorPostMetaSettings` adds, under the plugin's own
	key (`PluginPlanRules.postMetaSettingsKey`), the post's ID and each meta
	key of the type that the current user may write in it,
	`current_user_can( 'edit_post_meta', $post_id, $key )`, the check that
	the REST API makes before it writes a meta value. The panels show only
	those fields. The site editor and the widgets editors pass no post, and
	get nothing.
**/
class PluginEditorScriptAdapter {
	public static inline final ENQUEUE_METHOD = "enqueueEditorExtensions";

	public static inline final SETTINGS_METHOD = "editorPostMetaSettings";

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
		final methods = [
			new PhpMethod(PhpPublic, true, false, id(ENQUEUE_METHOD), [], source, PhpVoidType, body, null,
				new PhpMethodDoc("Loads the plugin's editor extensions script, with its translations, in every block editor except the widgets editors.", []))
		];
		final panels = metaPanels(plan);
		if (panels.length > 0) {
			methods.push(settingsMethod(plan, panels, source));
		}
		return methods;
	}

	/** The post types of the plugin's `Editor.metaPanel` entries, in declared order. */
	static function metaPanels(plan:PluginPlan):Array<PluginPostType> {
		final panels:Array<PluginPostType> = [];
		for (entry in plan.editor) {
			final postType = entry.kind == MetaPanel ? Lambda.find(plan.postTypes, candidate -> candidate.name == entry.name) : null;
			if (postType != null) {
				panels.push(postType);
			}
		}
		return panels;
	}

	/**
		The filter of the block editor's settings. For a post of a type with a
		panel, it sets the plugin's key to the post's ID and the list of the
		type's meta keys that the current user may write in that post. Other
		settings, and settings that are not an array, pass unchanged.
	**/
	static function settingsMethod(plan:PluginPlan, panels:Array<PluginPostType>, source:PhpSourceRange):PhpMethod {
		final settings = PhpVar("settings");
		final context = PhpVar("context");
		final post = PhpVar("post");
		final writable = PhpVar("writable");
		final postId = PhpObjectProperty(post, "ID");
		final body:Array<PhpStmt> = [
			PhpIf(PhpBinop("||", PhpNot(PhpFunctionCall("\\is_array", [settings])),
				PhpNot(PhpParenthesized(PhpInstanceOf(context, "\\WP_Block_Editor_Context")))),
				[PhpReturn(settings)]),
			PhpLocal("post", PhpObjectProperty(context, "post")),
			// The site editor and the widgets editors have no post.
			PhpIf(PhpNot(PhpParenthesized(PhpInstanceOf(post, "\\WP_Post"))), [PhpReturn(settings)])
		];
		for (postType in panels) {
			final checks:Array<PhpStmt> = [PhpLocal("writable", PhpLongArray([]))];
			for (meta in postType.meta) {
				checks.push(PhpIf(PhpFunctionCall("\\current_user_can", [PhpString("edit_post_meta"), postId, PhpString(meta.key)]),
					[PhpAssign(PhpArrayAppend(writable), PhpString(meta.key))]));
			}
			checks.push(PhpAssign(PhpArrayRead(settings, PhpString(PluginPlanRules.postMetaSettingsKey(plan.slug))), PhpLongArray([
				{key: PhpString("postId"), value: postId},
				{key: PhpString("writable"), value: writable}
			])));
			body.push(PhpIf(PhpBinop("===", PhpString(postType.name), PhpObjectProperty(post, "post_type")), checks));
		}
		body.push(PhpReturn(settings));
		final types = [for (postType in panels) postType.name].join(", ");
		final documentation = new PhpMethodDoc("Tells the meta panels of "
			+ types
			+ " which meta values the current user may write in the post that the block editor opens.", [
				new PhpDocParameter(id("settings"), PhpDocType.mixed(), "The block editor settings."),
				new PhpDocParameter(id("context"), PhpDocType.mixed(), "The block editor context.")
			], PhpDocType.mixed(),
			"The settings, with the panels' answer for a post of their types.");
		return new PhpMethod(PhpPublic, true, false, id(SETTINGS_METHOD), [
			PhpParameter.named(id("settings"), null, false, false, PhpNull),
			PhpParameter.named(id("context"), null, false, false, PhpNull)
		], source, null, body, null, documentation);
	}

	/** The adapter's hook registration. */
	public static function registrations(plan:PluginPlan):Array<WordPressHookRegistration> {
		if (plan.editor.length == 0) {
			return [];
		}
		final registrations = [
			new WordPressHookRegistration(Action, "enqueue_block_editor_assets", id(ENQUEUE_METHOD), 10, 0)
		];
		if (metaPanels(plan).length > 0) {
			registrations.push(new WordPressHookRegistration(Filter, "block_editor_settings_all", id(SETTINGS_METHOD), 10, 2));
		}
		return registrations;
	}

	/** The editor extensions script's handle: `wphx-` and the plugin slug, then `-editor-extensions`. */
	public static function handleOf(plan:PluginPlan):String {
		return "wphx-" + plan.slug + "-editor-extensions";
	}

	static function id(value:String):PhpIdentifier {
		return PhpIdentifier.named(value);
	}
}
