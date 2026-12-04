package acme.site;

import wordpresshx.api.SiteInfo;

/**
	A scaffold-style entry class: `wphx new` names every project's entry
	class `Site`. It must be able to import `SiteInfo` without a name clash.
**/
final class Site {
	public static function heading():String {
		return SiteInfo.name() + ": " + SiteInfo.description();
	}
}
