package server_hxx;

import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.api.RenderedContent;

class Main {
	public static function main():Void {}

	public static function render(content:RenderedContent):ServerMarkup {
		return <div title={content}>{content}</div>;
	}
}
