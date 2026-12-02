package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

/** A native declaration that would turn any string into ServerMarkup. reflaxe.php must reject its use. */
extern class RawMarkup {
	@:phpGlobalFunction("strval")
	public static function forge(value:String):ServerMarkup;
}
