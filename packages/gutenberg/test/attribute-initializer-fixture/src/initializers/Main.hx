package initializers;

import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.PlainText;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

enum PanelTone {
	@:wpValue("info") Info;
	@:wpValue("warning") Warning;
}

private final class PanelDefaults {
	public static inline final LIMIT = 10;
}

/** One attribute of each kind that a field initializer can declare. */
final class PanelAttributes {
	public final title = "Untitled";
	public final count = 3;
	public final limit = PanelDefaults.LIMIT;
	public final offset = -2;
	public final ratio = .5;
	public final scale:Float = 2;
	public final open = false;
	public final tone = PanelTone.Warning;
	public final tags = ["news", "sport"];

	@:wpSource(wordpress.hx.gutenberg.block.AttributeSource.Text)
	@:wpSelector(".panel__note")
	public final note = "";
}

/** A static block whose edit view sets two attributes with one object literal. */
final class Main {
	static function edit(props:EditProps<PanelAttributes>):BrowserNode {
		final attributes = props.attributes;
		return <div {...BlockProps.edit({})}>
			<PlainText ariaLabel="Note" onChange={next -> EditAttributes.set(props, {note: next, count: attributes.count + 1})} value={attributes.note}/>
		</div>;
	}

	static function save(props:SaveProps<PanelAttributes>):BrowserNode {
		return <div {...BlockProps.save({})}>
			<p class="panel__note">{props.attributes.note}</p>
		</div>;
	}

	public static function main():Void {
		StaticBlock.register(PanelAttributes, {
			name: "wordpresshx/panel",
			title: "Initializer fixture",
			category: BlockCategory.Widgets,
			edit: edit,
			save: save
		});
	}
}
