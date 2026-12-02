package wordpresshx.cli.project;

import wordpresshx.cli.project.PluginEditorBuild.PluginEditorBlock;
import wordpresshx.cli.project.PluginEditorBuild.PluginEditorCompilation;

/** Process-local handoff from one bounded compiler invocation to its build. */
class PluginCompilationRegistry {
	static final plans = new Map<String, PluginPlan>();
	static final editors = new Map<String, PluginEditorCompilation>();
	static final editorBlocks = new Map<String, Array<PluginEditorBlock>>();

	public static function clear(projectRoot:String):Void {
		plans.remove(projectRoot);
		discardEditor(projectRoot);
		editorBlocks.remove(projectRoot);
	}

	/** Remove the editor compilation's private directory; its block list stays until the next compilation. */
	public static function discardEditor(projectRoot:String):Void {
		final editor = editors.get(projectRoot);
		if (editor != null) {
			PluginEditorBuild.discard(editor);
			editors.remove(projectRoot);
		}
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
