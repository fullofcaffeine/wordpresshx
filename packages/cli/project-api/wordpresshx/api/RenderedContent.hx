package wordpresshx.api;

/**
	A post's content as `Posts.renderedContent` gives it: HTML, after
	WordPress rendered its blocks, shortcodes and paragraphs.

	It is not `String`, so it is not taken for the stored content: writing it
	back with `Posts.update` would replace the blocks with their HTML, and is
	a compile error. In `content + "more"` and `'$content'` Haxe makes a
	`String` of it without one: add to `Posts.storedContent` instead.

	- In a loader's record, markup gets it with this type. Server HXX prints
	  it as HTML through WordPress's `wp_kses_post`, which removes what a
	  post may not hold, such as an `iframe`, a form or a script, also when a
	  block made it:

	  ```haxe
	  <article><h2>{recipe.title}</h2>{recipe.content}</article>
	  ```

	- A route answers it as JSON text, unfiltered, as core REST answers
	  `content.rendered`.

	It declares no members: reflaxe.php reads an abstract over `String` as a
	plain string only while it declares none.
**/
abstract RenderedContent(String) {}
