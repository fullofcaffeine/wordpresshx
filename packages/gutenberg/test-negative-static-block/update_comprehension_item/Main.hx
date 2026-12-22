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

/** Each value that an array comprehension adds is checked: here the numbers that the tags hold as JSON. */
class Main {
	static function edit(props:EditProps<TagAttributes>):BrowserNode {
		return <div {...BlockProps.edit({})}>
			<PlainText ariaLabel="Note" onChange={next -> EditAttributes.set(props, {tags: [for (tag in props.attributes.tags) (haxe.Json.parse(tag) : String)]})} value={props.attributes.note}/>
		</div>;
	}

	static function save(props:SaveProps<TagAttributes>):BrowserNode {
		return <div {...BlockProps.save({})}>
			<p class="tags__note">{props.attributes.note}</p>
		</div>;
	}

	static function main():Void {
		StaticBlock.register(TagAttributes, {
			name: "wordpresshx/update-comprehension-item",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: edit,
			save: save
		});
	}
}
