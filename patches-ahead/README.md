oscam-smod as patches for oscam-master
======================================

The patches in this directory, applied in order to the commit of
[oscam-master](https://git.streamboard.info/common/oscam) named in `BASE`, give exactly the tree of
this branch (everything except this directory). oscam-master with the first patch alone is OSCam
with the modern WebIF.

Every patch builds on the ones before it. The build on GitHub checks on every push that the series
still gives the tree, and that oscam-master with the first patch builds.

| Patch | What it is |
| --- | --- |
| `0001-modern-webif` | the style sheet of Gorgone's Oscam Modern |
| `0002-zeroconf` | Gorgone's zeroconf: default configuration when there is none, settings for known cards (`WITH_CARDLIST`), also for cards in PC/SC readers |
| `0003-oscam-emu` | the emulator: the changes of the [oscam-emu mirror](https://github.com/oscam-mirror/oscam-emu), without its README, links and commit hash |
| `0004-sogno` | dvbapi box type for Sogno and Unibox receivers |
| `0005-ncam-jet` | readers for Jet (DVN) and Streamguard and what belongs to them, from NCam |
| `0006-ncam-cccam` | readers from a CCcam.cfg, `ccckeepaliveping`, Newbox and Hellboy servers, from NCam and reworked |
| `0007-cacheex-log-bad-cw` | log control words for Videoguard from cache exchange that are probably bad |
| `0008-reader-all-server-addresses` | readers try all addresses of their server, starting with the one that worked last |
| `0009-reader-ipv6force` | the reader option `ipv6force` |
| `0010-client-hostname-all-addresses` | `hostname` and `httpdyndns` accept every address of the name |
| `0011-lb-reconnect` | fix: load balancer blocked a reader after it had reconnected |
| `0012-reader-return-to-ipv6` | a reader that had to use IPv4 tries IPv6 again after 5 minutes, less and less often if it keeps failing |
| `0013-reader-udp-first-answer` | udp readers leave an address that has not answered at all after 5 seconds |
| `0014-resolve-keep-last-known` | the last known addresses are used when a name can't be resolved |
| `0015-peer-ipv6-prefix` | `hostname` and `httpdyndns` accept the IPv6 prefix of the name, a /64 unless another one is set |
| `0016-net-tcp-user-timeout` | a dead connection is noticed after 20 instead of 60 seconds |
| `0017-smod` | what makes it oscam-smod: version, what is built by default, default settings |
| `0018-smod-repository` | README, licence, the builds on GitHub, scripts, sample recipes and configuration |

The branch `oscam-smod-family-cak7` has one more patch at the end, `family-cak7`: the Nagra CAK7
core of the family forum patch as of December 2022 and the few other things in which that branch
differs.

`0008` to `0016` do not need the patches before them. Applied in this order they fit oscam-master
as they are. `0008` to `0011` have been submitted to oscam-master and are the same as there; `0012`
to `0016` are what smod adds to them. The text at the top of each patch says more about it.

Using the patches
-----------------
They are in git format; `git apply` and `patch -p1` both take them.

    scripts/patches.sh check             the series gives this tree?
    scripts/patches.sh worktree 1 ../m   oscam-master with the first patch in ../m

Keeping the series up to date
-----------------------------
After a change to this branch, the patch it belongs to takes it up:

    scripts/patches.sh fold ncam-cccam
    git add patches-ahead

`fold` puts everything the series lacks into the one patch that is named. A change that belongs to
several patches, or a new patch, goes through a branch with one commit for every patch:

    scripts/patches.sh import            makes the branch patches-work
    ...                                  change its commits until its tree is the tree of this branch
    scripts/patches.sh export            writes the patches from its commits

A new commit of that branch needs a line `Patch-Name: name` in its message; that is the file name.

After oscam-master has been merged (`scripts/git-up.sh`):

    scripts/patches.sh rebase <the new commit of oscam-master>
    scripts/patches.sh check
    scripts/patches.sh fold <name>       if the merge needed changes: into the patch they belong to

`rebase` stops when a patch does not fit the new oscam-master any more and says how to go on by
hand. `0003-oscam-emu` should stay what the mirror has: after the mirror has changed, compare it
with `git diff <oscam-master> <mirror>`.
