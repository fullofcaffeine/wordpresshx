package shop;

import shop.editor.PropsTypeViews;
import shop.editor.Rack;
import wordpresshx.WordPress;

/** `InnerBlocksProps.edit` given the attributes instead of the props. **/
final class NestedPropsType {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				edit: PropsTypeViews.edit,
				save: PropsTypeViews.save
			})
		]
	});
}
