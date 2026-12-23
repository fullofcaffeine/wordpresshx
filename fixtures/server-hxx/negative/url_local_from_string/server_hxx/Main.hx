package server_hxx;

import wordpress.hx.hxx.ServerMarkup;
import wordpress.hx.output.ValidatedUrl;

class Main {
	public static function main():Void {}

	public static function render(url:String):ServerMarkup {
		final link:ValidatedUrl = url;
		return <a href={link}>Open</a>;
	}
}
