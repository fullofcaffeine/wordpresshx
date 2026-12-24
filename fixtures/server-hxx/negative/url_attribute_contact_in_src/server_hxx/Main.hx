package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	public static function render(title:String):ServerMarkup {
		return <img src="mailto:a@example.test" alt={title}/>;
	}
}
