# Sailfish OS system package patches

Patched builds of Sailfish OS system packages, and a small tool (`sfos`) that
builds them on a Linux PC and installs them on a phone over SSH.

The main content right now is a **BlueZ fix for car head units that show no
track info and can't pause** when a media player is already running as the
phone connects. The same build also adds **album art for cars**
([Album art](#album-art-cover-art)).

This is a personal project, not affiliated with Jolla or Tesla. It has been
tested on one phone in one car, a 2019 Tesla Model 3 (details
[below](#tested-on)). The fix replaces a
system package on your phone: read [Risks and undoing it](#risks-and-undoing-it)
before you install it.

### Branches

Each Sailfish OS release has its own branch, `sfos/<version>`, with patches
rebased on the package versions that release ships:

| Branch | Sailfish OS | BlueZ |
|---|---|---|
| `sfos/5.2.0.23` | 5.2.0.23 | 5.88+git2 |
| `sfos/5.2.0.22` | 5.2.0.22 | 5.87+git3 |

`main` is always the same commit as the branch for the newest release. Use
the branch matching your phone (`/etc/sailfish-release`); this README
describes the newest one.

## The BlueZ AVRCP fix

### Symptom

When the phone connects to the car while a media player is running (or
has run since Bluetooth started), the car:

- shows no title, artist or progress,
- shows playback as paused,
- sends only "play" from its play/pause button, so pause doesn't work.

Next and previous still work. The known workaround is to close the player,
let the car connect, then start the player.

### Cause

Right after connecting, the car asks the phone which media player is
"addressed" (active), then selects that same player with `SetAddressedPlayer`.
BlueZ 5.87 (Sailfish OS 5.2.0.22) and 5.88 (5.2.0.23) treat this as a player
change even though nothing changed: they send `ADDRESSED_PLAYER_CHANGED` and
cancels all of the car's pending notifications with the error "Addressed
Player Changed". The car then re-registers only `ADDRESSED_PLAYER_CHANGED`,
never playback status or track changes again, so it never learns what is
playing.

From a btmon capture with patch 0001 applied but not 0002:

```
> RegisterNotification ADDRESSED_PLAYER_CHANGED   < Interim PlayerID 3
> SetAddressedPlayer PlayerID 3                   < Accepted Success
< Changed ADDRESSED_PLAYER_CHANGED PlayerID 3
< Rejected RegisterNotification: Addressed Player Changed   (x5, all pending events)
> RegisterNotification ADDRESSED_PLAYER_CHANGED   < Interim PlayerID 3
  ... the car never registers PLAYBACK_STATUS_CHANGED or TRACK_CHANGED again
```

With no player registered at connect, BlueZ rejects `SetAddressedPlayer`
(no such player), the notifications survive, and everything works. That is
why the workaround works.

### The patches

In [`services/bluez/patches/`](services/bluez/patches/), applied on top of
Jolla's `sailfish/5.88+git2` tag of
[sailfishos/bluez5](https://github.com/sailfishos/bluez5):

| Patch | Origin | What it does |
|---|---|---|
| `0001-avrcp-Fix-byte-order-of-ADDRESSED_PLAYER_CHANGED-…` | Upstream, by Simon Mikuda, from the "AVRCP browsing fixes" series ([bluez/bluez#2871](https://github.com/bluez/bluez/pull/2871)), unchanged. Not merged upstream as of December 2026. | The `ADDRESSED_PLAYER_CHANGED` response sent the player id in host byte order (player 19 became 4864). |
| `0002-avrcp-Don-t-notify-a-change-when-the-addressed-playe…` | Local to this repo. Not sent upstream yet. | `SetAddressedPlayer` for the player that is already addressed is accepted without the change notification and without cancelling the pending notifications. |

**Patch 0002 is the one that fixed the car.** With only 0001 the player id was
correct but the car still lost its notifications. 0001 is kept because it is a
real bug that matters when a controller switches to a *different* player.
Selecting a different player still behaves as before.

### Known limitations

- Tested in one car (Tesla Model 3) with one player app. Other head units may behave
  differently; some may even rely on the old behaviour (unlikely, but
  untested).
- BlueZ 5.88 does not implement `SetBrowsedPlayer` in the target role, so cars
  still get "Invalid Command" for browsing. These patches don't change that.
- No album art without patches 0003 and 0004 (see [Album art](#album-art-cover-art)).
- A Sailfish OS update that ships a newer BlueZ replaces this build, and the
  bug comes back until the patches are rebuilt on the new version.

## Album art (cover art)

Patches 0003 and 0004 let cars (and other AVRCP controllers) fetch the album
art of the playing track. Stock BlueZ 5.88 doesn't support this in the phone's
role: its AVRCP target record advertises features 0x0009, without the cover
art bit.

| Patch | Origin | What it does |
|---|---|---|
| `0003-Add-cover-art-support.patch` | Upstream proposal by Jan-Michael Brummer ([bluez/bluez#2644](https://github.com/bluez/bluez/pull/2644), October 2026), unchanged. Not merged upstream as of December 2026. | Adds a BIP "Cover Art" server to obexd, advertises it in the AVRCP target record, and sends an image handle with the track info. |
| `0004-obexd-Fix-pixel-attribute-format-in-cover-art-image-.patch` | Local to this repo. | The image properties gave the size as `700x700`; BIP writes `700*700`. BlueZ's own BIP client rejected the `x` form (and BlueZ 5.88's client crashed on it). |

How it works: the image handle is derived from the player's MPRIS
`mpris:artUrl`, and obexd serves that file when the car asks for the handle.
So it only works with players that:

- set `mpris:artUrl` to a **`file://` URL** (other URLs are ignored), and
- point it at a **JPEG of at most 1 MB**. The file is sent as it is, without
  conversion or scaling, and always announced as JPEG.

obexd (`obex.service`, a user service) must be running; it serves the images.

To build only the car fix without album art, delete patches 0003 and 0004
and commit that before building (`./sfos build` only builds committed state).

**After deploying this build, reboot the phone.** In testing, restarting
bluetoothd while obexd was not running left the phone without its A2DP audio
source record (no Bluetooth audio at all) until a reboot. Deploying the same
build followed by a reboot worked.

Tested:

- With this PC (BlueZ 5.88, Fedora's obexd as the BIP client): the track info
  carried the image handle, the image properties were `JPEG`, `700*700`,
  `167918` bytes, and the downloaded image was byte-identical to the player's
  cover file.
- In the car (Tesla Model 3): album art shows. The car doesn't request it for
  every track; that looks like the car's own choice, as the phone offers a
  handle each time.
- Bluetooth audio (A2DP) with this build after a reboot.

## Requirements

**PC** (the build runs here, not on the phone):

- Linux on x86_64 with `podman`, `git`, `ssh`/`scp` and `rpm`.
- QEMU user-mode emulation for aarch64 registered with binfmt (Fedora:
  `qemu-user-static`; check that `/proc/sys/fs/binfmt_misc/qemu-aarch64`
  exists). The build runs an aarch64 container under emulation.
- About 1 GB of free disk space (the builder image is about 730 MB).

Docker may work instead of podman but hasn't been tried. Jolla's official SDK
is not used.

**Phone:**

- Sailfish OS with *Developer mode* on (Settings → Developer tools), a
  developer password set, and *Remote connection* (SSH) enabled.
- Your PC's SSH key installed: `ssh-copy-id defaultuser@<phone-ip>`.
- The patches are for BlueZ `5.88+git2`. Check what your phone has:
  `ssh defaultuser@<phone-ip> rpm -q bluez5`. If it isn't
  `bluez5-5.88+git2-…`, see [Other BlueZ versions](#other-bluez-versions).

## Installing the fix

1. Clone this repository and enter it. You don't need `--recurse-submodules`:
   `./sfos checkout` fetches the one upstream repository it needs.

2. Create the settings file and edit it:

   ```sh
   cp device.env.example device.env
   ```

   - `PHONE_HOST`: the phone's IP address (Wi-Fi, or `192.168.2.15` over USB
     in developer mode).
   - `SFOS_ARCH` / `SFOS_VERSION`: your phone's architecture and Sailfish OS
     version (`uname -m` and `/etc/sailfish-release` on the phone).
   - `BUILDER_VERSION`: only if no builder image exists for your exact
     version. Images are published for 4.6.0.13, 5.0.0.68, 5.1.0.11 and
     5.2.0.15. For 5.2.0.23, set `BUILDER_VERSION=5.2.0.15`: the image's
     package repositories are then switched to 5.2.0.23, so the build uses the
     same libraries as your phone.

3. Check the setup:

   ```sh
   ./sfos doctor
   ```

   It checks podman, emulation and SSH access, and compares the phone's
   version and architecture with `device.env`.

4. Build:

   ```sh
   ./sfos build bluez
   ```

   This fetches Jolla's BlueZ source (the `upstream/sailfishos-bluez5`
   submodule, pinned at `sailfish/5.88+git2`), applies the patches, and builds the packages in a container. The first run downloads
   the builder image. The BlueZ build took about 10 minutes on the author's
   laptop. The build is saved in `artifacts/bluez/<date>-<time>-<commit>/`
   (packages, `build.log`, and `build.info` describing what went into it).
   `./sfos build` only builds committed state, so commit any local change first.

5. Install on the phone. Run this **in a normal terminal**: it asks for the
   developer password (through `devel-su`), which needs an interactive
   terminal.

   ```sh
   ./sfos deploy bluez
   ```

   This copies `bluez5`, `bluez5-obexd`, `bluez5-tools` and
   `bluez5-tools-hciattach` to the phone, installs them as root and restarts
   `bluetooth.service`. Connected Bluetooth devices disconnect briefly.
   The other built packages (libs, tests, debug info) are not installed.
   **Then reboot the phone** (see [Album art](#album-art-cover-art) for why).

6. Check it:

   ```sh
   ./sfos status
   ```

   The phone should report `bluez5-5.88+git2+4+g…` with vendor
   `sfos-patches`. Then test in the car: start a player, let the car connect,
   and check that track info shows, pause works and album art appears.

## Risks and undoing it

- You are replacing the phone's Bluetooth stack with a build made in a
  community container image. If it misbehaves, Bluetooth may stop working.
  SSH over Wi-Fi or USB is not affected, so you can still undo it.
- To go back to Jolla's packages:

  ```sh
  ./sfos restore bluez
  ```

  This downloads the stock packages from the phone's configured Jolla
  repositories and reinstalls them over the patched ones. **This command has
  not been tested yet.** If it fails, do the same by hand on the phone:

  ```sh
  devel-su
  mkdir -p /tmp/stock && cd /tmp/stock
  pkcon download . bluez5 bluez5-obexd bluez5-tools bluez5-tools-hciattach
  rpm -Uvh --oldpackage --force *.rpm
  systemctl restart bluetooth
  ```

- The patched packages have a higher version than Jolla's, so the phone keeps
  them until an OS update brings a newer BlueZ version.

## Other BlueZ versions

If your phone has a different BlueZ version, rebuild on that version:

1. Find the matching tag in
   [sailfishos/bluez5](https://github.com/sailfishos/bluez5/tags) (Jolla tags
   its releases `sailfish/<version>`).
2. Set `UPSTREAM_REF` in `services/bluez/service.conf` to it, check out the
   same tag in the `upstream/sailfishos-bluez5` submodule and `git add` it, then
   run `./sfos checkout bluez`. It stops if a patch no longer applies; resolve it
   in `work/bluez` with `git am --continue`, then run `./sfos export bluez`.
3. If that BlueZ already includes upstream patch 0001, delete it from
   `services/bluez/patches/`.
4. Build and deploy as above.

Tested: 5.87+git3 on Sailfish OS 5.2.0.22, and 5.88+git2 on 5.2.0.23 (the
patches applied unchanged).

## Tested on

| | |
|---|---|
| Phone | Jolla Phone (jp2601, aarch64) |
| OS | Sailfish OS 5.2.0.23 (Finlayson), kernel 6.12.38-4k; earlier 5.2.0.22 |
| BlueZ | `bluez5` 5.88+git2 (Jolla release 1.18.1) + patches 0001–0004. Earlier on 5.2.0.22: 5.87+git3 (Jolla 1.17.1) with 0001–0002 (car fix, tested alone first), then 0001–0004 |
| Bluetooth bridge | `bluebinder` 1.0.20 |
| MPRIS | `amber-mpris` 1.2.10; players are forwarded to BlueZ by `mpris-proxy` (user service from `bluez5`) |
| Car | Tesla Model 3 (2019), car software up to date as of 13 December 2026. Its Bluetooth module is made by LG Innotek. It is an AVRCP controller that sends `SetAddressedPlayer` right after connecting. |
| Album art | Tested with this PC as the controller (BlueZ 5.88) and in the car; see [Album art](#album-art-cover-art). |
| Player app | One native MPRIS player app that provides `file://` JPEG cover art. Before the fix, Jolla Media and an Android app (through App Support) showed the same bug; they have not been re-tested with the fix. |
| Build host | Fedora-based Linux 45, x86_64, podman 6.2.1, qemu-user-static 11.1.3 |
| Builder image | `ghcr.io/sailfishos-open/docker-sailfishos-builder-aarch64:5.2.0.15` (`sha256:3238a843…`), repositories switched to 5.2.0.23 |

The test was a short drive with the player already running when the car
connected: track info showed, the play/pause state followed the phone, and
pause from the car worked. After the update to Sailfish OS 5.2.0.23, the
rebased build was confirmed working again on 19 December 2026.

## The `sfos` tool

`sfos` keeps each patched package as a patch series on top of the upstream
tag that matches the phone, builds it in a container and installs it.

```
sfos                          the tool: ./sfos help
device.env.example            phone and target settings, copied to device.env (gitignored)
services/<svc>/service.conf   upstream URL, tag, packages to install, systemd units to restart
services/<svc>/patches/       git format-patch series, applied in order
upstream/<owner>-<repo>/      submodule: the upstream repository (a fork of it), pinned at the tag
work/<svc>/                   checkout for editing and building: branch "patched" = tag + patches (gitignored)
work/<svc>/RPMS/              output of the last build (gitignored)
artifacts/<svc>/<id>/         every successful build, id = <date>-<time>-<commit> (gitignored)
tools/                        btmon capture, MPRIS and volume probes used to debug on the phone
```

| Command | What it does |
|---|---|
| `doctor` | Checks host tools, emulation, builder image and phone access. |
| `new <svc> <pkg> [url] [ref]` | Adds a package and its upstream submodule (`NO_SUBMODULE=1` to skip). The ref defaults to the version installed on the phone; the URL to `github.com/sailfishos/<pkg>`. |
| `checkout <svc>` | Clones the upstream submodule into `work/<svc>` at the ref and applies the patches as commits. |
| `export <svc>` | Writes the commits in `work/<svc>` back to `services/<svc>/patches/`. |
| `build <svc>` | Builds the committed state in the builder container and saves the build in `artifacts/<svc>/<id>/`. Refuses if this repo has uncommitted changes or `work/<svc>` differs from the committed patches. |
| `builds <svc>` | Lists saved builds; `*` marks the one installed on the phone. |
| `deploy <svc> [build]` | Installs a saved build: the packages listed in `PACKAGES`, then restarts the listed units. `build` is an id, a commit or `latest`; the default is the newest build of the current commit. Use it to go back to any earlier build. |
| `restore <svc>` | Reinstalls the stock packages (untested). |
| `status` | Shows each package and what the phone has installed. |
| `shell <svc>` | Opens a shell in the builder for debugging a build. |

To patch something: `./sfos checkout <svc>`, edit and `git commit` in
`work/<svc>`, `./sfos export <svc>`, commit here, then build and deploy.
If a commit doesn't build, fix it and amend: `git commit --amend` in
`work/<svc>`, `./sfos export <svc>`, `git commit --amend` here, build again.
Failed builds leave their log in `artifacts/<svc>/failed/`.

Upstream repositories and pull requests:

- Each upstream repository is a submodule in `upstream/`, pinned at the commit
  the patches apply to. `checkout` refuses if the pin and `UPSTREAM_REF`
  disagree; to move to a new version, check out the new tag in the submodule
  and commit the pin together with the updated `UPSTREAM_REF` and patches.
- The submodule URLs point at forks, so work can be pushed for pull requests
  without write access upstream. In `work/<svc>`, `origin` is the fork and
  `upstream` is the original (`UPSTREAM_URL`). To offer a patch upstream,
  branch from upstream's main branch in `work/<svc>`, cherry-pick the commit,
  push the branch to `origin` and open the pull request from the fork.
- To use your own fork:
  `git submodule set-url upstream/<owner>-<repo> <fork URL>`, then
  `git submodule sync` and `./sfos checkout <svc>`.
- `work/<svc>` is a separate clone, not the submodule itself: the build
  container mounts only that folder, and a submodule keeps its git data in
  this repository's `.git/`.

How it builds:

- It uses the community
  [sailfishos-open/docker-sailfishos-builder](https://github.com/sailfishos-open/docker-sailfishos-builder)
  images, which build under QEMU instead of with Jolla's SDK (the SDK doesn't
  support podman).
- The RPM version comes from `git describe`, so a patched build is
  `<version>+<number of patches>+g<commit>` and sorts above the stock package.
  The release is `<spec release>.<UTC build time>.<commit of this repo>`, so
  every installed package names the commit it was built from. The vendor is set
  to `sfos-patches`. Patches are applied with their author dates as commit
  dates, so the `g<hash>` part is the same every time the same series is
  checked out.
- Work-arounds applied inside the throwaway build container: it runs as root
  even if podman is configured with `userns=keep-id`; when `Source0` in a spec
  is a URL (as in bluez5), the source archive is named the way `rpmbuild`
  expects; for prefixed tags such as `sailfish/5.88+git2`, a plain local tag is
  added so the version doesn't contain `/`.

`services/mce/` is an example used while building the tool: one patch that
adds `[sfos-patches]` to mce's startup log line. It doesn't fix anything.

`./sfos deploy` and `restore` use `devel-su` by default. To avoid the
password prompt, you can install your SSH key for root on the phone and set
`PHONE_ROOT=root` in `device.env`. Anyone with that key then has root on the
phone.

## Credits and licence

- Patch 0001 is by Simon Mikuda, taken unchanged from the BlueZ mailing-list
  series mirrored as bluez/bluez#2871.
- Patch 0003 is by Jan-Michael Brummer, taken unchanged from his "Add cover art
  support" posting, mirrored as bluez/bluez#2644.
- The BlueZ patches modify BlueZ and are under its licence, GPL-2.0-or-later.
- Everything else in this repository (the `sfos` tool, `tools/`, this README) is
  under the [MIT licence](LICENSE).
- The `sfos` tool, patches 0002 and 0004 and this README were written with the help of
  Claude (an AI assistant) and tested by the author on the hardware above.
