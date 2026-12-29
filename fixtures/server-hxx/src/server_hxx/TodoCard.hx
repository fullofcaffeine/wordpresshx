package server_hxx;

import wordpress.hx.hxx.BlockContent;
import wordpress.hx.hxx.Markup;
import wordpress.hx.hxx.PostContent;
import wordpress.hx.hxx.TemplateTagHtml;
import wordpress.hx.hxx.ServerMarkup;
import wordpress.hx.output.Kses;
import wordpress.hx.output.Url;
import wordpress.hx.output.ValidatedUrl;

/**
	A post as a theme template reads it: text, a URL and HTML that WordPress
	rendered, as fields of one record. `ValidatedUrl` and `BlockContent` are
	abstracts over String, which reflaxe.php reads as String
	fields of the record and server HXX escapes by their own types.
 */
typedef LinkedPost = {
	final title:String;
	final link:ValidatedUrl;
	final content:BlockContent;
}

/** The same kind of fields in a record class, which reflaxe.php reads like a record. */
@:structInit final class LinkedCard {
	public final title:String;
	public final link:ValidatedUrl;
}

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

	/** Leave out the heading and wrapper when WordPress rendered no inner content. */
	public static function wrapper(title:String, content:BlockContent):ServerMarkup {
		if (content.isEmpty()) {
			return Markup.empty();
		} else {
			return <div class="todo-wrapper"><h3>{title}</h3>{content}</div>;
		}
	}

	/** The fields of one record: a URL field in `href` and a block content field as it is, beside a text field. */
	public static function linked(post:LinkedPost):ServerMarkup {
		return <article class="todo-linked"><h2><a href={post.link}>{post.title}</a></h2>{post.content}</article>;
	}

	/** A record class's URL field in `href`, beside its text field. */
	public static function linkedCard(card:LinkedCard):ServerMarkup {
		return <p class="todo-linked-card"><a href={card.link}>{card.title}</a></p>;
	}

	/** The same fields in each record of a list. */
	public static function linkedList(posts:Array<LinkedPost>):ServerMarkup {
		return <ul class="todo-linked-list"><for {post in posts}><li><a href={post.link}>{post.title}</a>{post.content}</li></for></ul>;
	}

	/** A post as a theme template takes it: the content that `the_content()` printed, written as it is, beside a URL and a text field. */
	public static function entry(post:{final title:String; final link:ValidatedUrl; final content:PostContent;}):ServerMarkup {
		return <article class="todo-entry"><h2><a href={post.link}>{post.title}</a></h2><div class="entry-content">{post.content}</div></article>;
	}

	/** The HTML of a theme's template tags, such as a post's page links, written as it is, beside a class attribute and a text field. */
	public static function paged(post:{final title:String; final postClass:String; final pageLinks:TemplateTagHtml;}):ServerMarkup {
		return <article class={"todo-paged " + post.postClass}><h2>{post.title}</h2>{post.pageLinks}</article>;
	}
}
