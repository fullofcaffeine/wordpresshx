package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	public static function render(color:String):ServerMarkup {
		return <p style={color}>Styled</p>;
	}
}
