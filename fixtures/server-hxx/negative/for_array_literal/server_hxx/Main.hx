package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	public static function render(title:String):ServerMarkup {
		return <ul><for {item in ["a", "b"]}><li>{item}</li></for></ul>;
	}
}
