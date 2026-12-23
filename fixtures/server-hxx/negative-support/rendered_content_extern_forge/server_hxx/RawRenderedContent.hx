package server_hxx;

import wordpresshx.api.RenderedContent;

/** A native declaration that would turn any string into a post's content. reflaxe.php must reject its use. */
extern class RawRenderedContent {
	@:phpGlobalFunction("strval")
	public static function forge(value:String):RenderedContent;
}
