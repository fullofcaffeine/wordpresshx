package server_hxx;

import haxe.extern.EitherType;
import wordpress.hx.hxx.ServerMarkup;
import wordpress.hx.output.ValidatedUrl;

class Main {
	public static function main():Void {}

	static inline function link(urls:Array<ValidatedUrl>):ServerMarkup {
		return urls.length > 0 ? <a href={urls[0]}>Go</a> : <p>None</p>;
	}

	public static function render(inputs:Array<String>):ServerMarkup {
		inline function pass(values:EitherType<Array<String>, Array<ValidatedUrl>>):ServerMarkup
			return link(values);
		return pass(inputs);
	}
}
