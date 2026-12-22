package server_hxx;

import wordpress.hx.hxx.ServerMarkup;
import wordpress.hx.output.Url;

class Main {
	public static function main():Void {}

	public static function render(title:String):ServerMarkup {
		return <a href={Url.literal("/&amp;#47;other.test/x")}>{title}</a>;
	}
}
