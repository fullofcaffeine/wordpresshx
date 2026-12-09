package fixture.settings;

final class Greeting {
	public static function cleanText(value:String):String {
		return StringTools.trim(value);
	}

	public static function sign(title:String, settings:GreetingSettings):String {
		return settings.shout ? title + " " + settings.greeting : title;
	}

	public static function greet(name:String, settings:AdvancedSettings, greeting:GreetingSettings):Reply {
		return {message: greeting.greeting + ", " + name + (settings.showSignature ? settings.signature : "")};
	}

	/** admin_menu passes a String, which this action leaves out: it takes only settings. */
	public static function noteMenu(settings:GreetingSettings):Void {}

	/** The intro loader of the advanced page: what the intro lists, read from the page's settings. */
	public static function signatures(settings:AdvancedSettings):Array<Signature> {
		return [{signature: settings.signature}];
	}
}

typedef Reply = {
	final message:String;
}

/** One signature that the advanced page's intro lists. */
typedef Signature = {
	final signature:String;
}
