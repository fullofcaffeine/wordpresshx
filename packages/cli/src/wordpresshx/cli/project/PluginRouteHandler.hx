package wordpresshx.cli.project;

/** Compiler-resolved public static Haxe method that serves one or more REST routes. */
class PluginRouteHandler {
	public final className:String;
	public final methodName:String;

	/** Route path parameters, typed `HookInt` or `HookString`, in handler order. */
	public final parameters:Array<PluginHookParameter>;

	/** Fields of the returned record, typed `HookString`, `HookInt`, or `HookBool`, in declaration order. */
	public final response:Array<PluginHookParameter>;

	public final sourcePath:String;
	public final startLine:Int;
	public final startColumn:Int;
	public final endLine:Int;
	public final endColumn:Int;

	public function new(className:String, methodName:String, parameters:Array<PluginHookParameter>, response:Array<PluginHookParameter>, sourcePath:String,
			startLine:Int, startColumn:Int, endLine:Int, endColumn:Int) {
		this.className = className;
		this.methodName = methodName;
		this.parameters = parameters.copy();
		this.response = response.copy();
		this.sourcePath = sourcePath;
		this.startLine = startLine;
		this.startColumn = startColumn;
		this.endLine = endLine;
		this.endColumn = endColumn;
	}

	public function identity():String {
		return className + "." + methodName;
	}
}
