package server_hxx;

import wordpress.hx.hxx.BlockContent;

/** A native declaration that would turn any string into a block's inner content. reflaxe.php must reject its use. */
extern class RawContent {
	@:phpGlobalFunction("strval")
	public static function forge(value:String):BlockContent;
}
