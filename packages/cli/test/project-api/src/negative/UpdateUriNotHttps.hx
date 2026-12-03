package negative;

import wordpresshx.WordPress;

final class UpdateUriNotHttps {
	public static final definition = WordPress.plugin({updateUri: "http://updates.example.com/hook-tracer/"});
}
