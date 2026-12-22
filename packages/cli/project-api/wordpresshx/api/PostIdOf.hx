package wordpresshx.api;

/**
	The ID of a post of the plugin's post type `T`: what a form sends for a
	field of the type `PostOf<T>`. In the compile of the markup package the
	field of the form class has this type, because markup only writes the ID.
	The action's function gets the post itself. Nothing else makes one.
**/
abstract PostIdOf<T>(Int) {}
