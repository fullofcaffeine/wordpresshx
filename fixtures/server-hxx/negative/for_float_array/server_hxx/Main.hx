package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	public static function render(title:String):ServerMarkup {
		return <ul><for {size in [1.5, 2.5]}><li>{title}</li></for></ul>;
	}
}
