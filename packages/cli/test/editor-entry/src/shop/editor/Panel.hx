package shop.editor;

import wordpress.hx.gutenberg.react.ReactTypes.ReactNode;
import wordpresshx.I18n.tr;
import wordpresshx.I18n.trn;

/**
	A sidebar view. Its texts are translated: one without values or a
	comment, and five that get a `translators:` comment, from their values or
	from the `comment` option.
**/
final class Panel {
	public static function render():ReactNode {
		final shop = "Corner";
		final count = 3;
		return <div>
			<p>{tr("Shop panel")}</p>
			<p>{tr('$shop (shop)')}</p>
			<p>{trn(count, '$count item left', '$count items left')}</p>
			<p>{tr("Open", {context: "verb", comment: "a button that opens the shop"})}</p>
			<p>{tr('$shop has $count items')}</p>
			<p>{tr('$shop is open', {comment: "the name of the shop"})}</p>
		</div>;
	}

	public static function labelled(label:String):ReactNode {
		return <p>{label}</p>;
	}
}
