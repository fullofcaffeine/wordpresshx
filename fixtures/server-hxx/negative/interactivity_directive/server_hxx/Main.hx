package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	public static function render(store:String):ServerMarkup {
		return <div data-wp-interactive={store}>Counter</div>;
	}
}
