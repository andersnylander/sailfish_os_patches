# Sailfish OS system service patches

Patched builds of Sailfish OS system packages (mce, connman, ofono, lipstick, …), built in a
container on this machine and installed on my phone over SSH.

Each patched service is a **patch series on top of the upstream tag** that matches the package
version on the phone. The upstream source is cloned into `work/` when needed and is not stored here.

```
sfos                          the tool: ./sfos help
device.env.example            phone and target settings, copied to device.env (gitignored)
services/<svc>/service.conf   upstream URL, tag, packages, systemd units
services/<svc>/patches/       git format-patch series, applied in order
work/<svc>/                   upstream checkout, branch "patched" = tag + patches (gitignored)
work/<svc>/RPMS/              built packages (gitignored)
```

## How it works

Most of Sailfish OS's middleware (mce, dsme, connman, ofono, sensorfw, lipstick, …) is open source on
[github.com/sailfishos](https://github.com/sailfishos). Each repo has an `rpm/*.spec` and is tagged
with the package version, so the stock package can be rebuilt from the tag that matches the phone.

- **Build:** Jolla's official SDK (`sfdk`) needs Docker or VirtualBox and does not support podman.
  This repo uses the community
  [sailfishos-open/docker-sailfishos-builder](https://github.com/sailfishos-open/docker-sailfishos-builder)
  images, which are podman-first. They run the target architecture under QEMU (the
  `qemu-user-static` binfmt handlers already on this host), so builds are correct but slow. Each
  build runs in a fresh container that installs the spec's build dependencies.
- **Versioning:** the builder sets the RPM version from `git describe`, for example
  `1.122.7+1+g1a2b3c4` for one patch on tag 1.122.7. The release gets a UTC timestamp. This
  makes a patched build newer than the stock package, and sets the vendor to `sfos-patches` so
  `./sfos status` shows which packages are patched.
- **Deploy:** copies only the RPMs named in `PACKAGES` to the phone, then runs
  `rpm -Uvh --force` as root and restarts the listed systemd units.
- **OS updates:** an update with a newer package version replaces the patched build. After an
  update, bump `UPSTREAM_REF`, run `./sfos checkout` (fix any patch that no longer applies), then
  build and deploy again. Before updating the OS, consider `./sfos restore` so the updater sees
  stock packages.

## One-time setup

1. **Phone:** Settings → Developer tools → enable *Developer mode* and *Remote connection*, and set
   a password. Then copy your key over: `ssh-copy-id defaultuser@<phone-ip>`.
2. **Optional, root over SSH without a password prompt:** on the phone, run
   `devel-su` and then `mkdir -p /root/.ssh && cat /home/defaultuser/.ssh/authorized_keys >> /root/.ssh/authorized_keys`,
   and set `PHONE_ROOT=root` in `device.env`. Otherwise each deploy asks for the developer password.
3. **Host:** `cp device.env.example device.env`, set `PHONE_HOST`, then run `./sfos doctor`.
   Set `SFOS_VERSION` to the phone's version. Builder images are only published for some releases
   (4.6.0.13, 5.0.0.68, 5.1.0.11, 5.2.0.15; i486 only up to 5.1.0.11). If yours isn't one of them,
   set `BUILDER_VERSION` to the nearest one at or below it in the same 5.x series. `sfos` then points
   the image's Jolla repositories at `SFOS_VERSION`, so the build uses the phone's exact libraries.
4. **Pin each service to the phone's version.** Upstream `master` and recent tags often need
   newer headers than your release has. `./sfos new` reads the installed version from the phone.

## Workflow

```sh
./sfos new mce mce             # service "mce" from package "mce": looks up the installed version
                               # on the phone, finds the tag on github.com/sailfishos/mce
$EDITOR services/mce/service.conf   # check PACKAGES / SYSTEM_UNITS / USER_UNITS
./sfos checkout mce            # work/mce = tag + patches
# edit in work/mce, then commit (one commit per logical patch)
git -C work/mce commit -am "Describe the change"
./sfos export mce              # commits -> services/mce/patches/*.patch; commit those to this repo
./sfos build mce               # -> work/mce/RPMS
./sfos deploy mce              # install on the phone, restart mce.service
journalctl -u mce              # on the phone: check it came up
./sfos restore mce             # back to stock from Jolla's repos
```

`./sfos shell <svc>` opens a shell in the builder for debugging a failing build; run `buildrpm` in it.
User-session services (lipstick, for example) go in `USER_UNITS`. Restarting lipstick restarts
the UI.

## Safety

- Keep a way back in. If a broken mce, dsme or lipstick stops the phone from booting into the UI,
  SSH over USB usually still works. Then run `./sfos restore <svc>`. Recovery mode (see your
  device's docs) is the last resort.
- Only the packages listed in `PACKAGES` are installed. Built `-devel`, `-tests` and debug
  packages stay on the host.

## QML/UI tweaks: use Patchmanager instead

For changes to QML, JavaScript or config files (not compiled code), use
[Patchmanager](https://github.com/sailfishos-patches/patchmanager) instead of rebuilding packages.
It applies unified diffs to `/usr/share/...` at runtime and can unapply them before OS updates.
Its patches are a folder with `unified_diff.patch` and `patch.json`, distributed through
[the web catalog](https://coderus.openrepos.net/pm2). This repo covers compiled services only.
