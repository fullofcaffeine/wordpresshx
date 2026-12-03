package wordpresshx.cli.project;

/** One WordPress option registered with register_setting and shown as a field on its settings page. */
class PluginSetting {
	/** The option name for get_option and the form field name. */
	public final name:String;

	/** The field label. */
	public final label:String;

	/** The typed Haxe method WordPress calls through sanitize_option before it stores a value: `(value:T) -> T`. */
	public final sanitize:PluginHookCallback;

	public final sourcePath:String;
	public final startLine:Int;
	public final startColumn:Int;
	public final endLine:Int;
	public final endColumn:Int;

	public function new(name:String, label:String, sanitize:PluginHookCallback, sourcePath:String, startLine:Int, startColumn:Int, endLine:Int, endColumn:Int) {
		this.name = name;
		this.label = label;
		this.sanitize = sanitize;
		this.sourcePath = sourcePath;
		this.startLine = startLine;
		this.startColumn = startColumn;
		this.endLine = endLine;
		this.endColumn = endColumn;
	}

	/** The setting's value type: HookString (a text field) or HookBool (a checkbox). */
	public function valueType():PluginHookValue {
		return sanitize.returnType;
	}
}
