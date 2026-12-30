package comments;

import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.CommentAttributes;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

using haxe.EnumTools.EnumValueTools;

/** What `decode` reads, an enum value as its `@:wpValue` string. */
typedef Decoded = {
	final title:String;
	final count:Int;
	final offset:Int;
	final ratio:Float;
	final open:Bool;
	final tone:String;
	final mood:String;
	final tones:Array<String>;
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
	/** The parameter has the name of this package, which the reads must not mistake for it. */
	@:keep
	public static function decode(comments:CommentAttributes<Kinds>):Decoded {
		return {
			title: comments.title,
			count: comments.count,
			offset: comments.offset,
			ratio: comments.ratio,
			open: comments.open,
			tone: comments.tone.getIndex() == Tone.Warning.getIndex() ? "warning" : "info",
			mood: switch comments.mood {
				case Calm: "calm";
				case Loud: "loud";
			},
			tones: comments.tones.map(wire),
			tags: comments.tags,
			sizes: comments.sizes,
			weights: comments.weights,
			flags: comments.flags
		};
	}

	/** An array that a read returns is a copy, so the effect check admits sorting it. */
	public static function isEligible(comment:CommentAttributes<Kinds>):Bool {
		final tags = comment.tags;
		tags.sort((left, right) -> left < right ? -1 : 1);
		return tags[0] == "archived" || decode(comment).title != "untitled";
	}

	static function wire(tone:Tone):String {
		return switch tone {
			case Info: "info";
			case Warning: "warning";
		};
	}

	static function edit(props:EditProps<Kinds>):BrowserNode {
		// The constructors of `Mood` are private to the module of `Kinds`, but its attribute can be read and written.
		return <p {...BlockProps.edit({className: "kinds"})}>
			<button type="button" onClick={_ -> EditAttributes.set(props, {mood: props.attributes.mood})}>{props.attributes.note}</button>
		</p>;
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
