package shop;

import shop.editor.Counter;
import shop.editor.Panel;
import shop.markup.BannerView;
import wordpresshx.WordPress;

/** A sidebar view that takes an argument. */
final class SiteSidebarViewType {
	public static final definition = WordPress.plugin({
		editor: [Editor.sidebar(Panel.labelled, {title: "Shop panel"})]
	});
}
