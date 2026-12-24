package panels;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The book's views, whose switches name every constant and no other case. */
final class BookViews {
	/** The edit view uses no hook, so the runtime check calls it outside the editor. */
	public static function edit(props:EditProps<Book>):BrowserNode {
		final choice = EditAttributes.selectControl(props, attributes -> attributes.shelf);
		return <div className="book">
			<span>{describe(props.attributes)}</span>
			<p>{[for (option in choice.options) option.value + " " + option.label].join(", ")}</p>
			<button type="button" className="chosen" ariaLabel={choice.value} onClick={_ -> choice.onChange("fiction")}>Chosen</button>
			<button type="button" className="unknown" onClick={_ -> choice.onChange("travel")}>Unknown</button>
			<button type="button" className="literal" onClick={_ -> EditAttributes.set(props, {shelf: Unsorted, alsoOn: [NonFiction, Fiction]})}>Literal</button>
			<button type="button" className="selector" onClick={_ -> EditAttributes.set(props, attributes -> attributes.shelf, Shelf.Fiction)}>Selector</button>
		</div>;
	}

	public static function save(props:SaveProps<Book>):BrowserNode {
		return <p {...BlockProps.save({})}>{describe(props.attributes)}</p>;
	}

	static function describe(book:Book):String {
		return heading(book.shelf) + " and " + [for (shelf in book.alsoOn) heading(shelf)].join(", ");
	}

	static function heading(shelf:Shelf):String {
		return switch shelf {
			case Fiction: "Stories";
			case NonFiction: "Facts";
			case Unsorted: "Anything";
		};
	}
}
