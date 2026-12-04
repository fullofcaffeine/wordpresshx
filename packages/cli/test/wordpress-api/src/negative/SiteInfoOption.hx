package negative;

import wordpresshx.api.SiteInfo;

class SiteInfoOption {
	public static function name():String {
		return SiteInfo.name("blogname");
	}
}
