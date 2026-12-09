package fixture.markup;

import fixture.blocks.Banner;
import fixture.blocks.BannerSettings;
import wordpress.hx.hxx.ServerMarkup;

/** Render functions of the banner blocks: the attributes record first, then the settings. */
final class BannerView {
	public static function render(banner:Banner, settings:BannerSettings):ServerMarkup {
		return <p class="banner">{banner.headline} {settings.footer}</p>;
	}

	public static function wide(banner:Banner):ServerMarkup {
		return <p class="banner banner--wide">{banner.headline}</p>;
	}
}
