import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.PlainText;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

final class TagAttributes {
	public final tags = ["news"];

	@:wpSource(wordpress.hx.gutenberg.block.AttributeSource.Text)
	@:wpSelector(".tags__note")
	public final note = "";
}

/** An array that a block fills in another way than an array comprehension is checked by its type. */
class Main {
	static function edit(props:EditProps<TagAttributes>):BrowserNode {
		return <div {...BlockProps.edit({})}>
			<PlainText ariaLabel="Note" onChange={next -> EditAttributes.set(props, {tags: {var collected = []; collected = [next, null]; collected;}})} value={props.attributes.note}/>
		</div>;
	}

	static function save(props:SaveProps<TagAttributes>):BrowserNode {
		return <div {...BlockProps.save({})}>
			<p class="tags__note">{props.attributes.note}</p>
		</div>;
	}

	static function main():Void {
		StaticBlock.register(TagAttributes, {
			name: "wordpresshx/update-block-array",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: edit,
			save: save
		});
	}
}
