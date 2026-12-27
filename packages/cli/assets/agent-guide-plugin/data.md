# Settings, post types, records and forms

## Settings

One class is one page. Each field is one option: a `String` gives a text field, a `Bool` a checkbox. A route handler, hook callback, render function or notice gets the values when it takes the class as its last parameter.

```haxe
// src/{{PATH}}/BoardSettings.hx
package {{PACKAGE}};

@:structInit final class BoardSettings {
	@:label("Heading") public final heading = "Tasks";
	@:label("Show due dates") public final showDue = true;
}
```

## Post types, post meta and taxonomies

Each field of the class is one meta value: a `String`, an `Int`, a `Bool` or a closed set, such as `Effort`. All meta of a published post is public in the REST API. `auth` names the capability that a field needs besides the right to edit the post. A taxonomy is an empty class. `Post`, `Page`, `Category` and `Tag` are WordPress's own.

```haxe
// src/{{PATH}}/Task.hx
package {{PACKAGE}};

@:structInit final class Task {
	@:label("Due date") public final due = "";
	public final done = false;
	public final estimate = 1;
	public final effort = Effort.Low;
}
```

A closed set is an enum abstract over `String`. Route queries, bodies and answers, loader results and block attributes take one too; settings do not. An unknown stored word reads as the field's default, so make the safest constant the default. Posts store the word: you may rename the constant, never change its word. A set never has `from String`.

```haxe
// src/{{PATH}}/Effort.hx
package {{PACKAGE}};

enum abstract Effort(String) {
	final Low = "low";
	final High = "high";
}
```

```haxe
// src/{{PATH}}/Topic.hx
package {{PACKAGE}};

@:structInit final class Topic {}
```

## Records and forms

A record for the markup package is a `typedef` in a file of its own, with `String`, `Int` and `Bool` fields. A link is a `ValidatedUrl`; assign it a post's `link`.

```haxe
// src/{{PATH}}/TaskRow.hx
package {{PACKAGE}};

import wordpress.hx.output.ValidatedUrl;

typedef TaskRow = {
	final id:Int;
	final title:String;
	final due:String;
	final link:ValidatedUrl;
}
```

A form of an admin page is a class whose fields have no defaults. `PostOf<Task>` is a post: the generated PHP first checks that it exists and that this user may edit it. An `Int` ID gets no such check. An `Int` field takes `<input type="number" required>`.

```haxe
// src/{{PATH}}/Reschedule.hx
package {{PACKAGE}};

import wordpresshx.api.PostOf;

@:structInit final class Reschedule {
	public final task:PostOf<Task>;
	public final due:String;
}
```
