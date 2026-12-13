# GitHub Pages root page

[`index.html`](index.html) is the root page of
<https://lampeb.github.io/PonderIn/>. GitHub Pages serves the `gh-pages`
branch, which is outside the PR flow: this folder keeps the reviewed source.

- The nightly workflow [`test-dashboard-nightly.yml`](../../.github/workflows/test-dashboard-nightly.yml)
  only writes the `tests/` folder of `gh-pages`; it never touches this page.
- To publish a change merged on `main`, copy the file to the root of
  `gh-pages`:

```sh
git fetch origin main gh-pages
git worktree add ../ponderin-pages origin/gh-pages
git -C ../ponderin-pages show origin/main:docs/github-pages/index.html > ../ponderin-pages/index.html
git -C ../ponderin-pages commit -am "Pages: root page from main"
git -C ../ponderin-pages push origin HEAD:gh-pages
git worktree remove ../ponderin-pages
```
