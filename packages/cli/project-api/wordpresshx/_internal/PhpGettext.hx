package wordpresshx._internal;

#if php
/**
	WordPress's gettext functions and PHP's `sprintf`, as plugin code that
	stock Haxe compiles calls them. `wordpresshx.I18n.tr` and `trn` write
	these calls; stock Haxe emits them as root-qualified global functions with
	the literal text and text domain, so `wp i18n make-pot` finds the strings
	in the generated PHP.
**/
@:phpGlobal
extern class PhpGettext {
	@:native("__") static function text(text:String, domain:String):String;
	@:native("_x") static function context(text:String, context:String, domain:String):String;
	@:native("_n") static function plural(single:String, plural:String, count:Int, domain:String):String;
	@:native("_nx") static function pluralContext(single:String, plural:String, count:Int, context:String, domain:String):String;
	static function sprintf(format:String, values:haxe.extern.Rest<String>):String;
}
#end
