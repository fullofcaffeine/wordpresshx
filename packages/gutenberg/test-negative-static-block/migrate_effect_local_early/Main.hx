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
		return <p {...BlockProps.save({className: "tags"})}>{props.attributes.labels.join(", ")}</p>;
	}

	static function oldSave(props:SaveProps<OldTags>):BrowserNode {
		return <p {...BlockProps.save({className: "old-tags"})}>{props.attributes.labels.join(" ")}</p>;
	}

	static function migrate(old:OldTags):Tags {
		final append = (target:Array<String>) -> target.push("new");
		append(choose(old.labels));
		return {labels: old.labels, count: old.labels.length};
	}

	static function choose(labels:Array<String>):Array<String> {
		return {
			if (labels.length > 0) {
				return labels;
			}
			[];
		};
	}

	static function main():Void {
		StaticBlock.register(Tags, {
			name: "wordpresshx/migrate-effect-local-early",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: edit,
			save: save,
			deprecations: [
				StaticBlock.deprecated(OldTags, {
					version: "0.9.0",
					save: oldSave,
					migrate: migrate
				})
			]
		});
	}
}
