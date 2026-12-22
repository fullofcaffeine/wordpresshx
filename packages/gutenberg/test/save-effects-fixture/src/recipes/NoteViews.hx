package recipes;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.CommentAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/**
	The recipe note's views and its deprecation 1.0.0. Both forms save the same
	markup, so WordPress finds a 1.0.0 note valid and runs `migrate` only when
	`isEligible` says that the block comment is in the 1.0.0 form.
**/
final class NoteViews {
	public static function edit(props:EditProps<RecipeNote>):BrowserNode {
		return <p {...BlockProps.edit({className: "recipe-note"})}>{props.attributes.text}</p>;
	}

	public static function save(props:SaveProps<RecipeNote>):BrowserNode {
		return markup(props.attributes.text);
	}

	public static function legacySave(props:SaveProps<OldRecipeNote>):BrowserNode {
		return markup(props.attributes.text);
	}

	public static function migrate(old:OldRecipeNote):RecipeNote {
		return {text: old.text, pinned: old.pinned.toLowerCase() == "yes"};
	}

	/**
		WordPress asks this of every recipe note that the current save view
		accepts, with the attributes of its block comment: those of a current
		note hold `pinned` as a Bool, or not at all.
	**/
	public static function isEligible(comment:CommentAttributes<OldRecipeNote>):Bool {
		return comment.pinned.toLowerCase() == "yes";
	}

	static function markup(text:String):BrowserNode {
		return <p {...BlockProps.save({className: "recipe-note"})}><span class="recipe-note__text">{text}</span></p>;
	}
}
