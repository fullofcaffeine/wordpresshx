# Licensing

WordPressHx is free software under the GNU General Public License, version 2
or any later version (`GPL-2.0-or-later`). The full text of version 2 is in
[`LICENSE`](../LICENSE). The owner decided this on 2026-12-25;
[ADR-020](../docs/adr/020-licensing-and-generated-output.md) gives the reasons.

The licence covers the work made in this repository: the SDK, the `wphx` CLI,
the PHP compiler, the documentation, the examples, the templates, and the
catalogs made from WordPress and Gutenberg. Text and code that come from others
keep their own notices, in [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).

WordPressHx does not choose the licence of a plugin or theme that you build.
[`GENERATED_OUTPUT.md`](GENERATED_OUTPUT.md) says which parts of the built files
come from you and which from others.

## What still stands before a first public package

No package, release archive or WordPress.org submission is published, and the
licence does not change that. Publishing is a separate decision of the owner.
Open today:

- **Contributor rights.** Only the owner can confirm that nobody else holds
  rights in the work, such as an employer.
- **Notices in the packages.** No packed artifact has been checked for its
  licence texts and notices. The npm package of the CLI would hold no `LICENSE`
  file, and a plugin ZIP holds no licence text and no notice for the parts of
  Haxe's library in it (`wordpresshx-sdk-101`).
- **Generated files.** The parts of the SDK and of Haxe that reach a built
  plugin, theme or REST client package are not all listed with their licences,
  and there is no exception for the SDK's parts
  ([`GENERATED_OUTPUT.md`](GENERATED_OUTPUT.md)).
- **Differences upstream.** `tink_hxx`, `tink_anon` and Lix name one licence in
  their metadata and have the text of another; `tink_parse`, `tink_core`,
  `html-entities` and `helder.set` come without a licence text. The build uses
  them, and this repository does not contain them. Settle this before a package
  contains one of them.
- **Review.** The last independent review (2026-07-27) left contributor rights,
  generated files, the upstream differences and the treatment of the catalogs
  open. It was a technical review by an AI model, not legal advice. No lawyer
  has reviewed the licensing.

`wordpresshx-sdk-002` tracks this work.

## Files here

- `components.json`: the main tools and sources, where each one's licence was
  read, and the open findings.
- `inventory/build-inputs.json` and `sbom/build-inputs.spdx.json`: every
  component that the lock files name, generated. They describe what the build
  uses, not what a package contains.
- `evidence/`: exact copies of licence texts, and
  `component-license-evidence.json` for components whose lock entry names no
  licence.

After a change of a lock file or a dependency:

```bash
python3 scripts/licenses/generate-build-input-inventory.py --write
python3 scripts/licenses/test-license-policy.py
```

CI runs the second command on every pull request. It fails when the inventory
or `components.json` does not match the lock files. A pass does not mean that a
package may be published.
