package fixture.redeclared;

import wordpresshx.WordPress;

/** A plugin's own contracts for two core hooks: one replaces a generated contract, the other one that the override list removes. */
final class Site {
	public static final relationship:ActionHook<(objectId:Int, ttId:String) -> Void> = Hook.declareAction("add_term_relationship");
	public static final secondaryItems:FilterHook<(items:Int) -> Int> = Hook.declareFilter("dashboard_secondary_items");

	public static final definition = WordPress.plugin({
		hooks: [
			Hook.action(relationship, Site.related),
			Hook.filter(secondaryItems, Site.fewerItems)
		]
	});

	public static function related(objectId:Int, ttId:String):Void {}

	public static function fewerItems(items:Int):Int {
		return items - 1;
	}
}
