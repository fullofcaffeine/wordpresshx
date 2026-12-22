package comments;

import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.CommentAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** What `decode` reads, an enum value as its `@:wpValue` string. */
typedef Decoded = {
	final title:String;
	final count:Int;
	final offset:Int;
	final ratio:Float;
	final open:Bool;
	final tone:String;
	final tags:Array<String>;
	final sizes:Array<Int>;
	final weights:Array<Float>;
	final flags:Array<Bool>;
}

/**
	Every kind of read that `isEligible` can make from a block comment. The runtime
	check (verify-static-block-runtime.mjs) calls `decode` with the comments
	of test/expected/comment-attributes.json, and the block registers
	`isEligible`, which calls `decode`, so the effect check (`WPX6123`) reads
	each kind of read.
**/
final class Reads {
	@:keep
	public static function decode(comment:CommentAttributes<Kinds>):Decoded {
		return {
			title: comment.title,
			count: comment.count,
			offset: comment.offset,
			ratio: comment.ratio,
			open: comment.open,
			tone: wire(comment.tone),
			tags: comment.tags,
			sizes: comment.sizes,
			weights: comment.weights,
			flags: comment.flags
		};
	}

	public static function isEligible(comment:CommentAttributes<Kinds>):Bool {
		return decode(comment).title != "untitled";
	}

	static function wire(tone:Tone):String {
		return switch tone {
			case Info: "info";
			case Warning: "warning";
		};
	}

	static function edit(props:EditProps<Kinds>):BrowserNode {
		return <p {...BlockProps.edit({className: "kinds"})}>{props.attributes.note}</p>;
	}

	static function save(props:SaveProps<Kinds>):BrowserNode {
		return <p {...BlockProps.save({className: "kinds"})}><span class="kinds__note">{props.attributes.note}</span></p>;
	}

	static function keep(old:Kinds):Kinds {
		return old;
	}

	public static function main():Void {
		StaticBlock.register(Kinds, {
			name: "wordpresshx/comment-kinds",
			title: "Comment kinds",
			category: BlockCategory.Text,
			edit: edit,
			save: save,
			deprecations: [
				StaticBlock.deprecated(Kinds, {
					version: "1.0.0",
					save: save,
					migrate: keep,
					isEligible: isEligible
				})
			]
		});
	}
}
