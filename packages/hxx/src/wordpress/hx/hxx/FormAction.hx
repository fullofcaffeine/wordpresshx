package wordpress.hx.hxx;

/**
	The target of a typed form: an admin action that takes the values of the
	form class `T`. `AdminPage.action(T)` of the project API gives one:

	```haxe
	return <form action={AdminPage.action(Reschedule)}>
		<input type="hidden" name="task" value={task.id}/>
		<input type="text" name="due" value={task.due} aria-label="Due date"/>
		<button class="button">Save</button>
	</form>;
	```

	On `<form>`, server HXX writes the rest of what WordPress needs: the URL
	of `admin-post.php`, `method="post"`, the action's name and its nonce. It
	also checks at compile time that the form has one control for each field
	of `T`, of the kind that the field's type takes, and no other. So a form
	without a nonce, or with a misspelled field, does not compile.

	It has no constructor and no conversion from `String`. At run time it is
	the action's name.

	It declares no members, as `ServerMarkup` declares none, with the same
	guarantee and the same limits (ADR-012).
**/
abstract FormAction<T>(String) {}
