package wordpresshx.cli.project;

/** Compiler-resolved public static Haxe method behind one native adapter method. */
class PluginHookCallback {
	public final className:String;
	public final methodName:String;
	public final parameters:Array<PluginHookParameter>;
	public final returnType:PluginHookValue;
	public final sourcePath:String;
	public final startLine:Int;
	public final startColumn:Int;
	public final endLine:Int;
	public final endColumn:Int;

	public function new(className:String, methodName:String, parameters:Array<PluginHookParameter>, returnType:PluginHookValue, sourcePath:String,
			startLine:Int, startColumn:Int, endLine:Int, endColumn:Int) {
		this.className = className;
		this.methodName = methodName;
		this.parameters = parameters.copy();
		this.returnType = returnType;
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
