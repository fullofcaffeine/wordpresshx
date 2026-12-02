package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	public static function render(items:Array<String>):ServerMarkup {
		return <ul><for {wordpress in items}><li>{wordpress}</li></for></ul>;
	}
}
