package shop;

import shop.editor.Counter;
import shop.editor.Panel;
import shop.markup.BannerView;
import wordpresshx.WordPress;

/** A sidebar view that is a markup function, which this compile sees as a stub. */
final class SiteSidebarMarkup {
	public static final definition = WordPress.plugin({
		editor: [Editor.sidebar(BannerView.render, {title: "Shop panel"})]
	});
}
