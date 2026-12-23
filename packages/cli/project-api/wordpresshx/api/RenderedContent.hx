package wordpresshx.api;

/**
	A post's content as `Posts.renderedContent` gives it: HTML, after
	WordPress rendered its blocks, shortcodes and paragraphs.

	It is not `String`, so it is not taken for the stored content: writing it
	back with `Posts.update` would replace the blocks with their HTML, and is
	a compile error. In `content + "more"` and `'$content'` Haxe makes a
	`String` of it without one: add to `Posts.storedContent` instead.

	- In a loader's record, markup gets it with this type. On a page of the
	  site, server HXX prints it as the post's own page does, with its
	  embedded videos, forms and drawings:

	  ```haxe
	  <article><h2>{recipe.title}</h2>{recipe.content}</article>
	  ```

	  The generated PHP asks whether `Posts.renderedContent` made this very
	  text in this request, for a post type whose posts have pages of their own.
	  Every other text, also one that a type conversion or a cache gave this type, goes
	  through WordPress's `wp_kses_post`, which removes scripts, iframes, forms
	  and SVG. So does all content in the admin and in the answer to a REST
	  request, such as the editor's preview of a block.

	  A script that was stored in the post is printed, as on the post's own
	  page: clean a text from another site before you store it.

	- A route answers it as JSON text, unfiltered, as core REST answers
	  `content.rendered`.

	It declares no members: reflaxe.php reads an abstract over `String` as a
	plain string only while it declares none.
**/
abstract RenderedContent(String) {}
