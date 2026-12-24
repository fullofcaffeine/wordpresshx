package wordpresshx.api;

/**
	A term of one of the plugin's taxonomies, as `Terms.forPost` reads it.

	`name` is the stored name: WordPress filters it with KSES when it is
	saved and stores `&` as `&amp;`, so it is HTML text, as core's REST API
	gives it in `name`. Server HXX prints it with `esc_html` or `esc_attr`,
	which keep `&amp;` as it is, so a browser shows `&`. Browser code that
	shows it from a REST answer decodes its character references first.
**/
typedef Term = {
	/** The term's id (`term_id`), from 1 to 2147483647. */
	final id:Int;

	/** The stored name; `""` when WordPress holds something other than text there. */
	final name:String;

	/** The slug; `""` when WordPress holds something other than text there. */
	final slug:String;

	/** The parent term's id in a hierarchical taxonomy, `0` for a term without a parent. */
	final parentId:Int;
}
