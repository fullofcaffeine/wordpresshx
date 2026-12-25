package panels;

import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.block._internal.BlockReferences;

/**
	Blocks with enum attributes and one with a closed set, registered as a plugin's are:
	every function that WordPress calls with their attributes, and every
	place where they are written.
**/
final class Main {
	public static function main():Void {
		// WordPress.plugin declares its blocks so; the transforms and the template name them by class.
		BlockReferences.declare([
			["panels.Panel", "wordpresshx/panel"],
			["panels.Badge", "wordpresshx/badge"],
			["panels.Tray", "wordpresshx/tray"],
			["panels.Book", "wordpresshx/book"]
		]);
		StaticBlock.register(Panel, {
			name: "wordpresshx/panel",
			title: "Panel",
			category: BlockCategory.Text,
			variations: [
				{
					name: "danger",
					title: "Danger panel",
					attributes: {tone: Danger, marks: [Star]},
					isActive: ["tone"]
				}
			],
			edit: PanelViews.edit,
			save: PanelViews.save,
			deprecations: [
				StaticBlock.deprecated(OldPanel, {
					version: "0.9.0",
					save: PanelViews.legacySave,
					migrate: PanelViews.migrate
				})
			]
		});
		StaticBlock.register(Badge, {
			name: "wordpresshx/badge",
			title: "Badge",
			category: BlockCategory.Text,
			edit: BadgeViews.edit,
			save: BadgeViews.save,
			transforms: {
				from: [{block: Panel, transform: BadgeViews.fromPanel}],
				to: [{block: Panel, transform: BadgeViews.toPanel}]
			}
		});
		StaticBlock.register(Tray, {
			name: "wordpresshx/tray",
			title: "Tray",
			category: BlockCategory.Text,
			edit: TrayViews.edit,
			save: TrayViews.save
		});
		StaticBlock.register(Book, {
			name: "wordpresshx/book",
			title: "Book",
			category: BlockCategory.Text,
			variations: [
				{
					name: "story",
					title: "Story",
					attributes: {shelf: Fiction, alsoOn: []},
					isActive: ["shelf"]
				}
			],
			edit: BookViews.edit,
			save: BookViews.save
		});
	}
}
