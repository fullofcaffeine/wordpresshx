package negative;

import wordpresshx.WordPress;

/** WordPress passes a notice nothing; its message function takes only settings classes. */
final class NoticeParameterValue {
	public static final definition = WordPress.plugin({
		notices: [AdminNotice.of(forPost)]
	});

	public static function forPost(postId:Int):String {
		return "Post " + postId;
	}
}
