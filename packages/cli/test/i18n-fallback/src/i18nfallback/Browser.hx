package i18nfallback;

import wordpresshx.I18n.tr;

/**
	tr in code compiled to JavaScript, as the editor package is: it writes
	`@wordpress/i18n`'s `__` with the literal text and the plugin's slug.
**/
final class Browser {
	static function main():Void {
		trace(tr("Vegetarian"));
	}
}
