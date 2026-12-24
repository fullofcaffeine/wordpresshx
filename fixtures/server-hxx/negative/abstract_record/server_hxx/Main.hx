package server_hxx;

import haxe.extern.EitherType;
import wordpress.hx.hxx.ServerMarkup;

typedef Text = {
	final body:String;
}

typedef Card = {
	final body:ServerMarkup;
}

abstract Middle(Text) from Text to {final body:EitherType<String, ServerMarkup>;} {}

class Main {
	public static function main():Void {}

	public static function render(input:String):ServerMarkup {
		final text:Text = {body: input};
		final middle:Middle = text;
		final card:Card = middle;
		return <p>{card.body}</p>;
	}
}
