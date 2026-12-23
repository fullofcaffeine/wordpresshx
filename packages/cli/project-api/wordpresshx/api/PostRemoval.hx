package wordpresshx.api;

/** What `Posts.trash` or `Posts.deletePermanently` did. */
enum PostRemoval {
	/** The post is in the trash (`trash`), or it no longer exists (`deletePermanently`). */
	Removed;

	/**
		Nothing was changed. `reason` says why: the user may not delete the
		post, or it is gone, in the trash already or of another type
		(`NotAllowed`; `NoSuchPost` without the check), its post type is not
		registered (`NotRegistered`), or, for `trash`, the site has no trash
		(`NoTrash`).
	**/
	Refused(reason:PostRefusal);

	/** The database or another plugin's filter kept the post where it was. For `deletePermanently`, its terms and meta can be gone. WordPress gives no error for either, so there is no `PostFailure`. */
	Failed;
}
