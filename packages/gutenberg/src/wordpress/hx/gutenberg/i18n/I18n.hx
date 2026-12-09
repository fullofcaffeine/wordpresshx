package wordpress.hx.gutenberg.i18n;

/** Exact @wordpress/i18n gettext and formatting boundary. */
@:jsRequire("@wordpress/i18n", "__")
extern function __(message:String, textDomain:String):String;

@:jsRequire("@wordpress/i18n", "_x")
extern function _x(message:String, context:String, textDomain:String):String;

@:jsRequire("@wordpress/i18n", "_n")
extern function _n(singular:String, plural:String, count:Int, textDomain:String):String;

@:jsRequire("@wordpress/i18n", "_nx")
extern function _nx(singular:String, plural:String, count:Int, context:String, textDomain:String):String;

@:jsRequire("@wordpress/i18n", "sprintf")
@:overload(function(format:String, value:Int):String {})
extern function sprintf(format:String, value:String):String;

/**
	`sprintf` with values that are each a `String` or an `Int` (printed by
	`%1$s` or `%1$d`). `wordpresshx.I18n.tr` and `trn` write it in the editor
	package for a text with values, which they limit to four.
**/
@:jsRequire("@wordpress/i18n", "sprintf")
extern function sprintfValues(format:String, values:haxe.extern.Rest<haxe.extern.EitherType<String, Int>>):String;
