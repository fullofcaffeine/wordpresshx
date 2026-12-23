package wordpresshx.api._php;

#if php
import php.NativeAssocArray;
import php.NativeIndexedArray;
import wordpresshx.api.PostCreate;
import wordpresshx.api.PostRefusal;
import wordpresshx.api.PostRemoval;
import wordpresshx.api.PostStatus;
import wordpresshx.api.PostUpdate;
import wordpresshx.api._internal.TypedWrites;
import wordpresshx.api._php.Native;
import wordpresshx.api._php.PhpTypedReads;

/* The terms of one taxonomy that a write sets, found by their slugs. */
private typedef FoundTerms = {
	final taxonomy:String;
	final ids:Array<Int>;
}

/*
	(No comment here is a doc comment, which Haxe would copy into the PHP of every plugin that writes posts.)

	The writes of `Posts` on PHP: every check first, then the post itself with
	`wp_insert_post` or `wp_update_post`, then its terms and its meta, in the
	order of WordPress's REST posts controller.

	Nothing is written while the post type is not registered, because its
	sanitize and auth callbacks are not either, or unless the post still is
	one of that type with a status in `PostStatus`. A checked write then asks
	WordPress, as the REST controller does, with the capability names of the
	post type and the taxonomy themselves:

	- `edit_post` or `delete_post` for the post; for a new one,
	  `create_posts`;
	- `publish_post` for a status that becomes `publish`, `private` or
	  `future`; for a new post, `publish_posts`;
	- `assign_terms` of the taxonomy, and `assign_term` for each term;
	- `edit_post_meta` for the post and each key, which asks the field's
	  generated auth callback. A new post has no ID to ask with, so the
	  field's own capability is asked, and what `edit_post` will need for
	  the post (`mayEditNew`), also when a change publishes one. The same
	  question follows once the post exists, before its meta is written;
	- what each other field asks itself (`PhpPostFields`).

	Then come the values that nobody may write, such as a term that does not
	exist. The rights are asked first, so that such a reason, and whether a
	post is there at all, reaches only a user who may make the write.

	All but the question after a create comes before the first write, so a
	refusal changes nothing.

	The functions take slashed text (`wp_slash`). The post is written without
	`wp_after_insert_post`, which runs once its terms and meta are written, so
	that `PostTypes.afterSave` sees them. KSES stays as WordPress set it for
	the current user: it filters what a user without `unfiltered_html`, or no
	user, saves.

	Only `TypedWrites`, which the checked expansions call, reaches these
	functions.
 */
@:allow(wordpresshx.api._internal.TypedWrites)
@:access(wordpresshx.api._php.PhpTypedReads)
final class PhpTypedWrites {
	/* The code of the error that `wp_insert_post` and `wp_update_post` answer before their first write, for a post without a text. */
	static inline final EMPTY = "empty_content";
	/* What `PostFailure.code` says where WordPress has no error. */
	static inline final UNKNOWN = "wordpresshx_unknown";
	static inline final NO_TERMS = "wordpresshx_terms";
	static inline final NO_META = "wordpresshx_meta";
	static inline final CHANGED = "wordpresshx_changed";
	static inline final GONE = "wordpresshx_gone";

	static function update<P>(postId:Int, postType:String, values:PostValues, read:PostRow->P, checked:Bool):PostUpdate<P> {
		if (!Native.post_type_exists(postType)) {
			return Refused(NotRegistered);
		}
		final stored = Native.get_post(postId);
		final before = PhpTypedReads.known(stored, [postType]);
		if (before == null) {
			return Refused(TypedWrites.missing(checked));
		}
		// The status that the post has already is no change, which WordPress's REST API does not ask about either.
		final status = values.status == before.status ? null : values.status;
		if (checked && !mayUpdate(before, postType, status, values)) {
			return Refused(NotAllowed);
		}
		final terms:Array<FoundTerms> = [];
		final reason = wrongValue(postId, postType, status, status == null ? before.status : status, values, checked, terms);
		if (reason != null) {
			return Refused(reason);
		}
		// WordPress would keep the date that the post has, and schedule it.
		if (status == Publish && (values.more == null || !values.more.dates) && ahead(before)) {
			return Refused(DateAhead);
		}
		// WordPress would publish the post in the same save.
		if (values.status == Future && (values.more == null || !values.more.dates) && !ahead(before)) {
			return Refused(DatePassed);
		}
		final saves = values.title != null
			|| values.content != null
			|| values.slug != null
			|| status != null
			|| (values.more != null && values.more.saved);
		if (saves) {
			final post = postFields(values, status);
			post["ID"] = Native.intArg(postId);
			// Else wp_update_post passes the stored template on, and a page whose template the theme no longer has fails halfway.
			post["page_template"] = Native.textArg("");
			final code = errorCode(Native.wp_update_post(post, true, false));
			if (code != null) {
				return code == EMPTY ? Refused(EmptyPost) : Failed({code: code});
			}
		}
		final stopped = (values.more == null ? null : values.more.store(postId)) ?? storeTerms(postId, terms) ?? storeMeta(postId, values.meta);
		if (saves) {
			Native.wp_after_insert_post(postId, true, stored);
		}
		if (stopped != null) {
			return Failed({code: stopped});
		}
		// Code that ran on the write can have changed or removed the post.
		final after = PhpTypedReads.known(Native.get_post(postId), [postType]);
		final code = after == null ? GONE : changed(after, values.status, values);
		return after == null || code != null ? Failed({code: code}) : Updated(read(after));
	}

	static function create<P>(postType:String, values:PostValues, read:PostRow->P, checked:Bool):PostCreate<P> {
		if (!Native.post_type_exists(postType)) {
			return Refused(NotRegistered);
		}
		final status = values.status == null ? PostStatus.Draft : values.status;
		if (checked && !mayCreate(postType, status, values)) {
			return Refused(NotAllowed);
		}
		final terms:Array<FoundTerms> = [];
		final reason = wrongValue(0, postType, status, status, values, checked, terms);
		if (reason != null) {
			return Refused(reason);
		}
		final post = postFields(values, status);
		post["post_type"] = Native.textArg(postType);
		final answer = Native.wp_insert_post(post, true, false);
		if (!Native.is_int(answer)) {
			final code = errorCode(answer) ?? UNKNOWN;
			return code == EMPTY ? Refused(EmptyPost) : Failed(null, {code: code});
		}
		final postId = Native.intval(answer);
		// Another plugin can refuse a field for this very post, which only WordPress can answer now that it exists.
		final stopped = (values.more == null ? null : values.more.store(postId)) ?? storeTerms(postId,
			terms) ?? (checked && !mayWriteMeta(postId, values.meta) ? NO_META : storeMeta(postId, values.meta));
		Native.wp_after_insert_post(postId, false, null);
		final after = PhpTypedReads.known(Native.get_post(postId), [postType]);
		if (after == null) {
			return Failed(null, {code: GONE});
		}
		final code = stopped ?? changed(after, status, values);
		return code == null ? Created(read(after)) : Failed(read(after), {code: code});
	}

	static function trash(postId:Int, postTypes:Array<String>, checked:Bool):PostRemoval {
		final reason = notRemovable(postId, postTypes, checked);
		if (reason != null) {
			return Refused(reason);
		}
		// Without a trash, wp_trash_post deletes the post for good.
		if (!Native.truthy(WpConstants.EMPTY_TRASH_DAYS)) {
			return Refused(NoTrash);
		}
		Native.wp_trash_post(postId);
		// A filter can answer anything in place of the move, so the stored status decides.
		final post = Std.downcast(Native.get_post(postId), WpPost);
		return post != null && PhpPosts.text(PhpPosts.field(Native.get_object_vars(post), "post_status")) == "trash" ? Removed : Failed;
	}

	static function deletePermanently(postId:Int, postTypes:Array<String>, checked:Bool):PostRemoval {
		final reason = notRemovable(postId, postTypes, checked);
		if (reason != null) {
			return Refused(reason);
		}
		Native.wp_delete_post(postId, true);
		return Std.downcast(Native.get_post(postId), WpPost) == null ? Removed : Failed;
	}

	/*
		Move the post from the trash, as `wp_untrash_post` does: with its terms, meta and comments, to the
		status `draft`, or what a filter makes of it. WordPress's admin screens ask for `delete_post`.
	 */
	static function restore<P>(postId:Int, postType:String, read:PostRow->P, checked:Bool):PostUpdate<P> {
		if (!Native.post_type_exists(postType)) {
			return Refused(NotRegistered);
		}
		final stored = Std.downcast(Native.get_post(postId), WpPost);
		final fields = stored == null ? null : Native.get_object_vars(stored);
		if (fields == null || PhpPosts.text(PhpPosts.field(fields, "post_type")) != postType) {
			return Refused(TypedWrites.missing(checked));
		}
		if (checked && !Native.current_user_can("delete_post", postId)) {
			return Refused(NotAllowed);
		}
		if (PhpPosts.text(PhpPosts.field(fields, "post_status")) != "trash") {
			return Refused(NotInTrash);
		}
		Native.wp_untrash_post(postId);
		final now = Std.downcast(Native.get_post(postId), WpPost);
		final after = PhpTypedReads.known(now, [postType]);
		// A filter kept it in the trash, or it is there no more or has a status that this API does not know.
		final kept = now != null && PhpPosts.text(PhpPosts.field(Native.get_object_vars(now), "post_status")) == "trash";
		return after == null ? Failed({code: kept ? CHANGED : GONE}) : Updated(read(after));
	}

	/*
		Why the write is refused, but for the rights that `mayUpdate` and
		`mayCreate` ask, or null; `found` gets the terms given, by ID.
		`status` is null when it stays, and `after` the one that the post then has.
	 */
	static function wrongValue(postId:Int, postType:String, status:Null<PostStatus>, after:PostStatus, values:PostValues, checked:Bool,
			found:Array<FoundTerms>):Null<PostRefusal> {
		for (value in values.terms) {
			if (value.slugs != null) {
				if (!Native.is_object_in_taxonomy(postType, value.taxonomy)) {
					return NotRegistered;
				}
				if (checked && !mayAssign(value.taxonomy)) {
					return NotAllowed;
				}
			}
		}
		final more = values.more;
		final reason = more == null ? null : more.refusal({
			postId: postId,
			postType: postType,
			status: after,
			meta: writesMeta(values.meta),
			checked: checked
		});
		if (reason != null) {
			return reason;
		}
		final dated = status == Future && more != null && more.dates;
		if (!dated && !writable(status)) {
			return status == Future ? MissingDate : WrongStatus;
		}
		return findTerms(values.terms, checked, found);
	}

	/* Whether the current user may change this post in this way, but for its terms; `status` is null when it stays. */
	static function mayUpdate(post:PostRow, postType:String, status:Null<PostStatus>, values:PostValues):Bool {
		return Native.current_user_can("edit_post", post.id)
			&& (!needsPublish(status, status == null ? post.status : status, values.slug)
				|| Native.current_user_can("publish_post", post.id))
			&& ((status != Publish && status != Future) || mayEditNew(postType, status, values.meta))
			&& mayWriteMeta(post.id, values.meta);
	}

	/*
		Whether a status can be written: null for none given, and not `Future`
		without a date. A value that no `PostStatus` names, which decoded
		JSON can hold, would pass the questions about publishing and deleting.
	 */
	static function writable(status:Null<PostStatus>):Bool {
		return status == null || status == Draft || status == Pending || status == Private || status == Publish;
	}

	/*
		Whether the current user may still edit their post once it has `status`,
		which WordPress asks before each meta value: `edit_post` for one's own
		post needs `edit_published_posts` when it is published or scheduled, a name that only
		a post type with `map_meta_cap` has, and `edit_posts` otherwise.
	 */
	static function mayEditNew(postType:String, status:PostStatus, meta:Array<MetaValue>):Bool {
		if (!writesMeta(meta)) {
			return true;
		}
		if (status != Publish && status != Future) {
			return typeAllows(postType, "edit_posts");
		}
		return typeCapability(postType, "edit_published_posts") == "" || typeAllows(postType, "edit_published_posts");
	}

	static function writesMeta(meta:Array<MetaValue>):Bool {
		return Lambda.exists(meta, value -> value.text != null);
	}

	/* Whether the current user may create this post of `postType`, but for its terms. */
	static function mayCreate(postType:String, status:PostStatus, values:PostValues):Bool {
		if (!typeAllows(postType, "create_posts")
			|| (needsPublish(status, status, values.slug) && !typeAllows(postType, "publish_posts"))) {
			return false;
		}
		if (!mayEditNew(postType, status, values.meta)) {
			return false;
		}
		for (value in values.meta) {
			final capability = value.text == null ? null : value.capability;
			if (capability != null && !Native.currentUserCanAll(capability)) {
				return false;
			}
		}
		return true;
	}

	/*
		Whether a write needs the right to publish: a status that becomes
		`publish`, `private` or `future`, as WordPress's REST API asks, or a slug for a
		post that is pending afterwards, which WordPress drops without a word
		when the user may not publish.
	 */
	static function needsPublish(changed:Null<PostStatus>, after:PostStatus, slug:Null<String>):Bool {
		return changed == Publish || changed == Private || changed == Future || (after == Pending && slug != null && slug != "");
	}

	/* Whether the current user may write each value given to the post's meta. */
	static function mayWriteMeta(postId:Int, values:Array<MetaValue>):Bool {
		for (value in values) {
			if (value.text != null && !Native.currentUserCanMeta("edit_post_meta", postId, value.key)) {
				return false;
			}
		}
		return true;
	}

	/* Whether the current user may set terms of the taxonomy, which takes a post out of the others that it has. */
	static function mayAssign(taxonomyName:String):Bool {
		final taxonomy = Std.downcast(Native.get_taxonomy(taxonomyName), WpTaxonomy);
		return taxonomy != null && mayAll(Native.taxonomyFields(taxonomy), "assign_terms");
	}

	/* Whether the stored date of the post is a minute or more ahead, for which `wp_insert_post` turns `publish` into `future`. */
	static function ahead(post:PostRow):Bool {
		return PhpPosts.text(PhpPosts.field(post.fields, "post_date_gmt")) >= Native.gmdate("Y-m-d H:i:s", Native.time() + 60);
	}

	/* Why the post cannot be removed: it is not there or, for a checked write, the current user may not delete it; null when it can. */
	static function notRemovable(postId:Int, postTypes:Array<String>, checked:Bool):Null<PostRefusal> {
		// Before the post is looked up, so that the answer does not tell that it is there.
		if (Lambda.exists(postTypes, postType -> !Native.post_type_exists(postType))) {
			return NotRegistered;
		}
		if (PhpTypedReads.known(Native.get_post(postId), postTypes) == null) {
			return TypedWrites.missing(checked);
		}
		return checked && !Native.current_user_can("delete_post", postId) ? NotAllowed : null;
	}

	/* Whether the current user has the capability that the post type names for `act`. */
	static function typeAllows(postType:String, act:String):Bool {
		final capability = typeCapability(postType, act);
		return capability != "" && Native.currentUserCanAll(capability);
	}

	/* The capability that the post type names for `act`, or `""`. */
	static function typeCapability(postType:String, act:String):String {
		final type = Std.downcast(Native.get_post_type_object(postType), WpPostType);
		return type == null ? "" : capabilityFor(Native.typeFields(type), act);
	}

	/* Whether the current user has the capability that a taxonomy names for `act` in its `cap`; without one, nobody has. */
	static function mayAll(properties:NativeAssocArray<NativeValue>, act:String):Bool {
		final capability = capabilityFor(properties, act);
		return capability != "" && Native.currentUserCanAll(capability);
	}

	/* The capability that a post type or taxonomy names for `act` in its `cap`, or `""`. */
	static function capabilityFor(properties:NativeAssocArray<NativeValue>, act:String):String {
		final names = Std.downcast(PhpPosts.field(properties, "cap"), WpCapabilities);
		return names == null ? "" : PhpPosts.text(PhpPosts.field(Native.capabilityFields(names), act));
	}

	/*
		Put the terms given into `found`, by ID. The answer is a reason when
		a term does not exist or the current user may not set this one.
	 */
	static function findTerms(values:Array<TermsValue>, checked:Bool, found:Array<FoundTerms>):Null<PostRefusal> {
		for (value in values) {
			final slugs = value.slugs;
			if (slugs != null) {
				final ids:Array<Int> = [];
				for (slug in slugs) {
					final term = slug == null ? null : PhpTypedReads.readTerm(Native.get_term_by("slug", slug, value.taxonomy));
					if (term == null) {
						// As WordPress looked it up, so the text of a request comes back without its HTML.
						return NoSuchTerm(slug == null ? "" : PhpPosts.text(Native.sanitize_title(slug)), value.taxonomy);
					}
					if (checked && !Native.current_user_can("assign_term", term.id)) {
						return NotAllowed;
					}
					ids.push(term.id);
				}
				found.push({taxonomy: value.taxonomy, ids: ids});
			}
		}
		return null;
	}

	/* The arguments of `wp_insert_post` for the values given, slashed as it takes them. */
	static function postFields(values:PostValues, status:Null<PostStatus>):NativeAssocArray<QueryArg> {
		final fields = new NativeAssocArray<QueryArg>();
		final title = values.title;
		if (title != null) {
			fields["post_title"] = Native.textArg(Native.wp_slash(title));
		}
		final content = values.content;
		if (content != null) {
			fields["post_content"] = Native.textArg(Native.wp_slash(content));
		}
		final slug = values.slug;
		if (slug != null) {
			fields["post_name"] = Native.textArg(Native.wp_slash(slug));
		}
		if (status != null) {
			fields["post_status"] = Native.textArg(status.toString());
		}
		return values.more == null ? fields : values.more.fill(fields);
	}

	/*
		CHANGED unless the post has the status and the other fields given, and a slug if one was given:
		WordPress keeps a post whose date is still to come scheduled, another
		plugin's filter can change the status, and the slug of a pending post
		is dropped where no user may publish.
	 */
	static function changed(post:PostRow, status:Null<PostStatus>, values:PostValues):Null<String> {
		final slug = values.slug;
		return (status == null || post.status == status)
			&& (slug == null || slug == "" || PhpPosts.text(PhpPosts.field(post.fields, "post_name")) != "")
			&& (values.more == null || values.more.held(post)) ? null : CHANGED;
	}

	/* The code of a `WP_Error`, with only what `sanitize_key` leaves of it, since another plugin can have made it; null for no error. */
	static function errorCode(answer:NativeValue):Null<String> {
		final error = Std.downcast(answer, WpError);
		if (error == null) {
			return null;
		}
		final code = PhpPosts.text(Native.sanitize_key(error.get_error_code()));
		return code == "" ? UNKNOWN : code;
	}

	/* Set the terms of each taxonomy; null when the post has all of them afterwards. WordPress does not report a row that it could not add. */
	static function storeTerms(postId:Int, terms:Array<FoundTerms>):Null<String> {
		for (found in terms) {
			final ids = new NativeIndexedArray<Int>();
			for (id in found.ids) {
				ids.push(id);
			}
			final code = errorCode(Native.wp_set_object_terms(postId, ids, found.taxonomy));
			if (code != null) {
				return code;
			}
			for (id in found.ids) {
				final has = Native.is_object_in_term(postId, found.taxonomy, id);
				if (!Native.is_bool(has) || !Native.boolValue(has)) {
					return NO_TERMS;
				}
			}
		}
		return null;
	}

	/* Write each meta value given, up to the first that WordPress does not hold afterwards; null when it holds them all. */
	static function storeMeta(postId:Int, values:Array<MetaValue>):Null<String> {
		for (value in values) {
			final text = value.text;
			if (text != null && !store(postId, value.key, text)) {
				return NO_META;
			}
		}
		return null;
	}

	/*
		Write one value; whether WordPress holds it afterwards.

		`update_post_meta` runs the sanitize callback a second time when the
		post has no row for the key, so a new row is added with
		`add_post_meta`. `update_post_meta` answers false for a failure and
		also for a value that is stored already, and a filter of another
		plugin can answer anything in place of the write. In both cases the
		stored value decides: it is compared with the sanitized one, which the
		filter before the write passes, since sanitizing the value again here
		would run the author's method twice.
	 */
	static function store(postId:Int, key:String, text:String):Bool {
		final exists = Native.metadata_exists("post", postId, key);
		final hook = exists ? "update_post_metadata" : "add_post_metadata";
		var sanitized:Null<String> = null;
		var intercepted = false;
		// The last filter to run sees the answer of the others; a write that one of them makes itself comes before.
		final observe = (check:Null<NativeValue>, objectId:NativeValue, metaKey:NativeValue, value:NativeValue) -> {
			if (PhpTypedReads.scalar(objectId) == Std.string(postId) && PhpTypedReads.scalar(metaKey) == key) {
				sanitized = PhpTypedReads.scalar(value);
				intercepted = check != null;
			}
			return check;
		};
		Native.add_filter(hook, observe, php.Const.PHP_INT_MAX, 4);
		final slashed = Native.wp_slash(text);
		final answer = exists ? Native.update_post_meta(postId, key, slashed) : Native.add_post_meta(postId, key, slashed, true);
		Native.remove_filter(hook, observe, php.Const.PHP_INT_MAX);
		if (!intercepted) {
			if (!Native.is_bool(answer) || Native.boolValue(answer)) {
				return true;
			}
			if (!exists) {
				// Another request can have added the row since this one filled its cache: then this one updates it.
				Native.wp_cache_delete(postId, "post_meta");
				return Native.metadata_exists("post", postId, key) && store(postId, key, text);
			}
		}
		return sanitized != null && PhpTypedReads.scalar(Native.get_metadata_raw("post", postId, key, true)) == sanitized;
	}
}
#end
