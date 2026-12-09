package fixture.markup;

import fixture.settings.AdvancedSettings;
import fixture.settings.Greeting.Signature;
import fixture.settings.GreetingSettings;
import wordpress.hx.hxx.ServerMarkup;

/**
	Settings page intros for the project API fixtures. An intro takes its
	page's settings class.
**/
final class GreetingIntro {
	public static function render(settings:GreetingSettings):ServerMarkup {
		return <p class="greeting-intro" data-greeting={settings.greeting}>{settings.greeting}<if {settings.shout}>!</if></p>;
	}

	public static function plain(settings:GreetingSettings):String {
		return settings.greeting;
	}

	public static function maybe(settings:GreetingSettings):Null<ServerMarkup> {
		return null;
	}

	public static function advanced(settings:AdvancedSettings):ServerMarkup {
		return <p>{settings.signature}</p>;
	}

	public static function optional(?settings:GreetingSettings):ServerMarkup {
		return <p>Settings</p>;
	}

	public static function signatures(settings:AdvancedSettings, signatures:Array<Signature>):ServerMarkup {
		return <ul><for {entry in signatures}><li>{entry.signature}</li></for></ul>;
	}

	public static function titled(settings:GreetingSettings, titles:Array<Signature>):ServerMarkup {
		return <ul><for {entry in titles}><li>{entry.signature}</li></for></ul>;
	}

	public static function none():ServerMarkup {
		return <p>Settings</p>;
	}
}
