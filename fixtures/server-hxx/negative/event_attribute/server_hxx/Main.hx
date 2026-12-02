package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	public static function render(handler:String):ServerMarkup {
		return <button onclick={handler}>Save</button>;
	}
}
