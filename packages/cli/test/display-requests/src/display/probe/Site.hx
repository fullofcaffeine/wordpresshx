package display.probe;

import wordpresshx.CoreHooks;
import wordpresshx.WordPress;

/**
	The plugin that test-display-requests.py asks about, as an editor does:
	hover, completion, signature help, definitions and usages in the entries
	of its hooks list. The route, the settings page, the admin notice and the
	activation callback are there so that a display request types those
	declarations too; test/editor-entry has the blocks and editor entries.
**/
final class Site {
	public static final definition = WordPress.plugin({
		hooks: [
			Hook.action(Hooks.init, countInit),
			Hook.filter(Hooks.theTitle, filterTitle),
			Hook.filter(Hooks.theTitle, Titles.bracket, Priority.Late),
			Hook.filter(CoreHooks.theContent, Titles.bracket, Priority.of(5)),
			Hook.action(orderPaid, Titles.notePaid, Priority.Late)
		],
		routes: [Rest.get("/titles/{id}", UserCan(EditPosts), Titles.show)],
		settings: [
			SettingsPage.of(TitleSettings, {
				sanitize: {suffix: Titles.cleanSuffix}
			})
		],
		notices: [
			AdminNotice.of(Titles.missingSuffix, {type: Warning, capability: ManageOptions, screens: [Dashboard, TitleSettings]})
		],
		onActivate: Titles.activate
	});

	/** A WooCommerce action, which `Hooks` does not review. */
	public static final orderPaid:ActionHook<(orderId:Int) -> Void> = Hook.declareAction("woocommerce_payment_complete");

	static var initCalls = 0;

	public static function countInit():Void {
		initCalls++;
	}

	public static function filterTitle(title:String, postId:Int, settings:TitleSettings):String {
		return postId > 0 ? title + settings.suffix + initCalls : title;
	}
}
