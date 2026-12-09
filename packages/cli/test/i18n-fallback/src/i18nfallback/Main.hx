package i18nfallback;

import wordpresshx.I18n.tr;
import wordpresshx.I18n.trn;

/**
	tr and trn where no WordPress runs (the Haxe interpreter of `wphx test`):
	the English text with its values, `%` and `$$` as written, and the
	English plural form. test-project-api.py compares the output with a
	hand-written copy.
**/
final class Main {
	static function main():Void {
		final dish = "Tofu";
		final minutes = 1;
		final count = 3;
		final settings = {footer: "Fresh"};
		Sys.println(tr("Vegetarian"));
		Sys.println(tr('$dish (recipe)', {context: "post title"}));
		Sys.println(tr('100% of $dish, again ${dish}, $$5'));
		Sys.println(tr("50% off"));
		Sys.println(trn(minutes, 'Ready in $minutes minute', 'Ready in $minutes minutes'));
		Sys.println(trn(count, 'One book by $dish', '$count books by $dish'));
		Sys.println(trn(0, 'One item', 'No items'));
		Sys.println(tr('Card for ${settings.footer}', {comment: "the card footer"}));
	}
}
