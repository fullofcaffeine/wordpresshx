package server_hxx;

import wordpress.hx.hxx.ServerMarkup;
import wordpress.hx.output.KsesHtml;

class Main {
	public static function main():Void {}

	public static function render(note:KsesHtml<String>):ServerMarkup {
		return <div>{note}</div>;
	}
}
