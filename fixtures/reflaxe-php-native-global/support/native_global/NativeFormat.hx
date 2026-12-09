package native_global;

/** A native PHP function that returns String, used as a value, and a comment marker. */
extern class NativeFormat {
	@:phpGlobalFunction("sprintf")
	public static function format(format:String, value:String):String;

	/** Prints `value` preceded by `comment` as a block comment on the same line. */
	@:phpComment
	public static function commented(comment:String, value:String):String;
}
