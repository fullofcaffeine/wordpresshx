package server_hxx;

import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.api.RenderedContent;

class Main {
	public static function main():Void {}

	public static function render(json:String):ServerMarkup {
		final content:RenderedContent = haxe.Json.parse(json);
		return <div>{content}</div>;
	}
}
