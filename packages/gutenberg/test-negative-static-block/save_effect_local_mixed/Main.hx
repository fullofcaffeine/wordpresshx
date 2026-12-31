import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

class Main {
	static function edit(props:EditProps<Tags>):BrowserNode {
		return <p {...BlockProps.edit({className: "tags"})}>{props.attributes.labels.join(", ")}</p>;
	}

	static function save(props:SaveProps<Tags>):BrowserNode {
		final labels = props.attributes.labels.copy();
		final append = (target:Array<String>) -> target.push("new");
		append(labels);
		append(props.attributes.labels);
		append(labels);
		return <p {...BlockProps.save({className: "tags"})}>{labels.join(", ")}</p>;
	}

	static function main():Void {
		StaticBlock.register(Tags, {
			name: "wordpresshx/save-effect-local-mixed",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: edit,
			save: save
		});
	}
}
