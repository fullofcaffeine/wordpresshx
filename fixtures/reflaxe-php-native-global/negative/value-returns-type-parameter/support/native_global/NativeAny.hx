package native_global;

/** A declared return of any type the caller picks, which here happens to be String. */
extern class NativeAny {
	@:phpGlobalFunction("strval")
	public static function make<T>(value:String):T;
}
