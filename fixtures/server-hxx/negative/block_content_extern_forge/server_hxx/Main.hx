package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	public static function render(input:String):ServerMarkup {
		return <div>{RawContent.forge(input)}</div>;
	}
}
