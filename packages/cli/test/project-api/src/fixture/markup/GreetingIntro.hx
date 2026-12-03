package fixture.markup;

import wordpress.hx.hxx.ServerMarkup;

/**
	Settings page intros for the project API fixtures. An intro takes one
	parameter per setting of its page, named after the option.
**/
final class GreetingIntro {
	public static function render(hook_tracer_greeting:String, hook_tracer_shout:Bool):ServerMarkup {
		return <p class="greeting-intro" data-greeting={hook_tracer_greeting}>{hook_tracer_greeting}<if {hook_tracer_shout}>!</if></p>;
	}

	public static function text(hook_tracer_greeting:String):ServerMarkup {
		return <p>{hook_tracer_greeting}</p>;
	}

	public static function plain(hook_tracer_greeting:String):String {
		return hook_tracer_greeting;
	}

	public static function maybe(hook_tracer_greeting:String):Null<ServerMarkup> {
		return null;
	}

	public static function shout(hook_tracer_greeting:Bool):ServerMarkup {
		return <p>Shout</p>;
	}

	public static function reversed(hook_tracer_shout:Bool, hook_tracer_greeting:String):ServerMarkup {
		return <p>{hook_tracer_greeting}</p>;
	}

	public static function renamed(greeting:String):ServerMarkup {
		return <p>{greeting}</p>;
	}

	public static function none():ServerMarkup {
		return <p>Settings</p>;
	}
}
