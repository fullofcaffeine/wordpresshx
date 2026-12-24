package server_hxx;

import haxe.extern.EitherType;
import wordpress.hx.hxx.ServerMarkup;

class Text {
	final body:String;

	public function new(body:String)
		this.body = body;

	public function get():String
		return body;
}

class Card {
	final body:ServerMarkup;

	public function new(body:ServerMarkup)
		this.body = body;

	public function get():ServerMarkup
		return body;
}

class Main {
	public static function main():Void {}

	public static function render(input:String):ServerMarkup {
		final text = new Text(input);
		inline function box(card:Card):ServerMarkup
			return <div>{card.get()}</div>;
		inline function pass(value:EitherType<Text, Card>):ServerMarkup
			return box(value);
		return pass(text);
	}
}
