package server_hxx;

import wordpress.hx.hxx.BlockContent;
import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	public static function render(content:BlockContent):ServerMarkup {
		return content;
	}
}
