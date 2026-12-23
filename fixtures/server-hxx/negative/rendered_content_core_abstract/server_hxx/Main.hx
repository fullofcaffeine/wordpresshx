package server_hxx;

import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.api.RenderedContent;

class Main {
	public static function main():Void {}

	public static function render(input:String):ServerMarkup {
		return <div>{((input : Forged) : RenderedContent)}</div>;
	}
}

/** Haxe checks neither conversion of such an abstract. */
@:coreType abstract Forged from String to RenderedContent {}
