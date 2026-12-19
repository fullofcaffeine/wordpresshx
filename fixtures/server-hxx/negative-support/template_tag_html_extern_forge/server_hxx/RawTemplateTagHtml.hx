package server_hxx;

import wordpress.hx.hxx.TemplateTagHtml;

/** A native declaration that would turn any string into the HTML of a template tag. reflaxe.php must reject its use. */
extern class RawTemplateTagHtml {
	@:phpGlobalFunction("strval")
	public static function forge(value:String):TemplateTagHtml;
}
