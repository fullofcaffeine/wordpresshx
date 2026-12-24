package server_hxx;

import haxe.extern.EitherType;
import wordpress.hx.hxx.ServerMarkup;
import wordpress.hx.hxx.Markup;

class Main {
	public static function main():Void {}

	static inline function box(bodies:Array<ServerMarkup>):ServerMarkup {
		final kept = bodies.slice(0);
		return <div>{kept[0] ?? Markup.empty()}</div>;
	}

	public static function render(inputs:Array<String>):ServerMarkup {
		inline function pass(values:EitherType<Array<String>, Array<ServerMarkup>>):ServerMarkup
			return box(values);
		return pass(inputs);
	}
}
