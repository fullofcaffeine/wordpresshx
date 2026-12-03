package typed.news.editor;

import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.StaticBlock;

/** The plugin's editor entry: one typed static block, declared once. */
final class Editor {
	public static function main():Void {
		StaticBlock.register(NoteAttributes, {
			name: "typed-news/note",
			title: "Typed note",
			category: BlockCategory.Text,
			description: "A short note written in Haxe.",
			icon: "edit",
			keywords: ["note"],
			version: "1.0.0",
			supports: {
				html: false
			},
			edit: Note.edit,
			save: Note.save
		});
	}
}
