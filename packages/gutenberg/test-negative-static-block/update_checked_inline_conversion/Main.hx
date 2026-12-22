import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.PlainText;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** Converts to String only through an inline @:to, so it is not a String value. */
abstract Label(Int) {
	public function new(value:Int) {
		this = value;
	}

	@:to inline function toText():String {
		return "label";
	}
}

class Main {
	static function edit(props:EditProps<CalloutAttributes>):BrowserNode {
		return <div {...BlockProps.edit({})}>
			<PlainText ariaLabel="Message" onChange={next -> EditAttributes.set(props, {message: (new Label(7) : String)})} value={props.attributes.message}/>
		</div>;
	}

	static function main():Void {
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/update-checked-inline-conversion",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: edit,
			save: CalloutBlock.save
		});
	}
}
