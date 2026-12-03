package fixture.settings;

final class Greeting {
	public static function cleanText(value:String):String {
		return StringTools.trim(value);
	}

	public static function keepShout(value:Bool):Bool {
		return value;
	}

	public static function sign(title:String, hook_tracer_greeting:String, hook_tracer_shout:Bool):String {
		return hook_tracer_shout ? title + " " + hook_tracer_greeting : title;
	}

	public static function greet(name:String, hook_tracer_signature:String):Reply {
		return {message: "Hello, " + name + hook_tracer_signature};
	}

	/** admin_menu passes a String, which this action leaves out: it takes only a setting. */
	public static function noteMenu(hook_tracer_shout:Bool):Void {}
}

typedef Reply = {
	final message:String;
}
