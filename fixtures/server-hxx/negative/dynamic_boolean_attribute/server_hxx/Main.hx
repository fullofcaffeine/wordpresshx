package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	public static function render(done:String):ServerMarkup {
		return <button disabled={done == "yes"}>Save</button>;
	}
}
