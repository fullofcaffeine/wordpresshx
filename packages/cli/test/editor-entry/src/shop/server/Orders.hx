package shop.server;

import wordpresshx.api.Posts;

/** Server code outside the markup package: it reads WordPress and has a PHP-only body. */
final class Orders {
	public static function sync():Void {
		#if php
		php.Global.error_log("orders: " + Posts.query({limit: 1}).length);
		#end
	}

	public static function count():Int {
		return Posts.query({limit: 5}).length;
	}

	public static function productSaved(postId:Int):Void {}
}
