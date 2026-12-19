package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpress.hx.gutenberg.block.Template;
import wordpresshx.WordPress;

/**
	Gutenberg's `Template.block`, unqualified in the module that declares the
	block metadata, beside `import wordpresshx.WordPress`: it names
	Gutenberg's `Template`, whose own error says that an entry belongs in a
	template, and not a type of the WordPressHx project API.
**/
final class NestedTemplateMetadata {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});

	static final starter = Template.block(Rack);
}
