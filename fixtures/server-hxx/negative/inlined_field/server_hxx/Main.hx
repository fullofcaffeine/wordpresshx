package server_hxx;

import haxe.extern.EitherType;
import wordpress.hx.hxx.ServerMarkup;

typedef Text = {
	final body:String;
}

typedef Card = {
	final body:ServerMarkup;
}

class Main {
	public static function main():Void {}

	static inline function box(card:Card):ServerMarkup {
		return <div>{card.body}</div>;
	}

	public static function render(input:String):ServerMarkup {
		final text:Text = {body: input};
		inline function pass(value:EitherType<Text, Card>):ServerMarkup
			return box(value);
		return pass(text);
	}
}
