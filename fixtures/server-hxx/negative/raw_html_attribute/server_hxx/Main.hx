package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	public static function render(html:String):ServerMarkup {
		return <div dangerouslySetInnerHTML={html}></div>;
	}
}
