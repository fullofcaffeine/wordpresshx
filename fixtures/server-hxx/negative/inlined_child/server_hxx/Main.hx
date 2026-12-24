package server_hxx;

import haxe.extern.EitherType;
import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	/** Haxe puts `input` in the place of `body`, where the markup checked that the child is ServerMarkup. **/
	public static function render(input:String):ServerMarkup {
		inline function box(body:ServerMarkup):ServerMarkup
			return <div>{body}</div>;
		inline function pass(value:EitherType<String, ServerMarkup>):ServerMarkup
			return box(value);
		return pass(input);
	}
}
