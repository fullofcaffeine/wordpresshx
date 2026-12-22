package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	public static function render(label:String):ServerMarkup {
		return <p data-count={0.5}>{label}</p>;
	}
}
