oscam-smod
==========

This variant of oscam combines the benefits of
- the original oscam-master, formerly oscam-trunk (https://git.streamboard.info/common/oscam)
- Gorgone's modern interface
and
- oscam-emu (https://github.com/oscam-mirror/oscam-emu)
- auto-configuration for many cards incl. HD+, Sky DE, TivuSat, ...  (WITH_CARDLIST)

Branches
--------
- `master` (default): Nagra CAK7 (Merlin) code exactly as in oscam-master. This is the recommended branch.
- `oscam-smod-family-cak7`: like `master`, but with the Nagra CAK7 (Merlin) core frozen at the family forum patch as of December 2022 (the patch `family-cak7` in `patches-ahead/` of that branch). Kept in sync with oscam-master in the same way, see below.
- `r11720-emu798`: old state of `master` (oscam r11720, emu 798), no longer updated

The family CAK7 branch
----------------------
oscam-smod used the CAK7 patch from the family forum before oscam-master supported CAK7 at all, and
kept it because it ran more reliably than the implementation oscam-master had at that time. In March
2024 oscam-master replaced its own implementation with a later version of the same code (oscam commit
99e398718 "added cak7 patch") and has developed it further since. `master` contains that code.

`oscam-smod-family-cak7` keeps `reader-nagracak7.c` and `reader-nagra-common.c` as they were in
oscam-smod at the end of 2022. Apart from a few lines of glue, everything else follows oscam-master
exactly as in `master`. The frozen core does not receive the CAK7 fixes and features oscam-master has
added since, for example

- fixes oscam-master made for individual cards (for example HD05, Tivusat and Vodafone D08)
- EMM filters on Seca/Nagra cards and the automatic entitlement refresh
- the reader options `headermode` and `cwekey8` to `cwekey16`, which are accepted but have no effect here
- selection of the CWPK by the index the card reports (this branch always uses `cwekey0`)

The reader option `autype` only exists in this branch.

`master` is the recommended branch. `oscam-smod-family-cak7` is kept in sync with oscam-master for the
time being. If a CAK7 card works with it but not with `master`, please open an issue.

Updating from oscam-master
--------------------------
oscam-smod follows oscam-master via the oscam-emu mirror, which carries the emulator on top of it:

    scripts/git-up.sh

Patches
-------
`patches-ahead/` holds oscam-smod as a series of patches for oscam-master: oscam-master with all of
them is this tree, and oscam-master with the first one alone is OSCam with the modern WebIF. See
[patches-ahead/README.md](patches-ahead/README.md).

Wiki
----
https://git.streamboard.info/common/oscam/-/wikis/home

License
-------
Licensed under the GNU General Public License. See [COPYING](COPYING) for details.
