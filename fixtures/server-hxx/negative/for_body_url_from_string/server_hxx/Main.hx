package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	public static function render(links:Array<String>):ServerMarkup {
		return <ul><for {link in links}><li><a href={link}>{link}</a></li></for></ul>;
	}
}
