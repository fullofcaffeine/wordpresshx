package native_global;

extern class NativeVar {
	@:phpGlobalFunction("trim")
	public static var trim:String->String;
}
