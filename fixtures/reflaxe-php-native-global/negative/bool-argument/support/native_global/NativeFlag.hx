package native_global;

/** A native function whose parameter is a Bool, which reflaxe.php does not pass to PHP. */
extern class NativeFlag {
	@:phpGlobalFunction("var_export")
	public static function export(value:Bool, asText:Bool):String;
}
