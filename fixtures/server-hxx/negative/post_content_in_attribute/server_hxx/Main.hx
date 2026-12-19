package server_hxx;

import wordpress.hx.hxx.PostContent;
import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	public static function render(content:PostContent):ServerMarkup {
		return <div title={content}>{content}</div>;
	}
}
