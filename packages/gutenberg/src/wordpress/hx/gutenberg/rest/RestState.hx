package wordpress.hx.gutenberg.rest;

/**
	What a view knows of a request that `wordpresshx.WordPress.Rest.use` made:

	```haxe
	switch Rest.use(Recipes.find, {id: attributes.id}) {
		case Loading: <p>Loading</p>;
		case Failed(error): <p>{error.message}</p>;
		case Loaded(null): <p>There is no such recipe.</p>;
		case Loaded(recipe): <p>{recipe.title}</p>;
	}
	```

	`Loaded(null)` is the 404 of a handler that returns `Null<Record>`; for
	any other handler the answer cannot be null. Haxe refuses a `switch` that
	leaves a state out.
**/
enum RestState<Answer> {
	/** No answer yet for the values that the view passes now, or null in place of the values. */
	Loading;

	/** The site refused the request, gave no answer, or gave one of another type. */
	Failed(error:RestError);

	Loaded(answer:Answer);
}
