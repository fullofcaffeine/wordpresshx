import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.PlainText;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

enum abstract Tone(String) from String {
	final Info = "info";
	final Warning = "warning";
}

class ToneAttributes {
	public final tone = Tone.Info;
}

class Main {
	static function edit(props:EditProps<ToneAttributes>):BrowserNode {
		return <div {...BlockProps.edit({})}>
			<PlainText ariaLabel="Tone" onChange={next -> EditAttributes.set(props, {tone: Warning})} value="tone"/>
		</div>;
	}

	static function save(props:SaveProps<ToneAttributes>):BrowserNode {
		return <div {...BlockProps.save({})}>tone</div>;
	}

	static function main():Void {
		StaticBlock.register(ToneAttributes, {
			name: "wordpresshx/set-from-string",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: edit,
			save: save
		});
	}
}
