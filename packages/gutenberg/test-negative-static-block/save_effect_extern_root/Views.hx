import sdk061.fixture.CalloutAttributes;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** A save view in JavaScript that the compiler never sees. */
@:native("window")
extern class Views {
	@:native("calloutSave") static function save(props:SaveProps<CalloutAttributes>):BrowserNode;
}
