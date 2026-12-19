# Notes for Claude

- See README.md. Everything goes through `./sfos`; patches live only in `services/<svc>/patches/`
  (`git format-patch` output), never as edits committed inside `work/` alone.
- Upstream repositories are submodules in `upstream/` (URLs: the owner's forks), pinned at
  `UPSTREAM_REF`; `work/<svc>` is cloned from them. Pull requests go from the fork (`origin` in
  `work/<svc>`) to `upstream`. Never push to a fork or open a pull request without asking.
- After editing in `work/<svc>`, commit there and run `./sfos export <svc>` before committing here.
- `./sfos deploy` / `restore` change the phone's system packages: ask before running them.
- Commit before building: `./sfos build` only builds committed state and saves every build in
  `artifacts/<svc>/<time>-<commit>/`. Never delete saved builds; they are how we go back
  (`./sfos deploy <svc> <id>`, see `./sfos builds <svc>`).
- If a commit doesn't build, amend the fix into that commit (in `work/<svc>`, export, then
  `git commit --amend` here) instead of adding a fix-up commit.
- Phone Bluetooth state can survive a package downgrade: after deploying a different BlueZ build,
  reboot the phone before judging whether audio works.
- Branches: one `sfos/<version>` per Sailfish OS release (patches rebased on what it ships);
  `main` always points at the same commit as the newest `sfos/<version>`. Commit for the newest
  release on its `sfos/` branch and fast-forward `main` to it; push both together. Feature branches
  stay local unless the owner asks to publish them.
