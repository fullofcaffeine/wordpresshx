package server_hxx;

import wordpress.hx.hxx.BlockContent;
import wordpress.hx.hxx.PostContent;
import wordpress.hx.hxx.ServerMarkup;
import wordpress.hx.output.Kses;
import wordpress.hx.output.Url;
import wordpress.hx.output.ValidatedUrl;

/** Server HXX written as ordinary typed Haxe functions that return markup. */
class TodoCard {
	/** Element text, an ordinary attribute, and a URL attribute, each from a parameter. */
	public static function page(pageClass:String, title:String, detailsUrl:ValidatedUrl):ServerMarkup {
		return <main class={pageClass}><h1>{title}</h1><a href={detailsUrl}>Open task</a></main>;
	}

	/** Literal text and attributes, indentation, a void element, boolean attributes, and a literal URL checked at compile time. */
	public static function card(title:String, label:String):ServerMarkup {
		return <article class="todo-card" aria-label={label} data-state="open">
			<h2>{title}</h2>
			<p>Tom &amp; Jerry's "list" &lt;draft&gt;</p>
			<hr />
			<a href="/todos?view=all&amp;sort=new">All tasks</a>
			<button type="button" disabled={true} hidden={false}>Done</button>
		</article>;
	}

	/** The other URL positions (`action`, `src`) and the aria-* and data-* attribute families. */
	public static function photoForm(formUrl:ValidatedUrl, photoUrl:ValidatedUrl, caption:String, state:String):ServerMarkup {
		return <form class="photo" action={formUrl} method="post" data-state={state}>
			<img src={photoUrl} alt={caption} />
			<button type="submit" aria-label={caption}>Save</button>
		</form>;
	}

	/** Markup from another server HXX function, and rich HTML filtered by the post-content KSES policy. */
	public static function withNote(title:String, note:String):ServerMarkup {
		return <section class="todo-note">
			{card(title, title)}
			<div class="note">{Kses.postContent(note)}</div>
			<a href={Url.literal("https://example.test/help")}>Help</a>
		</section>;
	}

	/** A block's inner content, which WordPress rendered, written as it is beside escaped text. */
	public static function wrapper(title:String, content:BlockContent):ServerMarkup {
		return <div class="todo-wrapper"><h3>{title}</h3>{content}</div>;
	}

	/** A post as a theme template takes it: the content that `the_content()` printed, written as it is, beside a URL and a text field. */
	public static function entry(post:{final title:String; final link:ValidatedUrl; final content:PostContent;}):ServerMarkup {
		return <article class="todo-entry"><h2><a href={post.link}>{post.title}</a></h2><div class="entry-content">{post.content}</div></article>;
	}
}
