package differential;

/** The native PHP function the generated program calls. **/
extern class Native {
	@:phpGlobalFunction("strtoupper")
	public static function upper(value:String):String;
}
