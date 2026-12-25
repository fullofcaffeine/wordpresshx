import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.PlainText;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

enum abstract Tone(String) {
	final Info = "info";
	final Warning = "warning";
}

class Tones {
	public static final usual = Tone.Info;
}

class ToneAttributes {
	public final tone:Tone = Tones.usual;
	public final title = "";
}

class Main {
	static function edit(props:EditProps<ToneAttributes>):BrowserNode {
		return <div {...BlockProps.edit({})}>
			<PlainText ariaLabel="Tone" onChange={next -> EditAttributes.set(props, {title: next})} value="tone"/>
		</div>;
	}

	static function save(props:SaveProps<ToneAttributes>):BrowserNode {
		return <div {...BlockProps.save({})}>tone</div>;
	}

	static function main():Void {
		StaticBlock.register(ToneAttributes, {
			name: "wordpresshx/set-default-not-constant",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: edit,
			save: save
		});
	}
}
