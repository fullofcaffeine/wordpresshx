import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.PlainText;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

class Main {
	static function edit(props:EditProps<CalloutAttributes>):BrowserNode {
		return <div {...BlockProps.edit({})}>
			<PlainText ariaLabel="Message" onChange={next -> EditAttributes.set(props, attributes -> attributes.message, ((null : String) : String))} value={props.attributes.message}/>
		</div>;
	}

	static function main():Void {
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/update-checked-selector",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: edit,
			save: CalloutBlock.save
		});
	}
}
