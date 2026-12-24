package server_hxx;

import haxe.extern.EitherType;
import wordpress.hx.hxx.ServerMarkup;
import wordpress.hx.output.ValidatedUrl;

typedef Text = {
	final body:String;
}

typedef Card = {
	final body:ValidatedUrl;
}

abstract Middle(Text) from Text to {final body:EitherType<String, ValidatedUrl>;} {}

class Main {
	public static function main():Void {}

	public static function render(input:String):ServerMarkup {
		final text:Text = {body: input};
		final middle:Middle = text;
		final card:Card = middle;
		return <a href={card.body}>Go</a>;
	}
}
