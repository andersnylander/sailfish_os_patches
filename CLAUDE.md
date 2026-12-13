# Notes for Claude

- See README.md. Everything goes through `./sfos`; patches live only in `services/<svc>/patches/`
  (`git format-patch` output), never as edits committed inside `work/` alone.
- After editing in `work/<svc>`, commit there and run `./sfos export <svc>` before committing here.
- `./sfos deploy` / `restore` change the phone's system packages: ask before running them.
