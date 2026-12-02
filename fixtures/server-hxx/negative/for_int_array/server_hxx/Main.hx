package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	public static function render(title:String):ServerMarkup {
		final counts = [1, 2];
		return <ul><for {count in counts}><li>{count}</li></for></ul>;
	}
}
