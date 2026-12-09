package shop;

import shop.editor.Counter;
import shop.editor.Panel;
import shop.markup.BannerView;
import wordpresshx.WordPress;

/** An onLoad function that takes an argument. */
final class SiteOnLoadArgument {
	public static final definition = WordPress.plugin({
		editor: [Editor.onLoad(Counter.watchWith)]
	});
}
