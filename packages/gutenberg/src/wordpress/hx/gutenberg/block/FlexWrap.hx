package wordpress.hx.gutenberg.block;

/** Whether a flex layout's blocks wrap to a new line (`supports.layout`'s `flexWrap`); WordPress's default is `Wrap`. */
enum abstract FlexWrap(String) {
	var Wrap = "wrap";
	var NoWrap = "nowrap";
}
