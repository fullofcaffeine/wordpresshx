package wordpresshx.cli.project;

import wordpresshx.cli.project.PluginEditorBuild.PluginEditorBlock;
import wordpresshx.cli.project.PluginEditorBuild.PluginEditorCompilation;
import wordpresshx.cli.project.PluginMarkupCompiler.PluginMarkupCompilation;
import wordpresshx.plan.PluginPlan;
import wordpresshx.plan.ThemePlan;

/** Process-local handoff from one bounded compiler invocation to its build. */
class PluginCompilationRegistry {
	static final plans = new Map<String, PluginPlan>();
	static final themes = new Map<String, ThemePlan>();
	static final editors = new Map<String, PluginEditorCompilation>();
	static final editorBlocks = new Map<String, Array<PluginEditorBlock>>();
	static final markups = new Map<String, PluginMarkupCompilation>();
	static final servers = new Map<String, CompileServerSession>();
	static final externPhp = new Map<String, Map<String, String>>();

	public static function clear(projectRoot:String):Void {
		plans.remove(projectRoot);
		themes.remove(projectRoot);
		discardEditor(projectRoot);
		editorBlocks.remove(projectRoot);
		markups.remove(projectRoot);
		servers.remove(projectRoot);
		externPhp.remove(projectRoot);
	}

	/** The `externPhp` files that the current build has read: the SHA-256 of each by its path. */
	public static function putExternPhp(projectRoot:String, digests:Map<String, String>):Void {
		externPhp.set(projectRoot, digests);
	}

	/** The files of `putExternPhp`, once: null when no build has read them since the last call. */
	public static function takeExternPhp(projectRoot:String):Null<Map<String, String>> {
		final digests = externPhp.get(projectRoot);
		externPhp.remove(projectRoot);
		return digests;
	}

	/** The compile server that typed the current compilation; the settings check and the private PHP compile use it too. */
	public static function putServer(projectRoot:String, session:CompileServerSession):Void {
		servers.set(projectRoot, session);
	}

	/** The compile server of the current compilation, or null when it compiled directly. */
	public static function server(projectRoot:String):Null<CompileServerSession> {
		return servers.get(projectRoot);
	}

	public static function putMarkup(projectRoot:String, markup:PluginMarkupCompilation):Void {
		markups.set(projectRoot, markup);
	}

	/** The markup package of the current compilation, or null when the plugin has none. */
	public static function markup(projectRoot:String):Null<PluginMarkupCompilation> {
		return markups.get(projectRoot);
	}

	/** Remove the editor compilation's private directory; its block list stays until the next compilation. */
	public static function discardEditor(projectRoot:String):Void {
		final editor = editors.get(projectRoot);
		if (editor != null) {
			PluginEditorBuild.discard(editor);
			editors.remove(projectRoot);
		}
	}

	/** The theme plan of the current compilation; a project declares a theme or a plugin, never both. */
	public static function putTheme(projectRoot:String, plan:ThemePlan):Void {
		themes.set(projectRoot, plan);
	}

	public static function theme(projectRoot:String):Null<ThemePlan> {
		return themes.get(projectRoot);
	}

	public static function put(projectRoot:String, plan:PluginPlan):Void {
		plans.set(projectRoot, plan);
	}

	public static function get(projectRoot:String):Null<PluginPlan> {
		return plans.get(projectRoot);
	}

	public static function putEditor(projectRoot:String, editor:PluginEditorCompilation):Void {
		editors.set(projectRoot, editor);
		editorBlocks.set(projectRoot, editor.blocks.copy());
	}

	/** The blocks of the current compilation's editor entry; empty when the plugin has none. */
	public static function blocks(projectRoot:String):Array<PluginEditorBlock> {
		final blocks = editorBlocks.get(projectRoot);
		return blocks == null ? [] : blocks.copy();
	}

	/** The typed editor entry of the current compilation, or null when the plugin has none. */
	public static function editor(projectRoot:String):Null<PluginEditorCompilation> {
		return editors.get(projectRoot);
	}
}
