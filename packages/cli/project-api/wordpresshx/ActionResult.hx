package wordpresshx;

/**
	What a function of `AdminPage.of`'s `actions` returns: the notice that
	the page shows when the browser is back on it.

	```haxe
	public static function reschedule(form:Reschedule):ActionResult {
		return form.due == "" ? {type: Error, message: tr("Give a date.")} : {type: Success, message: tr("Saved.")};
	}
	```

	`message` is plain text, which the page escapes; an empty one shows no
	notice. The `NoticeType` constants need no import here.
**/
typedef ActionResult = {
	final type:NoticeType;
	final message:String;
}
