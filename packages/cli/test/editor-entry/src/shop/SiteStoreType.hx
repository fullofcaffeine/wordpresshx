package shop;

import shop.editor.Counter;
import shop.editor.Panel;
import shop.markup.BannerView;
import wordpresshx.WordPress;

/** A store entry that names an Int field. */
final class SiteStoreType {
	public static final definition = WordPress.plugin({
		editor: [Editor.store(Counter.count)]
	});
}
