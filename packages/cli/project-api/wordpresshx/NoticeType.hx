package wordpresshx;

/**
	The type of an admin notice, which gives it WordPress's color and icon:
	the `type` of `wp_admin_notice()`. Write the constants in an
	`AdminNotice.of` call, such as `type: Warning`; they need no import
	there. This type has its own module, so that importing
	`wordpresshx.WordPress` does not bring names such as `Error` into every
	module that declares a plugin.
**/
enum abstract NoticeType(String) to String {
	/** `success`: green, for something that worked. */
	final Success = "success";

	/** `info`: blue, for information. */
	final Info = "info";

	/** `warning`: yellow, for something the user should look at. */
	final Warning = "warning";

	/** `error`: red, for something that failed or blocks the plugin. */
	final Error = "error";
}
