package typed.supports.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.Template;
import wordpress.hx.gutenberg.browser.BrowserNode;

/**
	The gallery holds its blocks in an element below its heading, which the
	grid layout lays out: WordPress finds that element by its class.
**/
final class GalleryViews {
	public static function edit(props:EditProps<Gallery>):BrowserNode {
		return <section {...BlockProps.edit({className: "gallery"})}>
			<h2>{props.attributes.heading}</h2>
			<div {...InnerBlocksProps.edit(props, {className: "gallery__items"}, {
				template: [Template.block(Paragraph), Template.block(Paragraph), Template.block(Paragraph)]
			})} />
		</section>;
	}

	public static function save(props:SaveProps<Gallery>):BrowserNode {
		return <section {...BlockProps.save({className: "gallery"})}>
			<h2>{props.attributes.heading}</h2>
			<div {...InnerBlocksProps.save(props, {className: "gallery__items"})} />
		</section>;
	}
}
