package native_global;

/** A native PHP function that returns String, used as a value, and a comment marker. */
extern class NativeFormat {
	@:phpGlobalFunction("sprintf")
	public static function format(format:String, value:String):String;

	/** Prints `comment` as a block comment on its own line, and `value` on the next line. */
	@:phpComment
	public static function commented(comment:String, value:String):String;
}
