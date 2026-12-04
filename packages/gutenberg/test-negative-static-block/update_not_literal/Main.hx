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
			<PlainText ariaLabel="Message" onChange={next -> { final update = {message: next}; EditAttributes.set(props, update); }} value={props.attributes.message}/>
		</div>;
	}

	static function main():Void {
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/update-not-literal",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: edit,
			save: CalloutBlock.save
		});
	}
}
