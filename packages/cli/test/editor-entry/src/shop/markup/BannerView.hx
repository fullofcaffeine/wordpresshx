package shop.markup;

import shop.Banner;
import wordpress.hx.hxx.ServerMarkup;

/** Server HXX: the editor compile sees this module as a stub. */
final class BannerView {
	public static function render(banner:Banner):ServerMarkup {
		return <p class="banner">{banner.headline}</p>;
	}
}
