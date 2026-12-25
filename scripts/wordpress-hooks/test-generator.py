#!/usr/bin/env python3
"""Check the rules of extract-core-hooks.php on a small hand-written source tree.

The tree below imitates WordPress: hook calls with docblocks in the
inline-documentation standard, one per rule. The expected contract lines,
lists and failures are written by hand from the rules in the generator's
header comment, not taken from its output. The run uses the host's PHP; the
real generation runs in the pinned WordPress image (generate.sh).
"""

from __future__ import annotations

import json
import subprocess
import sys
import tempfile
from pathlib import Path

GENERATOR = Path(__file__).resolve().parent / "extract-core-hooks.php"


def doc(summary: str, *params: str, extra: str = "") -> str:
    lines = ["/**", f" * {summary}", " *", " * @since 1.0.0"] + ([f" * {extra}"] if extra else []) + [" *"]
    lines += [f" * @param {param}" for param in params]
    return "\n".join(lines + [" */"])


SAMPLE = "\n".join(
    [
        "<?php",
        doc("Filters the greeting.", "string $greeting The greeting.", "int    $count    How many.", "bool   $loud     Whether loud."),
        "$greeting = apply_filters( 'sample_greeting', $greeting, $count, $loud );",
        # Every caller must pass an argument for the contract to list it.
        doc("Fires after a save.", "int    $id    The ID.", "string $label The label."),
        "do_action( 'sample_saved', $id, $label );",
        "/** This action is documented in wp-includes/sample.php */",
        "do_action( 'sample_saved', $id );",
        # A WP_Post is an argument like the others; every other object, and a WP_Post that may be null, stops the contract.
        doc("Fires for a post.", "int     $post_id The post ID.", "WP_Post $post    The post.", "bool    $update  Whether it is an update.", "WP_User $user    The user.", "int     $count   A number."),
        "do_action( 'sample_post', $post_id, $post, $update, $user, $count );",
        doc("Fires for a post that may be new.", "int          $post_id The post ID.", "null|WP_Post $before  The post before."),
        "do_action( 'sample_post_before', $post_id, $before );",
        doc("Filters the text of a post.", "string  $text The text.", "WP_Post $post The post."),
        "$text = apply_filters( 'sample_post_text', $text, $post );",
        # A callback gives the filtered value back, so it is no post.
        doc("Filters a post.", "WP_Post $post The post.", "int     $count A number."),
        "$post = apply_filters( 'sample_post_filtered', $post, $count );",
        doc("Filters a value.", "string|false $value The value."),
        "$value = apply_filters( 'sample_union', $value );",
        doc("Filters the classes.", "string[] $classes The classes."),
        "$classes = apply_filters( 'sample_classes', $classes );",
        # A union in which no member is ever a String, Int or Bool; the | inside <> is not a member.
        doc("Filters a map.", "array<string, string|bool>|null $map The map."),
        "$map = apply_filters( 'sample_map', $map );",
        doc("Filters an old value.", "string $old The value."),
        "$old = apply_filters_deprecated( 'sample_old', array( $old ), '2.0.0' );",
        doc("Fires for a type.", "string $type The type."),
        'do_action( "sample_{$type}_saved", $type );',
        doc("Filters the value of an option.", "string $value The value."),
        "$value = apply_filters( 'sample_option_' . get_name( 'x' ), $value );",
        '$value = apply_filters( "sample_option_{$names[\'x\']}", $value );',
        doc("Fires where the name starts or ends otherwise."),
        'do_action( "{$type}_sample" );',
        'do_action( "sample-{$type}" );',
        "do_action( $hook );",
        doc("Fires with a hyphen.", "string $name The name."),
        "do_action( 'sample-hyphen', $name );",
        doc("Fires for a file."),
        "do_action( 'sample-file.php' );",
        doc("Fires for a file of a plugin."),
        "do_action( 'sample_file_' . $plugin . '/main.php' );",
        doc("Filters the class name.", "string $class The class."),
        "$class = apply_filters( 'sample_class', $class );",
        doc("Fires early.", "int $level The level."),
        "do_action( '_sample_early', $level );",
        doc("Fires privately.", extra="@access private"),
        "do_action( 'sample_private' );",
        doc("Fires by reference.", "int    $count  The count.", "Sample $sample The object."),
        "do_action_ref_array( 'sample_ref', array( $count, &$this ) );",
        doc("Filters the outer value.", "string $outer The value."),
        "$x = apply_filters( 'sample_outer', apply_filters( 'sample_inner', 'a' ) );",
        doc("Fires with two ways documented.", "int $a First.", "int $b Second."),
        "do_action( 'sample_twice_documented', $a, $b );",
        doc("Fires with two ways documented.", "int $a First.", "string $b Second."),
        "do_action( 'sample_twice_documented', $a, $b );",
        doc("Filters a reviewed value.", "string $value The value."),
        "$value = apply_filters( 'sample_reviewed', $value );",
        doc("Fires to be narrowed.", "int    $first  First.", "string $second Second."),
        "do_action( 'sample_narrowed', $first, $second );",
        doc("Filters a value to be removed.", "int $count The count."),
        "$count = apply_filters( 'sample_filter_removed', $count );",
        doc("Fires to be removed."),
        "do_action( 'sample_removed' );",
        doc("Fires with a spread.", "int $a First."),
        "do_action( 'sample_spread', ...$args );",
        doc("Fires after inline HTML."),
        "?>",
        "<div></div>",
        "<?php do_action( 'sample_html' );",
        "",
    ]
)

CONTENT = "<?php\n" + doc("Fires in a plugin.") + "\ndo_action( 'sample_in_content' );\n"

OVERRIDES = {
    "reviewed": ["sample_reviewed"],
    "omit": [{"hook": "sample_removed", "reason": "a test removes it."}],
    "narrow": [
        {"hook": "sample_filter_removed", "keep": 0, "reason": "a test removes the filtered value."},
        {"hook": "sample_narrowed", "keep": 1, "reason": "a test keeps one argument."},
    ],
}

# Hand-written from the rules: one line per generated field.
EXPECTED_FIELDS = [
    '\tpublic static final _sampleEarly:ActionHook<(level:Int) -> Void> = new ActionHook("_sample_early");',
    '\tpublic static final sampleClass:FilterHook<(classValue:String) -> String> = new FilterHook("sample_class");',
    '\tpublic static final sampleGreeting:FilterHook<(greeting:String, count:Int, loud:Bool) -> String> = new FilterHook("sample_greeting");',
    '\tpublic static final sampleNarrowed:ActionHook<(first:Int) -> Void> = new ActionHook("sample_narrowed");',
    '\tpublic static final sampleOuter:FilterHook<(outer:String) -> String> = new FilterHook("sample_outer");',
    '\tpublic static final samplePost:ActionHook<(postId:Int, post:HookPost, update:Bool) -> Void> = new ActionHook("sample_post");',
    '\tpublic static final samplePostBefore:ActionHook<(postId:Int) -> Void> = new ActionHook("sample_post_before");',
    '\tpublic static final samplePostText:FilterHook<(text:String, post:HookPost) -> String> = new FilterHook("sample_post_text");',
    '\tpublic static final sampleRef:ActionHook<(count:Int) -> Void> = new ActionHook("sample_ref");',
    "\tpublic static final sampleReviewed = Hooks.sampleReviewed;",
    '\tpublic static final sampleSaved:ActionHook<(id:Int) -> Void> = new ActionHook("sample_saved");',
    '\tpublic static final sampleSpread:ActionHook<() -> Void> = new ActionHook("sample_spread");',
    '\tpublic static final sampleTwiceDocumented:ActionHook<(a:Int) -> Void> = new ActionHook("sample_twice_documented");',
]

# Hand-written: why each hook without a field has none, in the generator's list order.
EXPECTED_FILTERS_WITHOUT_CONTRACT = [
    "// fired only from the deprecated functions in a deprecated.php file:",
    '"sample_deprecated_file",',
    "// fired with do_action_deprecated or apply_filters_deprecated:",
    '"sample_old",',
    "// no docblock with @since documents it:",
    '"sample_inner",',
    "// the filtered value is documented as a union or nullable type, such as `string|false`:",
    '"sample_union",',
]
# Hand-written: the filters that cannot be declared, with the reason (a value
# that is never a String, Int or Bool), and those whose contract the override
# list removes, with its reason.
EXPECTED_REFUSED_FILTERS = [
    '"sample_classes: WordPress 7.0 documents its filtered value as `string[]`, which is never a `String`, `Int` or `Bool`",',
    '"sample_map: WordPress 7.0 documents its filtered value as `array<string, string|bool>|null`, which is never a `String`, `Int` or `Bool`",',
    '"sample_post_filtered: WordPress 7.0 documents its filtered value as `WP_Post`, which is never a `String`, `Int` or `Bool`",',
]
EXPECTED_OVERRIDDEN_FILTERS = [
    '"sample_filter_removed: a test removes the filtered value.",',
]
EXPECTED_ACTIONS_WITHOUT_CONTRACT = [
    "// its docblock says @access private:",
    '"sample_private",',
    "// no docblock with @since documents it:",
    '"sample_html",',
    "// scripts/wordpress-hooks/overrides.json: a test removes it.:",
    '"sample_removed",',
]
# Hand-written: the names that are built when they are fired, once each, with * for what fills them. A name that starts
# with it is left out.
EXPECTED_DYNAMIC_HOOKS = ['"sample-*",', '"sample_*_saved",', '"sample_file_*/main.php",', '"sample_option_*",']
# Hand-written: the names with another character than a-z, 0-9 and _.
EXPECTED_SEPARATED_HOOKS = ['"sample-file.php",', '"sample-hyphen",']

# Hand-written: the explanation each cut contract carries.
EXPECTED_NOTES = [
    "Left out: `$label` (`string`). A WordPress 7.0 caller passes only 1 argument.",
    "Left out: `$user` (`WP_User`) and the arguments after it. A callback takes only String, Int, Bool and HookPost arguments in this profile.",
    "Left out: `$before` (`null|WP_Post`). A callback takes only String, Int, Bool and HookPost arguments in this profile.",
    "Left out: `$b` (`int`). Two docblocks of this hook document different arguments from there.",
    "Left out: `$second` (`string`). Narrowed by scripts/wordpress-hooks/overrides.json: a test keeps one argument.",
    "Left out: `$a` (`int`). A WordPress 7.0 caller passes the arguments as a spread or an array variable, so their number is not known.",
    "`do_action_ref_array( 'sample_ref', int $count, Sample $sample )` in `wp-includes/sample.php`, line",
]


def write_tree(root: Path, sample: str = SAMPLE) -> None:
    (root / "wp-includes").mkdir(parents=True)
    (root / "wp-includes/plugin.php").write_text("<?php\n")
    (root / "wp-includes/sample.php").write_text(sample)
    (root / "wp-includes/deprecated.php").write_text("<?php\n" + doc("Filters an old value.", "string $value The value.") + "\n$v = apply_filters( 'sample_deprecated_file', $value );\n")
    (root / "wp-content/plugins").mkdir(parents=True)
    (root / "wp-content/plugins/plugin.php").write_text(CONTENT)


def run(root: Path, overrides: dict[str, object]) -> subprocess.CompletedProcess[str]:
    path = root.parent / "overrides.json"
    path.write_text(json.dumps(overrides))
    return subprocess.run(["php", str(GENERATOR), str(root), str(path)], text=True, capture_output=True, check=False)


def unwrapped(source: str) -> str:
    """The documentation as single-spaced text, so wrapped lines compare as written."""
    return " ".join(line.strip() for line in source.splitlines())


def section(lines: list[str], start: str) -> list[str]:
    begin = lines.index(start) + 1
    end = lines.index("\t];", begin)
    return [line.strip() for line in lines[begin:end]]


def check_positive(scratch: Path) -> None:
    root = scratch / "positive/wordpress"
    write_tree(root)
    result = run(root, OVERRIDES)
    if result.returncode != 0:
        raise SystemExit(f"generator failed on the sample tree:\n{result.stderr}")
    lines = result.stdout.splitlines()
    fields = [line for line in lines if line.startswith("\tpublic static final ")]
    if fields != EXPECTED_FIELDS:
        raise SystemExit("generated fields differ:\n" + "\n".join(fields))
    refused = section(lines, "\t@:noCompletion static final refusedFilters:Array<String> = [")
    if refused != EXPECTED_REFUSED_FILTERS:
        raise SystemExit("refused filters differ:\n" + "\n".join(refused))
    overridden = section(lines, "\t@:noCompletion static final overriddenFilters:Array<String> = [")
    if overridden != EXPECTED_OVERRIDDEN_FILTERS:
        raise SystemExit("overridden filters differ:\n" + "\n".join(overridden))
    filters = section(lines, "\t@:noCompletion static final filtersWithoutContract:Array<String> = [")
    actions = section(lines, "\t@:noCompletion static final actionsWithoutContract:Array<String> = [")
    if filters != EXPECTED_FILTERS_WITHOUT_CONTRACT or actions != EXPECTED_ACTIONS_WITHOUT_CONTRACT:
        raise SystemExit("hooks without a contract differ:\n" + "\n".join(filters + ["--"] + actions))
    dynamic = section(lines, "\t@:noCompletion static final dynamicHooks:Array<String> = [")
    if dynamic != EXPECTED_DYNAMIC_HOOKS:
        raise SystemExit("dynamic hook names differ:\n" + "\n".join(dynamic))
    text = unwrapped(result.stdout)
    for note in EXPECTED_NOTES:
        if note not in text:
            raise SystemExit(f"missing explanation: {note}")
    separated = section(lines, "\t@:noCompletion static final separatedHooks:Array<String> = [")
    if separated != EXPECTED_SEPARATED_HOOKS:
        raise SystemExit("hook names outside a-z, 0-9 and _ differ:\n" + "\n".join(separated))
    for absent in ("sample_in_content", "sample_{", "{$type}"):
        if absent in result.stdout:
            raise SystemExit(f"{absent} must not appear: wp-content is not core, and a dynamic name has no field")


# case: (overrides, sample source or None for SAMPLE, text the failure must contain)
NEGATIVE_CASES: dict[str, tuple[dict[str, object], str | None, str]] = {
    "override that keeps every argument": (
        {**OVERRIDES, "narrow": [{"hook": "sample_narrowed", "keep": 2, "reason": "r"}]},
        None,
        "override for sample_narrowed keeps 2 arguments, but the docblock contract has only 2; remove the entry",
    ),
    "override of a filter that already has no contract": (
        {**OVERRIDES, "narrow": [{"hook": "sample_union", "keep": 0, "reason": "r"}]},
        None,
        "override for sample_union keeps 0 arguments, but the docblock contract has only 0; remove the entry",
    ),
    "omission of a hook that already has no contract": (
        {**OVERRIDES, "omit": [{"hook": "sample_private", "reason": "r"}]},
        None,
        "override for sample_private does not remove or narrow a generated contract; remove the entry",
    ),
    "override of a hook that core does not fire": (
        {**OVERRIDES, "omit": [{"hook": "sample_missing", "reason": "r"}]},
        None,
        "override names sample_missing, which WordPress does not fire with a literal name",
    ),
    "override with another key": (
        {**OVERRIDES, "narrow": [{"hook": "sample_narrowed", "keep": 1, "reason": "r", "type": "Int"}]},
        None,
        'each narrow entry must be {"hook": name, "keep": arguments kept (0 or more), "reason": evidence}',
    ),
    "two hooks with one field name": (
        OVERRIDES,
        SAMPLE + "<?php\n" + doc("Fires twice.") + "\ndo_action( 'sample__saved' );\n",
        "sample_saved and sample__saved give one Haxe field name, sampleSaved",
    ),
    "a guarded word in a summary": (
        OVERRIDES,
        SAMPLE + "<?php\n" + doc("Filters Any value.", "string $value The value.") + "\n$v = apply_filters( 'sample_any', $value );\n",
        "has a word that the weak-type guard rejects",
    ),
}


def check_negative(scratch: Path) -> None:
    for case, (overrides, sample, message) in NEGATIVE_CASES.items():
        root = scratch / case.replace(" ", "-") / "wordpress"
        write_tree(root, SAMPLE if sample is None else sample)
        result = run(root, overrides)
        if result.returncode != 1 or message not in result.stderr or result.stdout != "":
            raise SystemExit(f"{case}: expected exit 1 with {message!r} and no output, got {result.returncode}:\n{result.stderr}")


def main() -> None:
    with tempfile.TemporaryDirectory(prefix="wordpresshx-core-hooks-generator-") as raw:
        scratch = Path(raw)
        check_positive(scratch)
        check_negative(scratch)
    print(f"core hook generator: {len(EXPECTED_FIELDS)} sample contracts and {len(NEGATIVE_CASES)} refusals checked")


if __name__ == "__main__":
    sys.exit(main())
