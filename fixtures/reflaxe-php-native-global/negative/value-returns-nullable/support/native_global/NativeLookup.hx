package native_global;

extern class NativeLookup {
	@:phpGlobalFunction("getenv")
	public static function find(name:String):Null<String>;
}
