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
	public final ratios:Array<Float> = [];

	@:wpSource(wordpress.hx.gutenberg.block.AttributeSource.Text)
	@:wpSelector(".tags__note")
	public final note = "";
}

/**
	An array whose items may be null is refused. The Int items of `[1, 2]`
	are accepted for the Float items of `ratios`, so the error is at `names`.
**/
class Main {
	static function edit(props:EditProps<TagAttributes>):BrowserNode {
		final names:Array<Null<String>> = [props.attributes.note];
		return <div {...BlockProps.edit({})}>
			<PlainText ariaLabel="Note" onChange={next -> EditAttributes.set(props, {ratios: [1, 2], tags: names})} value={props.attributes.note}/>
		</div>;
	}

	static function save(props:SaveProps<TagAttributes>):BrowserNode {
		return <div {...BlockProps.save({})}>
			<p class="tags__note">{props.attributes.note}</p>
		</div>;
	}

	static function main():Void {
		StaticBlock.register(TagAttributes, {
			name: "wordpresshx/update-nullable-items",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: edit,
			save: save
		});
	}
}
