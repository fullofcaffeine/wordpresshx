package native_global;

/** A native declaration that would create Branded values without Branded's own code. */
extern class NativeBrand {
	@:phpGlobalFunction("strval")
	public static function make(value:String):Branded;
}
