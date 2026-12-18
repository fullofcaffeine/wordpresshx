package server_hxx;

import wordpress.hx.hxx.PostContent;

/** A native declaration that would turn any string into a post's rendered content. reflaxe.php must reject its use. */
extern class RawPostContent {
	@:phpGlobalFunction("strval")
	public static function forge(value:String):PostContent;
}
