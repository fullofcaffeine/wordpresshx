# reflaxe.php

Private 0.x workspace package for the generic PHP compiler being continued from the Reflaxe-backed WPHX PHP work.

The current admitted surface is deliberately bounded:

- typed PHP file, namespace, function, class, interface, trait, property, method, statement, and expression IR;
- PHP 7.4-compatible signature types, parameters, by-reference boundaries, native arrays, callable arrays, and closures;
- validated relative file/source paths, identifiers, qualified names, magic constants, and binary operators;
- deterministic declaration ordering plus authenticated declaration, member,
  and statement-level generated/source byte correlation;
- content-bound logical source files, semantic node IDs, explicit line-trace
  anchors, and a deterministic caller-named range-map writer; and
- a real Reflaxe registration/driver tracer that lowers an ordinary Haxe
  `static main` containing `Sys.println(String)` through that IR, without
  application-authored backend IR;
- required Haxe `Int` parameters/returns and source-owned static calls lowered
  to PHP native `int` signatures and deterministic cross-module calls; and
- signed 32-bit wrap behavior for runtime `Int` addition, subtraction,
  multiplication, and unary negation,
  implemented by one mapped compiler runtime helper;
- exact Haxe `String` locals, concatenation of `String` and `Int` operands
  without other coercion, value equality, inequality, `<` and `<=` ordering, and UTF-8
  literal/`Sys.println` byte preservation;
- required non-null `String` parameters/returns and source-owned static String
  calls lowered to native PHP `string` signatures when every Haxe argument is
  itself an admitted non-null String expression;
- typed `Bool` literals/locals, logical negation, direct conditions, required
  non-null parameters/returns, and source-owned static calls lowered to native
  PHP `bool`, plus strict equality and inequality and lazy `&&`/`||` with
  explicit typed grouping so PHP preserves Haxe precedence and short-circuit
  evaluation without admitting truthiness;
- one non-inherited source-owned class shape with a private constructor-set
  `String` field, required `String` constructor parameters, methods, a typed
  object local, native construction, field read, and instance calls;
- required unary `String -> String` closures with read-only lexical `String`
  captures lowered to typed static PHP closures, explicit by-value `use`
  clauses, direct invocation, and independently mapped closure bodies;
- one immediate `throw new haxe.Exception(String)` guarded by one exact
  `catch (error:haxe.Exception)`, lowered to native `RuntimeException`, with
  typed `error.message` access lowered to `getMessage()`;
- Haxe source-character positions converted to authenticated UTF-8 byte ranges,
  so non-ASCII source before or inside a mapped statement remains traceable; and
- deterministic collision-safe PHP files and exact maps per owned Haxe type,
  plus a separate dependency-ordered `bootstrap.php`, a content-addressed
  artifact-graph manifest, and staged generated-file ownership; and
- an optional PHP namespace, `-D reflaxe_php_namespace=Vendor\Package`:
  every generated class, including the runtime helper classes, is declared
  in it and referred to by its root-qualified name, so two programs compiled
  into different namespaces load into one PHP process without a class name
  collision (without it, classes stay global as before);
- a library build, `-D reflaxe_php_library`, for code that PHP calls rather
  than a program with a main class: the build takes no `-main`, emits the
  modules named on the command line and the classes they use, writes no
  `bootstrap.php`, and records `"entrypoint": null` in the artifact graph,
  whose `loadOrder` lists the class files in the order to load them;
- the explicit `php74-modern-v1` target profile, which selects PHP 7.4 and a
  64-bit PHP integer runtime as its floor;
- `strict_types=1` and native `int` signatures, with no floating "latest PHP"
  mode; and
- a neutral generated-PHP lint/runtime fixture that runs on exact PHP 7.4.33 and 8.4.7 containers; and
- one narrow typed native-function boundary: a public static method on an
  `extern` class may use `@:phpGlobalFunction("name")`, and an ordinary Haxe
  call with admitted `String` arguments lowers to a validated, root-qualified
  PHP global call. The call may be a statement, or a value when the method
  is declared (before any type parameter is bound) to return `String` or a
  typedef of it, for example
  `"<" + Native.upper(name) + ">"`. An abstract return, even a plain one
  over `String`, is rejected for a value call, because the extern would
  then create that abstract's values without the abstract's own code. The
  annotation is accepted only on methods. The function name cannot contain
  PHP syntax;
- methods, static or of an object, that return `Void`, `Int`, `Bool`, `String`,
  `Null<String>`, `Array<String>`, `Array<Int>`, a record, or a list of records,
  with any number of parameters. Each parameter is declared by its own Haxe
  type, whatever the method returns and whatever the other parameters are:
  `String`, `Null<String>`, `Int`, `Bool`, `Array<String>`, `Array<Int>`, a
  record, or a list of records (native `string`, `?string`, `int`, `bool`, and
  `array`). An array has its PHPDoc type in `@param` or `@return`, such as
  `@return array<int, string> The list.` A call lowers each argument by
  the type of its parameter. It can be a value, or a statement: of a `Void`
  method, `self::show( 1, $name );`, or of one whose result is not used,
  `$unused = self::add( 1, 2 );`. PHP static analysis takes a dropped result
  for a mistake when the method does nothing else, so the PHP names it. All
  signatures are checked before any method body, so a type that is not
  accepted is reported at the parameter or method that declares it, not at a
  call. The differential fixture `test/differential/everyday-code` (classes
  `Signatures`, `Calling`, and `Ticket`) compares them on the Haxe interpreter
  and on PHP. Refused are
  a constructor parameter that is not a required `String`, two parameters with
  one name, and a constructor that reads a field, calls a method of the object,
  or returns before every field has its value (null in Haxe, a fatal error in
  PHP). A method that computes a field's value must therefore be static. An
  unused call of an `inline` method is refused when Haxe leaves a value
  in its place, such as `count + 1`;
- a text-building slice: `condition ? a : b` (or
  `if`/`else` used as a value) between two Strings lowers to a parenthesized
  PHP conditional that evaluates only the chosen branch; `Std.string` of an
  exact `Int` lowers to `(string)`, which writes the same decimal text; and
  an `Array<String>` parameter, literal, or array comprehension
  `[for (name in values) text]` over a list or a range can be joined with
  a String literal or local separator. The comprehension lowers to
  `implode(separator, array_map(static function (string $name) use (...):
  string { return text; }, values))`. Only the exact loop the Haxe 4.3
  typer makes of a comprehension is accepted (not a guarded one), and its text may read only
  String, Bool, Int, Array<String>, and record locals, which the closure
  copies.
  A range `0...count` in a comprehension lowers to `0 < $count ? \range( 0,
  $count - 1 ) : array()`, because PHP's `range` counts down where Haxe's has no
  elements. A call in the range is refused with advice to use a local.
  No generated PHP assigns a local inside an expression, and a list changes only
  while it has one name (see "lists and records as results and in locals"), so
  the copies and PHP's by-value arrays behave like Haxe's shared values. The differential fixture `test/differential/string-building`
  runs the slice on the Haxe interpreter and on PHP; the semantic-matrix
  negatives `string-array-*`, `comprehension-*`, `std-string-bool`,
  `join-call-separator`, `int-array-join`, `nullable-conditional-branch`,
  and `float-string-parameter` keep the nearby shapes rejected;
- lists and records as results and in locals: a method returns an
  `Array<String>`, an `Array<Int>`, a record or a list of records, a local
  holds one, and a list that a method made grows with `push`:

  ```haxe
  static function filled(names:Array<String>):Array<String> {
      final kept:Array<String> = [];
      for (name in names) {
          if (name != "") {
              kept.push(name);
          }
      }
      return kept;
  }
  ```

  ```php
  /**
   * @param array<int, string> $names Read-only list of strings.
   * @return array<int, string> The list.
   */
  public static function filled(array $names): array {
      $kept = array();
      foreach ( $names as $name ) {
          if ( '' !== $name ) {
              $kept[] = $name;
          }
      }
      return $kept;
  }
  ```

  A list value is a local, an array literal, a comprehension, `names.copy()`, or
  a call. It can be assigned, passed on, looped over, joined (`Array<String>`),
  and asked for its `length`; a record value can be assigned, passed on, and
  read field by field, also straight from a call: `digest(names).title`.

  In Haxe two names can hold one list, so a change through one shows under the
  other; PHP copies an array when it gets a second name. The two differ only
  when a list changes while it has two names. The rule is therefore: **a method
  changes only a list that it made, before another name has it.** A list is made
  by a literal, a comprehension, `copy()`, or a method that was given no list
  with a name. It gets another name when it is assigned to another local, also
  through a method that takes a list and returns one. Another change is an error at that
  line, which advises `final own = names.copy();`. A list that a method takes as a
  parameter never changes in it. Records have only `final` fields, so nothing
  can change one. `PhpListSharing` follows each way through a method, with its
  branches, loops, `break` and `continue`. No list is in a field, a record,
  another list, or a changed local of a closure, so no other name exists that it
  does not see.

  Refused as well, because the two languages differ: `==` between lists or
  records (Haxe asks whether both are one object); an element that may be
  outside the list (see the functions of the standard library below); and a loop over a
  local list that changes or assigns that local. The differential fixture `test/differential/lists-and-records`
  compares what compiles; the semantic-matrix negatives `list-*`,
  `int-list-*`, `record-equality`, `record-local-*` and `record-return-*` keep the rest
  refused;
- the functions of Haxe's standard library that ordinary code calls. Each
  becomes the PHP function that gives the same result, and a function of the
  runtime class `ReflaxePhpLibraryRuntime` only where PHP has none. The class
  holds only the functions that the program calls, and a program that calls
  none has no such class:

  | Haxe | PHP |
  | --- | --- |
  | `names[index]`, when the code shows that it is in the list | `$names[ $index ]` |
  | `names[index] ?? "none"` | `$names[ $index ] ?? 'none'` |
  | `names.contains(name)` | `\in_array( $name, $names, true )` |
  | `names.indexOf(name)` | `ReflaxePhpLibraryRuntime::listIndexOf`; `\in_array` when compared with -1 or 0 |
  | `names.concat(more)` | `\array_merge( $names, $more )` |
  | `names.slice(0, end)`, `slice(start)`, and constants that fit | `\array_slice( $names, 0, $end )`; else `listSlice` |
  | `names.map(name -> ...)` | `\array_map( static function ..., $names )` |
  | `names.filter(name -> ...)`, `[for (name in names) if (...) name]` | `\array_values( \array_filter( $names, static function ... ) )` |
  | `names.reverse()` | `$names = \array_reverse( $names );` |
  | `names.sort(...)` of the elements themselves | `\sort`, `\rsort` or `\usort` |
  | `haxe.ds.ArraySort.sort(cards, ...)` | the same when equal elements are the same value; else `$cards = ReflaxePhpLibraryRuntime::sort( $cards, ... );` |
  | `text.toUpperCase()`, `toLowerCase()` | `\mb_convert_case( $text, MB_CASE_UPPER_SIMPLE, 'UTF-8' )` |
  | `text.substr(start, length)`, `charAt(index)`, `substring(start, end)` | `\mb_substr( $text, $start, $length, 'UTF-8' )`; `charAt` and `substring` in the runtime when a position may be negative |
  | `text.indexOf(part)` | `ReflaxePhpLibraryRuntime::indexOf`; `\strpos` when compared with -1 or 0, as `StringTools.contains` is |
  | `text.split(", ")` | `\explode( ', ', $text )`; `split` in the runtime for a separator that may be empty |
  | `StringTools.trim`, `ltrim`, `rtrim` | `\trim( $text, " \n\r\t\v\f" )` |
  | `StringTools.startsWith`, `endsWith` | `\strncmp`, `\substr` |
  | `StringTools.replace` | `\str_replace`; `\implode` of `split` for a text that may be empty |
  | `StringTools.lpad` | `\str_pad` for a number and one ASCII character; else `lpad` |
  | `Std.parseInt(text) ?? 0` | `ReflaxePhpLibraryRuntime::parseInt( $text ) ?? 0` |
  | `Std.int(a / b)`, `a % b` | `ReflaxePhpInt32Runtime::divide`, `$a % $b` |
  | `Math.floor(a / b)`, `ceil`, `round` | `(int) \floor( $a / $b )`, `\ceil`, and `\floor( ... + 0.5 )`, because Haxe rounds a half up |
  | `Std.int(Math.max(a, b))`, `min` | `\max( $a, $b )`, `\min` |
  | `a & b`, `a \| b`, `a ^ b`, `~a`, `a >> 2` | the same |
  | `a << b`, `a >>> b`, `a >> b` | in the runtime, with 32-bit results and Haxe's five bits of distance, unless constants show that PHP gives the same |

  - **What the code has checked.** Outside a list Haxe gives null and PHP a
    warning too, and PHP throws for a division by 0. So an element without `??`
    and a divisor compile only where the code shows that they are safe
    (`PhpProvenBounds`): in the branch or the rest of the block that
    `names.length > 0`, `index < names.length` or `total != 0` guards, in a
    `switch` over the length, in `for (index in 0...names.length)`, or after a
    literal. It holds for a local that the method does not assign again, and a
    list that it does not shorten. `Math.floor`, `ceil` and `round` need a
    divisor above 0 or a constant below -1.
  - **`??`** compiles after an element, a `Null<String>` and `Std.parseInt`.
  - **Sorting.** The comparison must be a function literal that is surely an
    order: it compares the same value of both elements, by the first that
    differs (`PhpSortOrder`). Haxe does not say where `Array.sort` leaves
    elements that compare as equal, and its interpreter moves them. So
    `Array.sort` compiles only when such elements are the same text or number.
    `ArraySort.sort` keeps their order, on PHP 7.4 too, where `usort` does not.
    `a.count - b.count` becomes `<=>`: for numbers so far apart that the
    difference is no `Int`, Haxe's comparison is no order, and PHP sorts them.
  - **Sharing.** `concat`, `slice`, `map`, `filter` and `split` always give a
    new list, also one with the same elements, so a method may change it.
    `reverse` and `sort` change the list, under the rule above.
  - **Order of calls.** Where a PHP function takes its values in another order,
    or `filter` and `map` of one comprehension both call methods of the program,
    the code is refused when that could show.
  - **Letters.** `toUpperCase` maps one letter to one letter, as Haxe does:
    `"straße"` gives `"STRAßE"`. The tables of PHP and Haxe are of different
    Unicode versions, so they differ for some rare letters, such as Georgian
    ones and `ǆ`. Both functions need PHP's `mbstring` extension; the others need
    only `mb_substr` and `mb_strlen`.
  - **Numbers at the end of Int.** For `Math.floor(-2147483648 / 1)` PHP gives
    that number and Haxe's interpreter 0.

  Refused: a value to look for in a list of records (Haxe looks for the same
  object), `indexOf` with a start, a method as the argument of `map`, `filter` or
  `sort`, a literal that does more than give one value, `Float` values, and
  every other function, such as `insert`, `lastIndexOf`, `charCodeAt` and
  `rpad`. The differential fixture `test/differential/standard-library`
  compares each form with places outside the list or text, characters of one
  to four bytes and the ends of `Int`, also on PHP 7.4; the semantic-matrix
  negatives `list-element-*`, `list-contains-*`, `sort-*`, `parse-int-*` and the
  others at the end of the list in `test-semantic-matrix.sh` keep the rest
  refused;
- the everyday statements and values of helper code, each compared on the Haxe
  interpreter and on PHP by the differential fixture
  `test/differential/everyday-code`:
  - `count++`, `--count` and `total += step` (also `-=`, `*=`, `%=` with a
    divisor that is not 0, and the bit operators) on an `Int` local or a proven `Array<Int>` index become
    an assignment with the 32-bit helper, `$total =
    \ReflaxePhpInt32Runtime::add( $total, $step );`; `text += value` becomes
    `$text .= $value;`, and `String` and `Bool` locals can be assigned.
    `++` and `--` inside a larger expression are written as a statement of
    their own before or after it. `while (count-- > 0)` becomes `while ( true )`
    with the change and `if ( $previous_count <= 0 ) { break; }` at its start,
    so `continue` still counts. They are refused where that could change the
    meaning: where the statement uses the local again, where only some runs
    reach them (the right side of `&&`, a branch of `?:`), in the head of a `for` loop, and in the condition of a
    `do`-`while` whose body has a `continue`. An assignment as a value is refused.
  - An `if` without `else`, also with an early `return`; `break` and
    `continue`.
  - A comparison of two `Int`s or two `String`s as a `Bool` value, returned,
    stored, or joined with `&&` and `||`; `condition ? a : b` for `Int` and
    `Bool` as for `String`.
  - An `Int` joined to text, also by interpolation: `"Page " + page` becomes
    `'Page ' . $page`. `Bool`, `Float` and `null` are refused, because Haxe and
    PHP write them differently.
  - `Sys.println` of an `Int`: `Sys.println(1 + count)` prints the sum. The type
    of a `+` decides whether it adds or joins. A value whose branches are partly
    `Int` and partly `String` is refused; write the `Int` with `Std.string`.
  - `for (index in start...end)` becomes `for ( $index = 0; $index < $count;
    ++$index )`. The index stops at an `Int`, so it needs no overflow check. An
    end that is not a constant, a record's field, or a local the body leaves
    alone is computed once, before the loop.
  - `for (name in names)` becomes `foreach ( $names as $name )`, over a list of
    `String`, `Int` or records, or an array literal of `String`, `Int` or
    `Bool`. Haxe reads the list again on each pass and `foreach` does not, so a
    loop that changes its list is refused. So are `for (index => name in
    names)`, a literal of records written in the loop, and a literal that reads
    a local the loop changes.
  - The compiler sets Haxe's `loop-unroll-max-cost` define to 0, so that a short
    loop stays a loop. Without it, Haxe's optimizer writes a loop over an array
    literal out pass by pass and evaluates the second element after the first
    pass. The PHP evaluates the whole literal first, as the loop is written, so
    a literal whose elements call methods with side effects can run in another
    order than in a default Haxe build.
  - `do`-`while`. `var size:Int;`, also of `String` or `Bool`, which each branch
    assigns later. Haxe refuses a read before that, except after a `break` or
    `continue` of a `do`-`while`, where the read gives null; reflaxe.php refuses
    to leave such a loop before the local has a value. A closure cannot read such
    a local.
  - `switch` over an `Int`, a `String`, or a closed enum abstract's value
    becomes `if`, `elseif` and `else` with `===`, not PHP's `switch`, whose
    `==` takes `"10"` and `"1e1"` for one value. A `switch` that a statement
    returns or stores moves the statement into its branches; inside a larger
    expression it becomes conditional expressions, if it reads a local and
    each case is one expression.
  - A constant default for an `Int`, `String` or `Bool` parameter of a
    method, `size:Int = 2`, becomes PHP's own. A default before a required
    parameter, which PHP does not have, is written at the call. An optional
    parameter without a default is refused.
  - Blocks that follow each other may use one name for their locals. A local
    that hides another one that is still in use is refused, because PHP has
    one scope for a function;
- read-only records as parameters of those methods. A record is an anonymous structure type, written as a `typedef`
  or in place, whose fields are all `final`, required, named without
  `@:native`, and `String`, `Int`, or `Bool` (also through typedefs and
  plain abstracts), such as `typedef RecipeCard = {final dish:String;
  final minutes:Int; final vegetarian:Bool;}`. A plain abstract over
  `String` with no conversion from or to `String` at all, which only a
  library's compile-time macro can make (as the WordPress SDK makes
  `ValidatedUrl` and `BlockContent`), is a `String` field like any other,
  in a record and in a record class: the differential fixture
  `test/differential/string-abstract-record-fields` builds such values
  with a macro in its `lib/`, reads them alone, in a list of records and in
  a record class, passes one on to a method that takes it, compares them,
  and keeps a golden of the PHPDoc shapes, where each one is a `string`. A
  library abstract over `String` can declare inline instance methods.
  For example, `public inline function isEmpty():Bool return this == "";`
  tests the value without exposing a conversion. The same rule applies to
  parameters and record fields. The fixture checks both equality and
  length, including the text `"0"`. The compiler checks the expressions
  that Haxe inlines at each call. A non-inline method or a conversion
  function still disqualifies the abstract. The semantic matrix covers
  both cases and rejects methods marked `:has_untyped`. Application-owned
  abstract member methods remain outside this profile.
  A structure that extends another, `{> Base, final rank:Int;}` or
  `Base & {final rank:Int;}`, is a record when all of its merged fields
  qualify. In PHP a record is an
  associative array keyed by field name: the parameter is declared
  `array`, and the method's PHPDoc gives it an array shape, `@param
  array{dish: string, minutes: int, vegetarian: bool} $card`, which
  PHPStan level 6 requires and reads; `card.dish` reads `$card['dish']`.
  An argument is an object literal, lowered to `array( 'dish' => ..., )`
  with its values in the order written, so PHP evaluates them in Haxe's
  order, or a record parameter whose type has exactly the same fields.
  Haxe also accepts a record with more fields; PHP and PHPStan would too,
  but it is rejected conservatively, so each record's PHP array holds
  exactly the keys its type declares. The fields are final and no admitted
  code assigns, compares, or returns a record, so PHP copying the array is
  unobservable. An associative array was chosen over a generated class
  because Haxe types records by their fields: two record types with the
  same fields are one type, so a record passes between them as the same
  array, where two PHP classes would not be interchangeable. The
  differential fixture `test/differential/records` runs the slice on the
  Haxe interpreter and on PHP and keeps goldens of the generated PHP
  reviewed by hand; the semantic-matrix negatives `record-*` keep a
  mutable (also an inherited one), method, optional, `Null<String>`,
  `Float`, record, or `@:native` field, a record with more fields than the
  parameter, and a null argument rejected, each field
  problem reported at that field's declaration. A record is not yet a
  field of another record or a constructor parameter, and a String written directly in an object literal for a
  field typed as a plain abstract is rejected, because Haxe types that
  conversion as a cast;
- the type of a value: a plain abstract over `String`, `Int` or `Bool` is that
  PHP value, so the PHP cannot show that a `String` was passed off as one.
  reflaxe.php refuses it at compile time: the type of each expression must
  follow from the types of its parts. So `cast` never gives a value a type that
  Haxe would not give it without the cast, and neither does a default of a
  parameter or a record class's field. Nor does an inlined function whose
  parameter takes more types, such as `EitherType<String, CheckedText>` or
  `Array<Dynamic>`: a field, a method or an element has the type that its real
  owner gives it, not the one that the function was written for. An abstract
  that converts to or from `Dynamic` gives no conversion by that: what is inside
  it must fit, too. Where nothing
  says what a value is, it is refused. The casts that Haxe adds itself, for an
  optional field of a record class, are accepted. For an inline String
  query, Haxe represents the receiver as a conversion to `String`. The
  compiler looks through that conversion only for `==`, `!=` and
  `.length`. It checks the receiver and never supplies that conversion as
  a String argument, stored value or return value.
  A library's macro makes a value of its own abstract with a typed expression of
  the form
  `{expr: TMeta({name: ":phpGivenType", params: [], pos: pos}, value), pos: pos, t: abstractType}`.
  Only a macro can build one: Haxe drops the metadata where source code has it.
  A macro that goes the other way, and writes a value of its abstract into a
  `String`, puts two layers directly around `value`, inside that metadata:
  `TParenthesis` with the type `String`, and in it a `TMeta` of any other name
  with the type that the macro checked. Haxe resets the type of the parentheses
  where it inlines the function around them. Another value can be there then, so
  reflaxe.php refuses it. The semantic-matrix fixture `type-conversions` has the
  refused routes, and the differential fixture
  `test/differential/type-conversions` has the accepted ones;
- record classes, which those methods take like records: a `final`
  `@:structInit` class that extends and implements nothing, has no type
  parameters and no static members, keeps the constructor `@:structInit`
  generates, and holds only `public final` fields of the record field types,
  each with no initializer or a constant one, such as
  `@:structInit final class RecipeCard { public final dish = "Soup"; public
  final servings:Int; }`. Haxe types a record class by its class, so a
  record class value goes only where its own class is expected, never where
  a structure with the same fields is. In PHP it is the same associative
  array as a record, with the same PHPDoc array shape; no PHP class is
  emitted for it. A `@:structInit` literal is lowered to `array( ... )` with
  one entry per field in declaration order: a field the literal leaves out
  (or gives `null`, which the generated constructor treats the same way)
  takes its initializer, and a field without one must be given. Haxe keeps a
  literal's written order by computing values into locals first; those are
  put back into their entries when that keeps the same order, and a
  literal whose values call code in another order than the fields are
  declared is rejected. The differential fixture
  `test/differential/record-classes` runs the slice on the Haxe interpreter
  and on PHP with goldens reviewed by hand; the semantic-matrix negatives
  `record-class-*` keep a mutable, method, private, optional, `Float`,
  nested, `Null<String>`, or `@:native` field, a computed initializer, a
  class without fields, one that is not final, extends a class, implements
  an interface, declares its own constructor, has type parameters or a
  static member, a `Null<Card>` parameter, a value passed as a structure, a literal `null` for a
  field without an initializer, and
  a reordered literal rejected. `@:compilerGenerated` alone does not make a
  constructor the generated one: its body must only store each parameter in
  its field, in declaration order (`record-class-forged-constructor`).
  Another `@:structInit` class that a method takes as a parameter is
  refused at the member that breaks the rules; one that no method takes
  stays an ordinary class with the rules of other classes, as before (the
  `Greeter` class of the same fixture);
- lists of records: an `Array` of records or record classes taken as a
  parameter of those methods, such as `entries:Array<Entry>`. In PHP it is
  a list of the records' associative arrays, declared `array` with the
  PHPDoc `@param array<int, array{id: int, title: string}> $entries`. An
  argument is an array literal of record values, lowered to
  `array( array( ... ), ... )` with the items in the order written, or another
  list value whose records have exactly the same fields. The array
  comprehension `[for (entry in entries) text]` lowers to
  `array_map(static function (array $entry) use (...): string { ... },
  $entries)`, whose text reads the record's fields, and `entries.length`
  lowers to `count($entries)`. A method does not change a list it takes, and
  reads an element only in a loop (`record-list-*` negatives);
- closed enum abstracts as fields of a record structure or a record class,
  whose initializer is then one of the constants: an enum abstract over `String` or `Int` themselves (through
  typedefs, never through another abstract such as a brand type), without
  type parameters, that converts from nothing, whose constants are
  literals, and whose other members are `inline` methods, none of them
  marked `:has_untyped`, such as
  `enum abstract Status(String) { final Draft = "draft"; }`. In PHP the
  field holds the constant's string or int. Haxe 4.3.7 inlines a constant
  such as `Draft` as an unchecked conversion of its literal and the
  abstract's inline `toString() return this;` as an unchecked conversion of
  the value; reflaxe.php lowers a conversion of a literal only when it is
  one of the abstract's constants, and a conversion of a value only to
  `String` or `Int` themselves. It compares two values of the same
  abstract with `===` or `!==`. It compiles no class for the abstract, and
  decides once per build, before dead-code removal can delete the inlined
  constants, that it is closed. An open enum abstract declared in the
  source root is refused at its declaration with the reason; one from a
  library is refused where a record field has it. An enum parameter or
  local, concatenating an enum value to a String, and a conversion of any
  other value stay rejected (`enum-*` negatives). The differential fixture
  `test/differential/record-class-enums` has them in record classes, and
  `test/differential/record-lists` runs both slices on the Haxe
  interpreter and on PHP, also on PHP 7.4.33 and 8.4.7 in
  `scripts/test-php-matrix.sh`, with a golden of the generated PHP reviewed
  by hand, and includes an enum abstract declared outside the source root,
  as a library declares one; it is also built with `-dce full`, and
  `scripts/test-warm-server.sh` checks that a warm compilation server reads
  it as a cold build does;
- every admitted type also when it is reached through a typedef
  (`typedef Count = Int`, including typedefs of typedefs) or a plain abstract.
  A plain abstract has no members, apart from the inline String methods
  described above. Core types, enum values, operator overloads (with or
  without a body), `@:from` and `@:to` functions, array access and field
  resolution exclude an abstract from this rule. Its
  values are its underlying values at run time, so `abstract Score(Int) from
  Int to Int {}` lowers exactly like `Int`. Types are matched by module and
  type path. Abstracts that do declare such members, including `haxe.Int32`,
  `UInt`, and enum abstracts, keep their own identity and stay rejected.

One pass decides admission and produces the PHP IR: `PhpTypedAstLowerer`
reports a positioned compile error at the first shape it cannot translate.
It also rejects any member that uses `untyped`, which Haxe records only as
`:has_untyped` metadata on the field: an untyped expression takes whatever
type its context expects without a check, so it could give a plain String
the type of an abstract whose values only its own code may create. It
runs on the trees Haxe hands to after-typing callbacks, before Haxe's own
filters rewrite function bodies, so the PHP follows the program as written.

This is not yet a complete arbitrary-Haxe PHP backend. The first driver path is
an architecture tracer, not a compatibility claim: typed-AST lowering breadth,
the Haxe runtime/stdlib strategy, official Haxe-suite qualification, WordPress
package index/trace policy, and public release remain separate gated work.

## Boundary

This package must remain independent of WordPress and the SDK application packages. It may not contain WordPress paths, hooks, handles, plugin classes, `@:wp.*` metadata, or imports from `compiler/wordpress` or `packages`.

The future WordPress profile consumes this package. The generic package never consumes the profile.

## Test

From the repository root:

```bash
bash compiler/reflaxe.php/scripts/test.sh
```

The test compiles the Haxe test harness with Haxe 4.3.7, checks deterministic
snapshots and rejected unsafe names/operators, emits a neutral multibyte
source-correlation fixture, and runs `php -l` plus native PHP execution. It also
compiles the ordinary-Haxe tracer twice, compares the emitted PHP and exact map,
checks the PHP against a manually reviewed golden, verifies source spans with an
independent reader, and proves unsupported typed AST fails without partial
output.

The tracer's intentionally tiny application source is
[`test/compiler-tracer/src/tracer/Main.hx`](test/compiler-tracer/src/tracer/Main.hx).
It imports neither compiler internals nor PHP IR. Additions to this lowering
surface must start with a concrete behavior scenario and retain both the
focused deterministic regression and the real Haxe → PHP → native-PHP path.

The first native interop owner is separate from the semantic matrix:

```bash
bash compiler/reflaxe.php/scripts/test-native-global.sh
```

Its application calls a typed `printf` extern and never imports compiler
internals or backend IR. A manually authored PHP golden and stdout expectation
are checked with the native PHP parser/runtime. Missing annotations and invalid
function names fail at the Haxe source boundary without partial output. This is
not arbitrary PHP injection or broad native interop: only static extern calls
whose parameters are declared `String` or `Int` are accepted; any other
declared type, such as `Bool`, is a compile error at the argument. The
differential fixture `test/differential/native-string-call` uses a
`String`-returning native function as a value; its `php-support` extern names
PHP `strtoupper` and its `interp-support` model gives the interpreter the same
ASCII behavior. `test/differential/native-int-arguments` passes `Int`
literals, locals, negative numbers, arithmetic and a method result to
`str_repeat`, `substr` and `sprintf`; `scripts/test-php-matrix.sh` also runs
it on PHP 7.4 and 8.4 against the interpreter's output.

A public static extern method with `@:phpComment` and the signature
`(comment:String, value:String):String` is a comment marker: the generated PHP
prints the comment as a block comment on its own line and the value on the
next, with nothing else on either line. Outside an argument list the two
lines are in parentheses; a call with a commented argument puts one argument
on each line. Gettext extractors such as `wp i18n make-pot` give a comment to
every call on its own line and the next, so another call is always at least
two lines after the comment. The comment must be one literal line without
`*/`. The native-global fixture prints both forms, and negatives refuse a
non-literal comment and one with `*/`.

The next incremental behavior owner is:

```bash
bash compiler/reflaxe.php/scripts/test-semantic-matrix.sh
```

It derives [`semantic-capabilities.json`](semantic-capabilities.json) from the
typed `PhpSemanticCapabilities` registry, fails on stale or overbroad states,
and admits small `Int` literals, addition, subtraction, initialized locals,
equality, and `if/else`. Exact `Int` conditions also admit `<`, `<=`, `>`, and
`>=`. It admits required `Int` parameters and returns. It also admits
source-owned static calls, explicit assignment, and pre-test `while`. The array
subset includes fixed `Array<Int>` literals and
exact length. It includes direct result-discarded push and non-empty pop.
It also includes compiler-proven constant in-bounds reads and writes.
The matrix admits exact UTF-8 String literals, initialized String locals, and
concatenation of Strings and Ints. It also admits String value
equality, inequality, `<`, `<=`, and `>` ordering, and printing. Required non-null
String parameters and returns are admitted for source-owned static calls and
predicates. Ordinary Haxe without strict null safety permits `null` where a
`String` is expected. The compiler rejects that argument instead of generating
a PHP call with different behavior. Calls from handwritten weakly typed PHP
are a separate adapter and ABI concern. This source-owned call claim does not
cover them.
The numeric subset preserves Haxe grouping and operator precedence. It keeps
`9 - (4 - 2)` grouped in the generated PHP. It also distinguishes
`2 + 3 * 4` from `(2 + 3) * 4`. Safe constant multiplication uses native PHP.
Runtime multiplication uses the compiler-owned signed 32-bit helper. The
required 64-bit PHP intermediate can hold every product of two Haxe `Int`
values. Runtime unary negation uses the same helper and wraps the Haxe minimum
`Int` back to itself. Safe constant negation still uses native PHP. Float
multiplication and negation fail before output. The remainder slice uses
native PHP `%` for exact `Int` expressions when the divisor is a
compiler-proven nonzero constant. The dividend can be a runtime value. Runtime
divisors, floating-point remainder, coercion, and general
numeric behavior remain unproved. The division slice accepts
`Std.int(left / right)` when both operands are exact `Int` expressions and the
divisor is a compiler-proven nonzero constant. Safe constant expressions emit
modern PHP `intdiv`. Runtime dividends use the compiler-owned signed 32-bit
helper, including the minimum `Int` divided by `-1`. Runtime or zero divisors,
Float operands, plain Float division, and other `Std.int` calls fail
before output or remain unproved.
The ordering slice lowers native PHP comparisons only after both operands have
exact Haxe `Int` type and pass the existing `Int` expression validator. A
stock-Haxe-valid Float ordering fixture fails before output. Mixed numeric,
null, object, coercion, spaceship, NaN, and general comparison behavior remain
unproved.
Exact `Int` inequality uses the same operand validator and emits PHP `!==`.
The first source-owned `Int` predicate returns that result as native PHP
`bool`. A stock-Haxe-valid Float inequality fixture fails before output.
Exact non-null `String` inequality likewise emits PHP `!==` only after both
operands pass the admitted String validator. The source-owned String predicate
uses native PHP `string` parameters. A null argument remains a compile-negative
boundary.
Exact non-null `String` `<`, `<=`, `>`, and `>=` ordering compares `strcmp(left, right)`
with zero after both operands pass the same String validator. This preserves
lexical ordering for numeric-looking Strings such as `"10" <= "2"`. Direct
PHP `<=` returns a different result because PHP compares those values as
numbers. The vertical also checks equality, a false reverse case, and
multi-byte UTF-8 values. Null operands, locale-aware
ordering, normalization, malformed UTF-8, and coercion remain unproved.
The first explicit nullable slice is narrower: `Null<String>` locals may be
initialized from `null` or an admitted String, passed to a source-owned required
`Null<String>` parameter, and compared with `null` using `==` or `!=`. The
compiler emits PHP 7.4-compatible `?string` signatures, native `null`, and
strict `===`/`!==` checks. `Null<Int>`, `Null<Bool>`, nullable objects or arrays,
mutation, optional/default parameters, dereference/flow narrowing, foreign
callers, and general null/runtime behavior remain rejected or unclaimed. The
same slice admits `Null<String>` as the type of any parameter and as a return
type, emitting `?string`. A nullable value is `null`, a `String` value, a
`Null<String>` local, a call that returns one, or a conditional between such
values; `null` checks accept a local or a call on either side. No other type may be
nullable.
The same fail-closed rule applies to the admitted Boolean slice: exact Bool
literals, locals, logical negation, direct conditions, required non-null
parameters/returns, source-owned calls, strict `==`/`!=`, and lazily evaluated
`&&`/`||` lower to native PHP `bool`. Equality uses PHP `===`/`!==` only after
both operands pass the admitted Bool validator. Bool binary expressions use a
typed parenthesized PHP IR node, so mixed `(a || b) && c` grouping is retained
instead of delegated to target precedence. Stock-Haxe-valid Bool/null equality,
a null Bool argument, and foreign Bool calls are rejected before emission. PHP
truthy coercion, bitwise Bool operations, object identity, and
weak-PHP callers remain separate capabilities.
The same fixture now includes a third source-owned class. It proves a narrow
modern object path: Haxe `new Greeter(...)` becomes a dedicated PHP class with a
private typed property, `__construct`, and native instance call. The field must
be private, `String`-typed, and constructor-only; mutable fields, inheritance,
interfaces, overrides, accessors, nullable objects, and general object/runtime
semantics still fail closed or remain unclaimed.
The callback slice additionally proves one required unary `String -> String`
function value with read-only `String` captures. It lowers to a native static
PHP closure with `string` parameter/return types and by-value captures, then is
invoked directly from Haxe. Multiple/optional parameters, non-String or mutable
captures, nested closures, `this`, closure escape/return, recursion, variadics,
foreign callables, and general function values remain rejected or unclaimed.
The exception slice proves only one immediate Haxe `Exception` throw and one
matching catch in the same method, including a typed caught-message read.
Multiple or nested try blocks, arbitrary thrown values, other exception types,
finally, rethrow, exception inheritance, foreign exceptions, and broad
exception/runtime behavior remain rejected or unclaimed. A Haxe local may not
hide another one that is still in scope, because PHP catch and
ordinary locals share function scope; a stock-Haxe-valid collision fails before
publication instead of silently changing behavior.
Its three-module fixture runs under stock Haxe and generated PHP; their stdout
must be byte-identical, and any PHP warning, error, or fatal fails the lane.
Signature types outside the admitted ones, optional parameters without a constant default, foreign static calls,
array indices that no check guards, implicit
String coercion of anything but an `Int`, null String/Bool arguments, foreign String/Bool calls, mutable
instance fields, inherited instance layouts, unsupported closure shapes, and
mutable captured Strings fail without
partial output. An unguarded array access stays rejected because native PHP would
emit an undefined-key warning where stock Haxe returns `null`. Array `.length`
uses native PHP `count`.
A direct `values.push(value)` statement lowers to `$values[] = value` for a
list that the method made. The compiler updates its proof of the shortest
length of an `Array<Int>` before later reads.
The direct statement `values[1] = value` lowers to a native PHP indexed write
only when the compiler proves that index. A direct result-discarded
`values.pop()` lowers to native `array_pop($values)` only when the compiler
proves that the owned array is not empty. The compiler reduces that length
before it checks later reads. Push or pop return values, empty pop, a change of
a list that may have a second name, and dynamic or out-of-bounds writes remain
rejected. The first owned
runtime slice now lowers non-null `String.length` to an on-demand,
typed-IR-authored PHP helper that counts Unicode scalar values, so
`"A🚀".length` is `2` rather than PHP's `strlen` byte count of `5`. It requires
no `mbstring`, rejects malformed UTF-8 explicitly, and is emitted, mapped,
owned, and dependency-ordered only when used. Text normalization, grapheme behavior, nullable receivers, and the broader Haxe
runtime remain unclaimed. Unsupported and unverified runtime/stdlib features
remain named and owned in the matrix.

The current driver emits one file per owned Haxe type. Path segments are
length-prefixed, so distinct module/type identities cannot collapse through a
separator or case-normalization shortcut. A source-derived dependency plan
orders the generated bootstrap independently of Reflaxe callback order. Classes
that call each other load in the order of their paths, because PHP looks a class
up only when a call runs. Inheritance, static variables and `__init__`, which would need the
other class while a file loads, are refused where they are declared. A general
autoloader, additional
PHP profiles, and broader Haxe module/runtime semantics remain future
capabilities rather than implied support. A configured namespace changes only
the namespace line of each file and the qualified names of references.

The namespace and library options have their own gate:

```bash
bash compiler/reflaxe.php/scripts/test-library.sh
```

It builds the neutral library in `test/library` twice into the namespaces
`Acme\First` and `Acme\Second`, loads both into one PHP process from their
`loadOrder`, and compares the output of a PHP caller with the hand-written
`expected.stdout`. Two builds without a namespace collide, which shows what the
namespace prevents. It also compares a class with a golden reviewed by hand,
requires byte-identical rebuilds, and rejects a library build with a main
class, a build without a main class that is not a library, and an absolute or
invalid namespace before any output. The differential fixture
`test/differential/namespaced-program` runs a program with classes, a
`@:native` class, both runtime helpers, a closure, and an exception in a
namespace on the Haxe interpreter and on PHP.

Generated publication uses `.reflaxe.php-owned-files.v1`: only files whose
previous content and length still match the ledger may be updated or removed,
unowned collisions and locally modified generated files fail before
publication, artifacts are staged and verified, and the ownership ledger is
published last. The focused owner exercises stale removal, collision and edit
rejection, same-process rollback, and preservation of unrelated files:

```bash
bash compiler/reflaxe.php/scripts/test-generated-output-owner.sh
```

Only one build at a time publishes into an output folder. A build that has
changes to publish first creates `.reflaxe.php-lock` in the folder, with an
operation that fails if the file already exists, and deletes it when it
finishes or fails. A second build waits for up
to 30 seconds and then fails before it writes anything, naming the other
build's process and the lock file. A lock left by a killed build on the same
host is deleted automatically when its process no longer exists. A lock from
another host (for example a container that shares the folder), or one that
cannot be read, is never deleted automatically: the build fails after the wait
and says which file to delete. Machines that share an output folder therefore
need distinct host names. A rebuild with nothing to change only reads the
folder and does not take the lock.

The downstream WordPress compiler independently packages the authenticated
module graph into a deterministic plugin-shaped artifact. That one-way proof
does not add WordPress concepts to this package or broaden the compiler's Haxe
semantic claims.

Prove the release-shaped package seam independently:

```bash
bash compiler/reflaxe.php/scripts/test-package.sh
```

That gate builds the source-only package twice and requires byte-identical ZIPs,
installs the exact archive into a disposable Haxelib repository, and first
proves that the package cannot resolve before installation. The gate packages
each exact installed dependency as a local seed. It installs those seeds with
dependency fetching disabled. Thus, a package test does not depend on the
Haxelib network after the workflow installs its exact toolchain.

The gate then compiles a neutral external Haxe application. The application
emits ordinary PHP through the installed typed IR and printer. The gate checks
and runs that PHP. Neither the consumer nor its generated output resolves the
WordPress profile, SDK packages, this checkout, a sibling checkout, or
`haxelib dev`.

The generated `build/package-artifact/artifact-manifest.json` binds the archive
to its source-tree hash, archive hash, Git commit, dirty state, fixed timestamp,
and publication status. CI adds `--require-clean`; ordinary local development
may exercise intentional uncommitted changes without turning them into release
evidence.

Run the exact PHP floor/current matrix after the package test has generated its fixture:

```bash
bash compiler/reflaxe.php/scripts/test-php-matrix.sh
```

The matrix uses immutable official PHP container index digests and disables
container networking during lint/runtime execution. The generic writer accepts
the map identity from its caller, so the neutral package does not own the public
WordPressHx `*.haxe-map.json` format, package source index, or CLI. Those remain
one-way consumers in `compiler/wordpress` and `packages/cli`.

## Origin and release status

[`provenance.json`](provenance.json) records the exact `wordpresshx-port` source commit, tree, blobs, hashes, transformations, and exclusions. The compiler is GPL-2.0-or-later, as its imported source is ([notice](LICENSE.md)). This package is version `0.0.0` and must not be published yet (SDK-002). Its Haxelib `url` identifies the canonical SDK monorepo established by SDK-004; that repository URL does not authorize package publication, and the source provenance URLs remain exact and independent of the destination.

Package ownership and extraction triggers are defined by [ADR-004](../../docs/adr/004-generic-php-compiler-home.md).
The package-owned [extraction procedure](EXTRACTION.md) defines defect routing,
the maintained standalone seam, immutable downstream pins, and the steps that
apply only after an ADR-004 trigger is accepted.
