package server_hxx;

import wordpress.hx.hxx.ServerHxx;
import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	public static function render(title:String):String {
		final markup:ServerMarkup = ServerHxx.lower(<h1>{title}</h1>);
		return title;
	}
}
