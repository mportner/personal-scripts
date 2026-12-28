# personal-scripts

Personal macOS shell scripts and configuration, kept in one repo so a new
machine is one `git clone` and one `./setup.sh` away.

Everything here targets **bash 3.2** (the version macOS ships), so it runs on a
stock system with no interpreter to install first.

## Contents

| Path | What it is |
| --- | --- |
| [`bin/brew-upgrade-safe.sh`](bin/brew-upgrade-safe.sh) | `brew upgrade` that holds casks and third-party formulae back until a release has soaked upstream |
| [`test/`](test/) | the test suite and its runner, `./test/run.sh` |
| [`setup.sh`](setup.sh) | installer: symlinks `bin/` onto `PATH`, manages a block in `~/.zshrc` |
| [`uninstall.sh`](uninstall.sh) | reverses `setup.sh` |

## Install

```bash
git clone https://github.com/mportner/personal-scripts.git ~/personal-scripts
cd ~/personal-scripts
./setup.sh
```

`setup.sh` does two things:

- **`bin/`** symlinks each executable into `~/.local/bin` with a known script
  extension (`.sh`, `.bash`, `.zsh`, `.py`, `.rb`, `.pl`) stripped, so
  `brew-upgrade-safe.sh` becomes the command `brew-upgrade-safe`.
- **`~/.zshrc`** gains a marked block putting `~/.local/bin` on `PATH`, plus a
  `source` line for every fragment in `shell/`. Fragments define shell
  functions, so they must be sourced rather than executed, which is why they
  are never symlinked onto `PATH`. There are none at present, so the block is
  the `PATH` stanza alone.

It prompts before touching `~/.zshrc` and backs the file up first. If it finds
one of its marker comments without the matching partner (a half-removed block,
or a hand-edited one), it refuses to touch the file rather than guess where the
block ends. Preview without changing anything:

```bash
./setup.sh --dry-run
```

Re-running is safe and is how you pick up new scripts: it converges on the
current contents of both directories: new scripts are linked, moved ones
repointed, links to deleted scripts pruned, and the rc block rewritten if it has
drifted. Only symlinks pointing into this repo are ever touched, so it cannot
disturb entries another installer owns in `~/.local/bin`.

Set `PERSONAL_SCRIPTS_BIN` to link somewhere other than `~/.local/bin`.

## Uninstall

```bash
./uninstall.sh
```

All or nothing: it removes every symlink pointing into this repo and offers to
strip the managed block from `~/.zshrc`.

## Requirements

- macOS with [Homebrew](https://brew.sh)
- `zsh` (the macOS default): `setup.sh` manages a block in its rc file
- `jq`, required by `brew-upgrade-safe`: `brew install jq`
- [`gh`](https://cli.github.com), optional: `brew-upgrade-safe` uses it for an
  authenticated GitHub API rate limit (5000/hr rather than 60/hr), which matters
  because it makes one API call per gated package

## Tests

```bash
./test/run.sh                       # everything
./test/run.sh test/run_test.sh      # one file
```

Plain bash and `jq`, no test framework to install, so it runs on a stock macOS
and on a CI runner unchanged. `.github/workflows/checks.yml` runs it on every
push and pull request alongside shellcheck.

The suite covers the runner and the plan that `brew-upgrade-safe` builds, with
stubs in place of `brew` and `gh`, so a test never upgrades anything.

## The scripts

### `brew-upgrade-safe`

Upgrades Homebrew's own formulae immediately, but holds back casks and formulae
from other taps until their definition has been in the tap for a cooldown window
(default 3 days), so you are not first to install a broken or malicious release.
Homebrew reviews and builds its own formulae; it does neither for the rest. It builds the whole plan first, prints it in
three sections (no cooldown, past cooldown, holding back) and asks before
changing anything.

```bash
brew-upgrade-safe              # show the plan, then confirm
brew-upgrade-safe --dry-run    # plan only
brew-upgrade-safe -d 10        # 10-day cooldown
brew-upgrade-safe --now NAME   # skip the cooldown for one package
```

Security-critical packages are listed in `NEVER_GATE` inside the script and
always upgrade immediately: for a browser, a delayed security patch is a bigger
risk than a bad release. Edit that list, and `GATED_FORMULAE` next to it, to
taste. For a single urgent fix, use `--now NAME` instead; `-d 0` would end the
wait for every package.

Homebrew offers only the newest version, so each new release of a package starts
its wait again. A cask that releases every day or two can stay on hold for weeks.
Use `--now` when you want to move it.

Apps that update themselves do so without this script, and without a cooldown.

The cooldown clock measures **packaging**, not the upstream release: it starts
at the tap commit that published the version. For a cask tracking a delayed
release channel the version can already be weeks old upstream, which is what
`NEVER_GATE` is the escape hatch for.

## License

[MIT](LICENSE)
