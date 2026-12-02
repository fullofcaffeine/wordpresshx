package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	public static function render(count:Int, Std:String):ServerMarkup {
		return <p>{count}</p>;
	}
}
