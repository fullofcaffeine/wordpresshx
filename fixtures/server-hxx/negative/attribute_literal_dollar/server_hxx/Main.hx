package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	public static function render(id:String):ServerMarkup {
		return <a href='/todos/$id'>Open</a>;
	}
}
