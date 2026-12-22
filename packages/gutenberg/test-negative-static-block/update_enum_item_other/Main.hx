import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.PlainText;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

enum Tone {
	@:wpValue("info") Info;
	@:wpValue("warning") Warning;
}

enum Mood {
	@:wpValue("loud") Loud;
}

class ToneAttributes {
	public final tone = Tone.Info;
	public final tones:Array<Tone> = [Warning];
}

class Main {
	static function edit(props:EditProps<ToneAttributes>):BrowserNode {
		return <div {...BlockProps.edit({})}>
			<PlainText ariaLabel="Tone" onChange={next -> EditAttributes.set(props, {tones: [Info, Mood.Loud]})} value="tone"/>
		</div>;
	}

	static function save(props:SaveProps<ToneAttributes>):BrowserNode {
		return <div {...BlockProps.save({})}>tone</div>;
	}

	static function main():Void {
		StaticBlock.register(ToneAttributes, {
			name: "wordpresshx/update-enum-item-other",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: edit,
			save: save
		});
	}
}
