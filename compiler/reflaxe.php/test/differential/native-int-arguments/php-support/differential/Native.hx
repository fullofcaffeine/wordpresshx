package differential;

/** Native PHP functions that take Int arguments, which the generated program calls. **/
extern class Native {
	@:phpGlobalFunction("str_repeat")
	public static function repeat(text:String, times:Int):String;

	@:phpGlobalFunction("substr")
	public static function slice(text:String, offset:Int, length:Int):String;

	@:phpGlobalFunction("sprintf")
	public static function formatInt(format:String, value:Int):String;

	@:phpGlobalFunction("sprintf")
	public static function formatPair(format:String, word:String, count:Int):String;
}
