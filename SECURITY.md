# Security Policy

## Supported versions

There are no published or supported versions of `wordpress-hx-sdk` yet. The repository is pre-release (milestone M1): the README's status note says what is runtime-tested, and nothing is released. No generated authentication, authorization, HTML, SQL, install/update, or package path is approved for production use.

ADR-021 now defines the future finite window, but no release has earned it. A supported-version table, exact manifest, tested private intake, primary and backup access, final-artifact patch/rollback rehearsal, and active maintainer capacity must all exist before stable.

## Reporting a vulnerability

Do not include exploit details, secrets, personal data, or a working proof of concept in a public issue.

GitHub private vulnerability reporting is currently disabled (verified 2026-07-17). Do not send exploit details through a public issue, discussion, pull request, commit, log, or Bead. Contact Marcelo Serpa without sensitive details and request a secure channel; if no authenticated private channel is available, retain the details until one is established.

No dedicated security address has been established. Enabling and testing private reporting, assigning a qualified backup with access, and rehearsing intake are a stable-release blocker. This document does not invent an unmonitored address or imply that a public contact is a secure disclosure channel.

No numeric response-time or resolution SLA is promised. Preview reports are triaged best effort. Only a future active stable term carries a patch/backport commitment, and any timeline must be stated in the private case/advisory according to its actual scope rather than pre-promised here.

## Triage and patch flow

The coordinator records the affected exact SDK/profile/provider/toolchain/artifact tuple and assigns release-blocking severity when the report plausibly enables authorization bypass, code execution, secret exposure, unsafe output, arbitrary overwrite/deletion, dependency compromise, or a false production claim. Sensitive evidence stays outside public task records.

A stable security fix is a new immutable patch version. It is built from the affected line, reruns every invalidated source/compiler/generated/native/package/rollback gate, verifies downloaded replacement bytes, and publishes an advisory with affected/fixed hashes and mitigation. Tags, package versions, receipts, and ZIP bytes are never overwritten. Backports are limited to active stable terms; previews and ended terms have no fix promise.

Every active stable line requires dependency/advisory review at least once per 30 consecutive days and before release. If that capacity or channel cannot be maintained, no new stable version is authorized.

## Leak prevention

Every clone must install the tracked hooks with `bash scripts/hooks/install.sh`. Commits are guarded by exact Haxe formatting, machine-local path rejection, whitespace checks, and staged Gitleaks scanning. Pushes scan all reachable Git history, and public CI repeats the full-history checks with a checksum-pinned Gitleaks binary and commit-pinned actions.

Beads records live in decoded Dolt state as well as the passive JSONL export. Publish them only through `bash scripts/beads/push-safe.sh`, which scans every current record, and every issue-history revision that it has not scanned before, and then invokes the Dolt push. Never put real credentials, exploit material, or sensitive personal data into a canary or allowlist.

A useful private report includes:

- affected commit, package, profile, and generated artifact hash;
- trust boundary and expected versus observed behavior;
- minimal reproduction in a clean environment;
- impact and preconditions;
- suggested mitigation, if known;
- whether details have been shared elsewhere.

## Security scope

Security review covers both maintained source and generated artifacts, including:

- REST, admin, block, template, and browser inputs;
- nonces, capabilities, authentication, and authorization;
- validation, sanitization, escaping, trusted HTML, JSON, CSS, and URL contexts;
- file paths, manifests, staging, cleanup, archives, and update/install flows;
- PHP/JavaScript interop and unsafe target segments;
- Haxelib, npm, Composer, compiler, action, image, and toolchain provenance;
- source maps, logs, secrets, and production diagnostics.

### What the tests show today

Each row names a check that sends the hostile case to generated code in WordPress 7.0, unless it says otherwise. The table names the main cases, not every one.

| Boundary | Hostile cases with a test | Test |
| --- | --- | --- |
| REST routes | Visitor, subscriber, cookies without a nonce, forged nonce, `_method` override; malformed, mistyped, missing and unknown fields | `scripts/scaffold/test-plugin-rest.py` |
| Settings pages | Forged nonce, a subscriber's request; arrays for text, markup in a value; a text of a million characters, options the page does not declare | `scripts/scaffold/test-plugin-settings.py`, `scripts/examples/test-first-vertical.py` |
| Admin notices | Missing capability, markup in a value | `scripts/scaffold/test-plugin-settings.py` |
| Admin pages with forms (`AdminPage.of`) | Missing nonce, another user's nonce, a user without the capability who has a right nonce, a visitor; mistyped, missing and out-of-range values, a link with a right nonce; for a `PostOf` field, a post that the user may not edit, of another type, in the trash, deleted or missing, which all get one answer; an action whose own capability the user lacks; markup in a title and in the result notice. Twelve of these attacks also run against a copy without the check that stops them, where they succeed: for a post that the form must not name, the function of the action runs with it (what it then writes with `Posts.update` is checked again, below), and for a deleted post the request ends in a PHP error instead of the refusal. A record that a form sends as an `Int` has no such check: that is the plugin's own | `scripts/scaffold/test-plugin-admin-page.py` |
| Post meta | Visitor, subscriber and other authors; mistyped and out-of-range values; markup, control characters and serialized PHP as text, stored and then shown to an administrator; a million characters, cut by the field's sanitize method | `scripts/scaffold/test-plugin-content.py` |
| Writes of posts from plugin code (`Posts.create`, `update`, `trash`, `restore`, `deletePermanently`) | A contributor changing, publishing, trashing and deleting a task, and a subscriber and a visitor changing and creating one; an administrator without the capabilities that the post type or the taxonomy names; a term and a field that the user may not write, where nothing else is written either; a post of another type and one in the trash, given by ID; a term that does not exist; a contributor setting a date or another author, restoring another's post, or naming a parent or an image that they may not read; a text that is no date, an author who may not write, a parent below the post, a file that is no image; quotes, backslashes and serialized PHP as text; a script, an iframe and an event attribute from a user without `unfiltered_html` and from code without a user. The refused writes also run against copies of the plugin without the check that stops them, where each goes through or is left half done. The functions whose names end in `WithoutPermissionCheck` ask no permission: who may reach them is the plugin's own check | `scripts/scaffold/test-plugin-content.py`, with `plugin-content-fields.py` |
| Server HXX and block attributes | Markup in text, attributes and URLs; mistyped attributes, also through the editor's preview route as an author | `scripts/scaffold/test-plugin-markup-wordpress.sh`, `scripts/scaffold/test-plugin-blocks-wordpress.sh`, `scripts/examples/test-first-vertical.py` |
| Theme templates | Markup in titles and searches, unsafe URLs | `scripts/scaffold/test-theme.py` |
| Plugin files requested by URL | Every PHP file of the Recipe Cards ZIP answers an empty page; on PHP 7.4 the PHP log also stays empty | `scripts/examples/test-first-vertical.py` |
| Theme files requested by URL | Every PHP file that `wphx` generates for two themes answers an empty page, with no PHP message (PHP 8.4). A hand-written template (`Templates.external`) is copied as it is and needs its own `ABSPATH` line | `scripts/scaffold/test-theme.py` |
| npm packages in a build (outside WordPress) | Code of a package that would run while `wphx build` bundles it, although it may run only in the browser: a loader in an import (`!!./loader.js!./file`), also in a `.tsx` file of the project; code in a comment that webpack reads (`/* webpackMode: ... */`), with two ways out of webpack's sandbox; a PostCSS configuration beside a file that the import reaches outside the project's `node_modules`. Each would write a file, and the test checks that none is there. npm itself runs the install scripts of a package before `wphx` sees it, unless you use `--ignore-scripts` | `scripts/scaffold/test-npm-packages.py` |
| ZIP and `wphx` file writes | Files that `wphx` does not own, symbolic links, files changed by hand (outside WordPress) | `scripts/scaffold/test-plugin-rest.py`, `scripts/ownership/test-production.py` |

The generated adapters check types, not lengths: a plugin that must limit a text's length does so in its own callback, as Recipe Cards does for its footer.

CI scans the full Git history for secrets, and the ZIPs of the three example plugins and the Quiet Press theme as `wphx build` writes them (`scripts/security/scan-built-zips.py`). It does not scan the ZIPs of the other test projects, and `wphx build` does not scan a project's own ZIP: [what a ZIP takes from a project](packages/cli/README.md#what-a-zip-takes-from-your-project) says where a secret could come from. CI also checks dependencies against known advisories:

- npm: `scripts/ci/check-advisories.py` runs `npm audit` on every committed `package-lock.json` and fails on a high or critical advisory that [the reviewed list](docs/security/wp70-build-tool-advisories.md) does not accept for that lock file and package. A pull request audits the lock files it changes, or all of them when it changes that list or the script; a run on `main` audits all of them. There is no scheduled run, so a new advisory goes unnoticed while `main` is quiet.
- Composer: `scripts/php-quality/install.sh`, which CI runs on `main` and in every pull request that changes a lock file, runs `composer audit` on the one lock file, `tooling/php-quality/composer.lock`, and fails when it reports a vulnerable or abandoned package.

Moderate and low npm advisories do not fail CI. CI does not scan Haxe libraries for known vulnerabilities.

A high or critical advisory blocks a release when the affected code ships, or when `wphx build` or `wphx dev` loads it. Any other one may stay with a written reason and a review date. [No accepted advisory blocks a release today](docs/security/wp70-build-tool-advisories.md#does-an-advisory-block-a-release).

The container images (WordPress, PHP, Node, MariaDB, MySQL and Playwright) are pinned by digest and are not scanned for known vulnerabilities. They serve development and tests: CI uses them, and `wphx dev` runs WordPress and MariaDB from them on your machine. No package, plugin or theme contains one.

A change to one of these boundaries, to `compiler/`, to the private PHP runtime, or to a pinned dependency, action or image gets a security review separate from its implementation. [ADR-019](docs/adr/019-security-and-unsafe-boundary-governance.md) says which code is blocked, what a release needs and what else triggers a review. There is no list of unsafe code with owners and expiry dates.

Any reproducible overwrite/deletion of user-owned data, profile-boundary leak, authorization bypass, code execution, or unescaped user-controlled output is treated as release-blocking until triaged. Typed wrappers do not reduce the requirement to prove native WordPress/browser behavior.
