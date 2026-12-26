# Accessibility checklist for a person

**Nobody has run this checklist yet.** The table at the end has no entry until
a person has done the steps. The browser lanes cannot do them, and a green
lane says nothing about them.

[What the lanes check](testing-strategy.md#accessibility) is only what a
program can see: names, roles, contrast of plain text, the Tab order and that
the focus shows. The steps below ask whether a person can do the work.

## Set up

Build a plugin with an admin page, such as the one in
[Admin pages](../packages/cli/README.md#admin-pages), and the Recipe Cards
example (`examples/first-vertical`), which has a settings page and three blocks.
Start the site with `wphx dev`, or install the ZIPs in WordPress 7.0. Judge the
plugin's own part of each screen, not WordPress's menu and toolbar.

## 1. Screen reader

Use NVDA with Firefox or Chrome on Windows, or VoiceOver with Safari on macOS.
Do not look at the screen.

- [ ] Admin page: move by headings to the page's title, then through the
  table. Each cell is read with its row and column header.
- [ ] Each form control says what it is for and which row it belongs to.
- [ ] Send a form that succeeds. The message is read without a search for it.
  It has the role `status`; not every screen reader announces a message that is
  there when a page loads, so write down what yours does.
- [ ] Send a form that fails. The error is read, and says what to correct.
- [ ] Settings page: change a field and save. Write down whether "Settings
  saved." is read. WordPress prints that notice without a role on every
  settings page.
- [ ] Block editor: write a recipe, and set its cooking time and its switch in
  the Recipe details panel. In a post, insert a Recipe card and choose the recipe.
  Correct its cooking time there and save: the new time is read without a search
  for it.
  Each control is named, and you know the new value.
- [ ] Public page: the card's headings and texts make sense in the order in
  which they are read.

## 2. Zoom to 200 percent

Set the browser's zoom to 200 percent in a window 1280 pixels wide.

- [ ] No text or control is cut off or covered on the admin page, the settings
  page, the block's edit view and the public page.
- [ ] Only a wide table scrolls sideways.
- [ ] After Tab, the control with the focus is in view, and its focus mark is
  clear.

## 3. Reduced motion

Turn on "Reduce motion" (macOS) or turn off "Animation effects" (Windows).

- [ ] Nothing that the plugin or the theme adds moves, slides or fades.
- [ ] Every state change that had an animation can still be seen.

## 4. High contrast

Turn on a contrast theme (Windows) or "Increase contrast" (macOS).

- [ ] All text can be read, and every button and field has a visible border.
- [ ] The focus mark can be seen on every control.
- [ ] Nothing is said by color alone: an error notice also says so in words.

## Record

File each problem in Beads. Add a row only for a check that a person did.

| Date | Person | Commit | Browser and screen reader | Parts done | Problems filed |
| --- | --- | --- | --- | --- | --- |
