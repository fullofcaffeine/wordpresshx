package semantics;

/** One non-inline method still needs an implementation outside the application. **/
abstract Html(String) {
	public function isEmpty():Bool {
		return this.length == 0;
	}
}
