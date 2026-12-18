package shop.markup;

import shop.Crate;
import wordpress.hx.hxx.BlockContent;
import wordpress.hx.hxx.ServerMarkup;

/** Server HXX for the crate: the editor compile sees this module as a stub. */
final class CrateView {
	/** The crate around the blocks it holds. */
	public static function render(crate:Crate, content:BlockContent):ServerMarkup {
		return <div class="crate"><p>{crate.label}</p>{content}</div>;
	}

	/** The crate without the blocks it holds. */
	public static function plain(crate:Crate):ServerMarkup {
		return <div class="crate"><p>{crate.label}</p></div>;
	}
}
