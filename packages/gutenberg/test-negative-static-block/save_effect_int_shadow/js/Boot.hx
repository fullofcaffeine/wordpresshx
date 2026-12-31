package js;

/** A project-defined implementation is opaque even with the standard path and method name. */
extern class Boot {
	private static function __instanceof<A, B>(input:A, token:B):Bool;

	// The compiler also needs these declarations to type the JS standard library.
	static function __downcastCheck<A, B>(input:A, token:B):Bool;
	static function __string_rec<T>(value:T, indent:String):String;
	static function getClass<T>(value:T):Class<T>;
	static function isClass<T>(value:T):Bool;
	static function isEnum<T>(value:T):Bool;
}
