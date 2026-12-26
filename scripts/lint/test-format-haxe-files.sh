#!/usr/bin/env bash
set -euo pipefail

# Test scripts/lint/format-haxe-files.sh with the real formatter and Haxe's
# real parser: it formats ordinary files, and it gives back a file whose markup
# the formatter breaks. Every expected text here is written by hand.

command="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/format-haxe-files.sh"
work="$(mktemp -d "${TMPDIR:-/tmp}/wordpresshx-format-haxe-test.XXXXXX")"
trap 'rm -rf "${work}"' EXIT

fail() {
  echo "format-haxe-files test: $1" >&2
  [[ -f "${work}/output.txt" ]] && cat "${work}/output.txt" >&2
  exit 1
}
# source NAME BODY: a class in a package, with an import that Haxe cannot find here.
source_of() {
  printf 'package shop;\n\nimport not.there.Select;\n\nclass %s {\n\tstatic function view(label:String, go:String->Void) {\n%s\n\t}\n}\n' "$1" "$2"
}

# The formatter breaks each of these, so each comes back as it was, and the command fails and names the file.
# The last file of the same call has only bad spacing, and is formatted.
mkdir "${work}/broken" "${work}/broken-before"
source_of OverLines $'\t\treturn <Select\n\t\t\tlabel={label}\n\t\t/>;' >"${work}/broken/OverLines.hx"
source_of Arrow $'\t\treturn <Select onChange={v -> go(v)} />;' >"${work}/broken/Arrow.hx"
source_of Comparison $'\t\treturn <Select disabled={label.length > 9} />;' >"${work}/broken/Comparison.hx"
source_of InCase $'\t\treturn switch label {\n\t\t\tcase "": null;\n\t\t\tcase _: <Select\n\t\t\t\tlabel={label}\n\t\t\t/>;\n\t\t}' >"${work}/broken/InCase.hx"
source_of InParentheses $'\t\treturn (<Select\n\t\t\tlabel={label}\n\t\t/>);' >"${work}/broken/InParentheses.hx"
source_of Fragment $'\t\treturn <><Select label={label}></Select></>;' >"${work}/broken/Fragment.hx"
cp -f "${work}/broken/"*.hx "${work}/broken-before/"
source_of Spacing $'\t\treturn   label;' >"${work}/broken/Spacing.hx"
if bash "${command}" "${work}/broken/"*.hx >"${work}/output.txt" 2>&1; then
  fail "it accepted markup that the formatter breaks"
fi
for file in "${work}/broken-before/"*.hx; do
  name="$(basename "${file}")"
  cmp -s "${file}" "${work}/broken/${name}" || fail "${name} did not come back as it was"
  grep -q "/${name} is as you wrote it" "${work}/output.txt" || fail "no message names ${name}"
done
grep -q "Spacing.hx is as you wrote it" "${work}/output.txt" && fail "it refused Spacing.hx"
source_of Spacing $'\t\treturn label;' | cmp -s - "${work}/broken/Spacing.hx" || fail "Spacing.hx is not formatted"

# The forms that the message names stay as they are, and so does "/>" without a line break after the name or a ">".
mkdir "${work}/safe" "${work}/safe-before"
source_of Closed $'\t\treturn <Select\n\t\t\tlabel={label}\n\t\t\tonChange={v -> go(v)}\n\t\t></Select>;' >"${work}/safe/Closed.hx"
source_of InElement $'\t\treturn <div>\n\t\t\t<Select\n\t\t\t\tlabel={label}\n\t\t\t\tonChange={v -> go(v)}\n\t\t\t/>\n\t\t</div>;' >"${work}/safe/InElement.hx"
source_of NameThenAttribute $'\t\treturn <Select {...Props.of({\n\t\t\tlabel: label\n\t\t})} />;' >"${work}/safe/NameThenAttribute.hx"
source_of OneLine $'\t\treturn <Select label={label} />;' >"${work}/safe/OneLine.hx"
cp -f "${work}/safe/"*.hx "${work}/safe-before/"
bash "${command}" "${work}/safe/"*.hx >"${work}/output.txt" 2>&1 || fail "it refused markup that the formatter keeps"
for file in "${work}/safe-before/"*.hx; do
  cmp -s "${file}" "${work}/safe/$(basename "${file}")" || fail "it changed $(basename "${file}")"
done

# A file that imports a type of one target is formatted, and a broken one still comes back.
mkdir "${work}/targets"
target_source() {
  printf 'package shop;\n\nimport %s;\n\nclass %s {\n\tstatic function view(go:String->Void) {\n\t\treturn%s;\n\t}\n}\n' "$1" "$2" "$3"
}
target_source js.lib.Error Browser '   1' >"${work}/targets/Browser.hx"
target_source php.Global Server '   1' >"${work}/targets/Server.hx"
target_source eval.vm.Context Macro '   1' >"${work}/targets/Macro.hx"
bash "${command}" "${work}/targets/"*.hx >"${work}/output.txt" 2>&1 || fail "it refused a file that imports a type of one target"
target_source js.lib.Error Browser ' 1' | cmp -s - "${work}/targets/Browser.hx" || fail "Browser.hx is not formatted"
target_source php.Global Server ' 1' | cmp -s - "${work}/targets/Server.hx" || fail "Server.hx is not formatted"
target_source eval.vm.Context Macro ' 1' | cmp -s - "${work}/targets/Macro.hx" || fail "Macro.hx is not formatted"
target_source js.lib.Error Browser ' <Select onChange={v -> go(v)} />' >"${work}/targets/Browser.hx"
cp -f "${work}/targets/Browser.hx" "${work}/Browser.before"
if bash "${command}" "${work}/targets/Browser.hx" >"${work}/output.txt" 2>&1; then
  fail "it accepted broken markup in a file that imports a type of one target"
fi
cmp -s "${work}/Browser.before" "${work}/targets/Browser.hx" || fail "Browser.hx did not come back as it was"

# When Haxe gives no list of diagnostics, nothing passes: the file comes back and the command fails.
mkdir "${work}/bin"
printf '#!/bin/sh\necho "no answer"\n' >"${work}/bin/haxe"
chmod +x "${work}/bin/haxe"
source_of Unchecked $'\t\treturn   label;' >"${work}/Unchecked.hx"
cp -f "${work}/Unchecked.hx" "${work}/Unchecked.before"
if PATH="${work}/bin:${PATH}" bash "${command}" "${work}/Unchecked.hx" >"${work}/output.txt" 2>&1; then
  fail "it accepted a file that Haxe did not check"
fi
grep -q "Haxe did not check" "${work}/output.txt" || fail "no message says that Haxe did not check the file"
cmp -s "${work}/Unchecked.before" "${work}/Unchecked.hx" || fail "an unchecked file did not come back as it was"

echo "format-haxe-files test passed"
