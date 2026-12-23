package wordpresshx.api;

/** What `Posts.trash` or `Posts.deletePermanently` did. */
enum PostRemoval {
	/** The post is in the trash (`trash`), or it no longer exists (`deletePermanently`). */
	Removed;

	/**
		Nothing was changed: the user may not delete the post, or the post is
		gone, in the trash already or of another type, or its post type is not
		registered. For `trash` also when the site has no trash
		(`EMPTY_TRASH_DAYS` is 0), where WordPress would delete the post for
		good.
	**/
	Refused;

	/** The database or another plugin's filter kept the post where it was. For `deletePermanently`, its terms and meta can be gone. */
	Failed;
}
