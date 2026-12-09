package lifecycle.probe;

/** The WordPress option functions the probe calls, as global PHP functions. */
@:phpGlobal
extern class Wp {
	static function get_option(option:String, fallback:String):OptionValue;
	static function update_option(option:String, value:String, autoload:Bool):Bool;
	static function delete_option(option:String):Bool;
	static function get_site_option(option:String, fallback:String):OptionValue;
	static function update_site_option(option:String, value:String):Bool;
	static function get_current_blog_id():Int;
	static function is_string(value:OptionValue):Bool;
	static function strval(value:OptionValue):String;
}
