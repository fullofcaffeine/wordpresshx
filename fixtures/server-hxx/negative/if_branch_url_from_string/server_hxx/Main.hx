package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	public static function render(link:String, linked:Bool):ServerMarkup {
		return <p><if {linked}><a href={link}>Open</a><else>Closed</if></p>;
	}
}
