# Changelog

All notable changes to the generic `reflaxe.php` package are recorded here.

The package remains an unpublished `0.0.0` workspace component. Entries under
`Unreleased` describe compiler changes without implying that a public release
has been authorized.

## Unreleased

- A trace now points to the statement in a branch or loop body even when
  a comprehension in the condition or iterable generates the same PHP
  statement. Only the source map and its associated metadata change.

- Repeated builds on a Haxe compile server use only the types lowered for
  the current request. With the December 27 Reflaxe update, earlier
  versions of a class could otherwise stop a rebuild after an edit.
  Classes added by a later typing pass no longer displace earlier ones.
  Duplicate identities in the current build still stop generation.

- A cast can no longer change the type of a value silently. A cast in a
  record class's literal, such as `{link: cast text}` where `link` is an
  abstract that only a library's macro makes, compiled as if the cast were one
  that Haxe added. So did a cast as a parameter's default, and an inlined
  function whose parameter takes two types, such as
  `EitherType<String, CheckedLink>` or `Array<Dynamic>`, and an `untyped`
  default of a record class's field. A field, a method or a list element that an
  inlined function reads from another record, object or list than the one it was
  written for compiled, too, and so did a value
  that reached another type through an abstract that converts to or from `Dynamic`.
  Each is now an error at the value. A macro that gives an expression the type
  of its library's abstract must now use the metadata `:phpGivenType` for it
  (see the README), not parentheses. Haxe drops the type of parentheses in an
  inlined function, so an inline function that returns such a value now works,
  too.
- Added the everyday functions of Haxe's standard library: `names[index]`,
  `contains`, `indexOf`, `concat`, `slice`, `map`, `filter`, `reverse` and `sort`
  of lists, and `haxe.ds.ArraySort.sort`; `toUpperCase`, `toLowerCase`, `charAt`,
  `indexOf`, `substr`, `substring` and `split` of text, and `contains`,
  `startsWith`, `endsWith`, `trim`, `ltrim`, `rtrim`, `replace` and `lpad` of
  `StringTools`; `Std.parseInt`, `Math.floor`, `ceil`, `round`, `max` and `min`,
  division by a number known at run time, and the bit operators; `??`; and an
  `if` in a comprehension. Most become the PHP function of the same meaning. A
  new runtime class, `ReflaxePhpLibraryRuntime`, has the others, and only those
  that the program calls. An element that may be outside the list, a divisor
  that may be 0 and a sort whose result Haxe leaves open are errors that say
  what to write.
- A method may return an `Array<String>`, an `Array<Int>`, a record or a list of
  records, and take an `Array<Int>`; a local may hold each of them, and get
  another one later. A method may `push` to a list it made, in a loop or a
  branch too, and copy a list with `copy()`. The PHP has plain arrays with
  `@param` and `@return` types. PHP copies an array where Haxe shares it, so a
  change of a list that may have a second name is an error at that line, with
  the advice to change a copy. `==` between lists or records is an error,
  because Haxe compares which object it is.
- Changed the form of generated PHP so that it passes strict PHP
  coding standards for ordinary helper code; what it does is the same. A static call
  inside its own class is `self::method()`, a comparison writes a constant
  first (`'a' === $name`), `else if` is `elseif`, literal texts next to each
  other are one literal, an array key that is a constant Int has no spaces,
  and an `Array<String>` parameter has the PHPDoc type `array<int, string>`.
- Added the everyday statements and values of helper code:
  `++`, `--`, `+=`, `-=`, `*=` and `%=` on `Int` locals and proven `Array<Int>`
  indices with 32-bit results; `+=` and assignment of `String` locals, and
  assignment of `Bool` locals; `if` without `else`; `break` and `continue`;
  comparisons as `Bool` values; conditional `Int` and `Bool` values; an `Int`
  joined to text; `for` over a range of `Int`; `switch` over `Int`, `String`
  and closed enum abstract values; constant defaults for `Int`, `String` and
  `Bool` parameters of static methods; any `Bool` condition of a `while` loop;
  and one name for the locals of blocks that follow each other. A
  comprehension over an array literal compiles as well. What stays refused has
  an error at the code that says what to write instead.
- A method may take parameters of any accepted types in any mix, whatever it
  returns: `String`, `Null<String>`, `Int`, `Bool`, `Array<String>`, records and
  lists of records, or no parameter at all. Before, a method that returned `Int`
  took only `Int` parameters, one that returned `Bool` took parameters of one
  type, a `String` method needed a parameter, and a `Void` method could have
  none. Methods of an object follow the same rule and may return the same types.
- A call may be a statement, of a `Void` method or of one whose result is not
  used, which is `$unused = self::add( 1, 2 );` in PHP.
- `Null<String>` accepts any `String` value and a conditional, and the result of
  a call can be compared with `null`.
- An unsupported signature is an error at the parameter or method that
  declares it. Before, a call in a class compiled earlier could get the error.
- A constructor that uses the object before every field has its value is refused,
  because a field without a value is null in Haxe and a fatal error in PHP. This
  also refuses a constructor that compiled and worked, when it calls a method of
  the object that reads no unset field: make that method static, or call it
  after all the fields have their values.
- Two parameters with one name are an error at the parameter, not a crash.
- Fixed wrong output: `Sys.println(1 + count)` joined the two numbers as text,
  so it printed `12` for `count` 2 where Haxe prints `3`. The type of a `+` now
  decides whether it adds or joins, and `Sys.println` prints any accepted `Int`
  value, such as `Sys.println(count)`. An `Int` in one branch of a printed
  conditional or switch whose other branch is text, and a `+` that Haxe types as
  `Dynamic`, are refused; both could be joined as text before.
- A method with an empty body has no blank line in the PHP.
- A `String` closure that captures a local that changes is refused at the
  closure. PHP copies a captured value, and Haxe shares it.
- A local inside a `String` closure that has the name of the closure's
  parameter is refused. Before, it replaced the parameter in the PHP, and the
  closure returned another text than in Haxe.
- A method whose name starts with two underscores, which PHP reserves for its
  own methods, is a compile error at the method.
- Added lists of records: an `Array` of records or record classes as a
  parameter of a static `String`-returning method, lowered to a PHP list of
  the records' arrays with a PHPDoc `array<int, array{...}>` type. An
  argument is an array literal of records or a list parameter with exactly
  the same fields; `[for (item in list) text]` and `list.length` are
  admitted. List locals, returns, index reads, and changes remain rejected.
- Added closed enum abstracts (over `String` or `Int` themselves,
  converting from nothing, with literal constants and only inline methods,
  none untyped) as fields of a record structure. A field holds the
  constant's PHP string or int; the field may be compared with another
  value of the same abstract, and converted to `String` or `Int` by an
  inline `toString`. No PHP class is emitted for such an abstract. An open
  enum abstract in the source root is refused at its declaration; enum
  parameters and locals, and conversions of other values, remain rejected.
- Added record classes: a `final` `@:structInit` class holding only
  `public final` `String`, `Int`, and `Bool` fields with constant
  initializers, without a superclass, interfaces, type parameters, static
  members, or a constructor of its own. A static `String`-returning method
  takes one like a record, as a PHP associative array with a PHPDoc array
  shape, and no PHP class is emitted for it. A `@:structInit` literal becomes
  an array literal in field order, where a left-out field takes its
  initializer. A record class value is passed on only to its own class.
  The constructor must be the generated one in body as well as in tag.
  Another `@:structInit` class taken as a parameter, record class locals and
  return values, and literals whose values call code in another order than
  the fields are declared are rejected; a `@:structInit` class that no method
  takes as a parameter compiles as an ordinary class, as before.
- Added read-only records as parameters of static `String`-returning
  methods: an anonymous structure type, also one that extends another with
  `>` or `&`, whose fields are all `final`, required, named without
  `@:native`, and `String`, `Int`, or `Bool`. A record is a PHP associative
  array with a PHPDoc array shape; an argument is an object literal or a
  record parameter with exactly the same fields. Mutable, method, optional,
  nullable, and other field types, record locals, and records with extra
  fields remain rejected.
- Added an output-folder lock (`.reflaxe.php-lock`) so two builds can no
  longer publish into one folder at the same time. The second build waits up
  to 30 seconds, then fails before it writes anything. A lock left by a killed
  build on the same host is recovered automatically.
- Added signed 32-bit wrap behavior for runtime `Int` addition and
  subtraction. The exact PHP profile now requires 64-bit PHP integers.
- Added signed 32-bit wrap behavior for runtime `Int` multiplication. Safe
  constant products still use readable native PHP multiplication.
- Added signed 32-bit wrap behavior for runtime unary `Int` negation. Safe
  constant negation still uses readable native PHP.
- Added runtime `Int` remainder when the divisor is a compiler-proven nonzero
  constant. Runtime and zero divisors remain rejected.
- Added truncating runtime `Int` division when the divisor is a compiler-proven
  nonzero constant. The compiler-owned helper preserves signed 32-bit overflow.
- Added strict equality and inequality for already typed `Bool` values. Null
  and mixed-type comparisons remain rejected.
- Added strict inequality for already typed `Int` values and source-owned
  `Int` predicates. Float and mixed-type comparisons remain rejected.
- Added strict inequality for already typed non-null `String` values and
  source-owned `String` predicates. Null and coercive comparisons remain
  rejected.
- Replaced the temporary monolithic compiler output with collision-safe
  per-type PHP artifacts and exact maps, a source-derived dependency-ordered
  bootstrap, the explicit `php74-modern-v1` policy, a content-addressed graph,
  and staged hash ownership that preserves unowned files and fails on drift.
- Added fixed `Array<Int>` literals and compiler-proven constant in-bounds
  reads; dynamic and out-of-bounds access remains rejected until an owned Haxe-
  compatible array runtime exists.
- Added the first ordinary-Haxe Reflaxe registration and typed-AST tracer:
  `Sys.println(String)` lowers through the generic PHP IR into deterministic,
  source-mapped, executable PHP without application-authored backend IR.
- Added a typed, generated semantic capability matrix and the first stock-Haxe
  differential slice for small `Int` addition, an initialized local, equality,
  and `if/else`, with PHP warnings and errors kept visible.
- Added required `Int` parameters and returns plus source-owned cross-module
  static calls, emitted as readable native PHP `int` signatures with focused
  optional/default, non-`Int`, and foreign-call rejection cases.
- Added explicit `Int` assignment, `Int <=`, and pre-test `while` lowering with
  stock-Haxe/native-PHP parity; compound assignment and `do-while` remain
  source-positioned failures.
- Added deterministic package-artifact construction and an isolated external
  Haxelib consumer proof.
- Added typed PHPDoc declarations, native typed properties, and the PHP
  `require`/`require_once` expression used by downstream profiles.
- Added authenticated source ranges, semantic node identities, trace anchors,
  and deterministic range-map writing.
- Established the typed PHP IR and deterministic PHP 7.4-compatible printer.
