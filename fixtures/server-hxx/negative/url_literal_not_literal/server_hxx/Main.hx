package server_hxx;

import wordpress.hx.hxx.ServerMarkup;
import wordpress.hx.output.Url;

class Main {
	public static function main():Void {}

	public static function render(path:String):ServerMarkup {
		return <a href={Url.literal(path)}>Open</a>;
	}
}
