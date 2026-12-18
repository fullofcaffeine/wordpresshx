package shop.editor;

import shop.blocks.Button;
import shop.blocks.Group;
import shop.blocks.Image;
import shop.blocks.List;
import shop.blocks.Quote;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** Views of the blocks whose classes have the names of WordPress's blocks. */
final class CollisionViews {
	public static function editQuote(props:EditProps<Quote>):BrowserNode {
		return <p {...BlockProps.edit({})}>{props.attributes.label}</p>;
	}

	public static function saveQuote(props:SaveProps<Quote>):BrowserNode {
		return <p {...BlockProps.save({})}>{props.attributes.label}</p>;
	}

	public static function editGroup(props:EditProps<Group>):BrowserNode {
		return <p {...BlockProps.edit({})}>{props.attributes.label}</p>;
	}

	public static function saveGroup(props:SaveProps<Group>):BrowserNode {
		return <p {...BlockProps.save({})}>{props.attributes.label}</p>;
	}

	public static function editButton(props:EditProps<Button>):BrowserNode {
		return <p {...BlockProps.edit({})}>{props.attributes.label}</p>;
	}

	public static function saveButton(props:SaveProps<Button>):BrowserNode {
		return <p {...BlockProps.save({})}>{props.attributes.label}</p>;
	}

	public static function editList(props:EditProps<List>):BrowserNode {
		return <p {...BlockProps.edit({})}>{props.attributes.label}</p>;
	}

	public static function saveList(props:SaveProps<List>):BrowserNode {
		return <p {...BlockProps.save({})}>{props.attributes.label}</p>;
	}

	public static function editImage(props:EditProps<Image>):BrowserNode {
		return <p {...BlockProps.edit({})}>{props.attributes.label}</p>;
	}

	public static function saveImage(props:SaveProps<Image>):BrowserNode {
		return <p {...BlockProps.save({})}>{props.attributes.label}</p>;
	}
}
