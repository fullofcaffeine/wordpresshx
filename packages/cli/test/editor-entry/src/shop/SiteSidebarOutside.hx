package shop;

import shop.editor.Counter;
import shop.editor.Panel;
import shop.markup.BannerView;
import wordpresshx.WordPress;

/** A sidebar view outside the editor package. */
final class SiteSidebarOutside {
	public static final definition = WordPress.plugin({
		editor: [Editor.sidebar(Helpers.view, {title: "Shop panel"})]
	});
}
