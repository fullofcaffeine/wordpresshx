package shop.editor;

import shop.Banner;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.ServerPreview;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The static note shares a record of views with the dynamic banner. Only the banner uses the server. */
final class BannerEditor {
	static final views = {group: {note: NoteViews.edit, banner: renderBanner}};

	static function group() {
		return views.group;
	}

	public static function editNote(props:EditProps<Note>):BrowserNode {
		final editors = group();
		return editors.note(props);
	}

	public static function edit(props:EditProps<Banner>):BrowserNode {
		return views.group.banner(props);
	}

	static function renderBanner(props:EditProps<Banner>):BrowserNode {
		return <div {...BlockProps.edit({className: "banner-editor"})}>
			<p>{props.attributes.headline}</p>
			{ServerPreview.of(props)}
		</div>;
	}
}
