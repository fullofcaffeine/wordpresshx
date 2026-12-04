package fixture.declared;

import fixture.markup.Badge;
import wordpresshx.WordPress;

/**
	Positive tracer: callbacks on declared filters and actions, a callback
	that takes a prefix of a declared contract, a markup-package callback on a
	declared String filter, and one callback on a declared and a reviewed hook.
**/
final class Site {
	public static final definition = WordPress.plugin({
		hooks: [
			Hook.filter(Shop.priceHtml, Shop.labelPrice),
			Hook.action(Shop.orderPaid, Shop.countPaid, Priority.Late),
			Hook.filter(Shop.badge, Shop.fullBadge),
			Hook.filter(Shop.badge, Shop.shortBadge, 5),
			Hook.filter(Shop.badge, Badge.decorate, Priority.Late),
			Hook.filter(Hooks.theTitle, Shop.shortBadge)
		]
	});
}
