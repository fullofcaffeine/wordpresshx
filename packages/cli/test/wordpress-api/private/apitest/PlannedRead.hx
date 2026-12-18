package apitest;

import wordpresshx.api.Posts;
import wordpresshx.api.Terms;

/** A read in the private PHP compile, which takes the names from the plan; test-wordpress-api.py gives it plans that differ from the source. */
final class PlannedRead {
	static function main():Void {
		final task = Posts.find(Task, 1);
		Sys.println(Terms.forPost(Topic, task));
	}
}
