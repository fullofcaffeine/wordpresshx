import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

class Main {
	static function shout(text:String):String {
		return text.toUpperCase();
	}

	static function Line(props:{final text:String; final decorate:String->String;}):BrowserNode {
		return <p>{props.decorate(props.text)}</p>;
	}

	static function save(props:SaveProps<CalloutAttributes>):BrowserNode {
		return <div><Line text={props.attributes.message} decorate={shout} /></div>;
	}

	static function main():Void {
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/save-effect-callback-prop",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: CalloutBlock.edit,
			save: save
		});
	}
}
