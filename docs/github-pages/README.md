# GitHub Pages root page

[`index.html`](index.html) is the root page of
<https://lampeb.github.io/PonderIn/>. GitHub Pages serves the `gh-pages`
branch, which is outside the PR flow: this folder keeps the reviewed source.

- The nightly workflow [`test-dashboard-nightly.yml`](../../.github/workflows/test-dashboard-nightly.yml)
  only writes the `tests/` folder of `gh-pages`; it never touches this page.
- The old design proposal pages (`identity.html`, `warm-voice.html`) stay on
  `gh-pages`, reachable by URL, but this page no longer links to them.
- To publish a change merged on `main`, copy the file to the root of
  `gh-pages`. The commands stop at the first error, so an empty or missing
  page is never committed:

```sh
git fetch origin +refs/heads/main:refs/remotes/origin/main +refs/heads/gh-pages:refs/remotes/origin/gh-pages &&
git worktree add --detach ../ponderin-pages origin/gh-pages &&
git show origin/main:docs/github-pages/index.html > ../ponderin-pages/index.html.new &&
test -s ../ponderin-pages/index.html.new &&
mv ../ponderin-pages/index.html.new ../ponderin-pages/index.html &&
git -C ../ponderin-pages commit -am "Pages: root page from main" &&
git -C ../ponderin-pages push origin HEAD:gh-pages &&
git worktree remove ../ponderin-pages
```
