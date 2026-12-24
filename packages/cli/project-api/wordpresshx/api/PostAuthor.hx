package wordpresshx.api;

/**
	The author of a post, as `with: [Author]` reads it. It holds no login
	name and no e-mail address, which a visitor must not see.
**/
typedef PostAuthor = {
	/** The user's ID. */
	final id:Int;

	/**
		The name that the user chose to show ("Display name publicly as" in
		the profile), as WordPress prints it. It is the login name for a user
		who never chose another. It is plain text: server HXX escapes it.
	**/
	final name:String;
}
