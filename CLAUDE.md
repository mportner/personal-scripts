# personal-scripts

Rules specific to this repository. General conventions (commits, file headers, writing style) come from the owner's global instructions and are not repeated here.

## Public repository

This repository is public. Never name the owner's private repositories, hosts or accounts in code, comments, docs, commit messages, issues or pull requests. Describe them generically instead.

## Shell scripts

- Scripts in `bin/`, `setup.sh`, `uninstall.sh` and `test/` target bash 3.2, the version macOS ships. Do not use bash 4 features (`mapfile`, `readarray`, associative arrays). CI rejects them.
- Every script must pass `shellcheck`. CI runs it on `setup.sh`, `uninstall.sh` and `bin/*.sh`.
- `setup.sh` links every executable file in `bin/` into `~/.local/bin` under its name without the extension (`brew-upgrade-safe.sh` becomes `brew-upgrade-safe`). A new script must be executable to be linked.

## Tests

- Tests are plain bash files named `test/*_test.sh`, with helpers in `test/lib-assert.sh`. There is no test framework.
- Run all tests with `./test/run.sh`, or one file with `./test/run.sh test/<name>_test.sh`.
