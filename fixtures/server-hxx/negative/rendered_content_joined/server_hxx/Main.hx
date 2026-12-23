package server_hxx;

import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.api.RenderedContent;

class Main {
	public static function main():Void {}

	public static function render(content:RenderedContent):ServerMarkup {
		final more:RenderedContent = content + "<b>more</b>";
		return <div>{more}</div>;
	}
}
