package i18nfallback;

import wordpresshx.I18n.tr;

/**
	tr in code compiled to JavaScript, as the editor package is: a compile
	error until the editor half of tr exists.
**/
final class Browser {
	static function main():Void {
		trace(tr("Vegetarian"));
	}
}
