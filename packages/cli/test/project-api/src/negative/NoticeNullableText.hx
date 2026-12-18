package negative;

import wordpresshx.WordPress;

/** The text is exactly `String`: an empty string, or null, already shows no notice. */
final class NoticeNullableText {
	public static final definition = WordPress.plugin({
		notices: [AdminNotice.of(pending)]
	});

	public static function pending():Null<String> {
		return null;
	}
}
