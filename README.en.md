<p align="center">
  <img src="docs/assets/banner.svg" alt="devbar: your dev Mac under control, from the menu bar" width="100%">
</p>

<p align="center">
  <a href="README.md">Italiano</a> · <strong>English</strong>
</p>

<p align="center">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-111111?logo=apple&logoColor=white">
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white">
  <img alt="GPLv3 license" src="https://img.shields.io/badge/license-GPLv3-2f6f8f">
  <a href="https://buymeacoffee.com/goeokwihgz"><img alt="Buy me a beer" src="https://img.shields.io/badge/Buy%20me%20a%20beer-FFDD00?logo=buymeacoffee&logoColor=black"></a>
  <a href="https://github.com/sponsors/savez"><img alt="Sponsor" src="https://img.shields.io/badge/Sponsor-%E2%9D%A4-EA4AAA?logo=githubsponsors&logoColor=white"></a>
</p>

**devbar** is a macOS menu bar app that keeps an eye on your development Mac and tells you when
something needs fixing. An icon in the bar changes colour; one click opens a panel with
everything you need, no terminal required.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/panel-dark.png">
    <img src="docs/assets/panel-light.png" alt="The devbar panel: Homebrew, vulnerabilities, colima, tokens saved, and caveman" width="380">
  </picture>
</p>

## Why

On a dev Mac, things rot quietly: a Homebrew package with a vulnerability, colima stopped, an
`npm audit` nobody runs, AI tools to reconfigure on every harness. devbar puts them in one place,
with a number and a colour, and gives you a button to fix each one.

## What it does

| Area | What you see and what you can do |
|---|---|
| **Homebrew** | How many packages are outdated; upgrade everything or a single package. Opens [Cork](https://corkmac.app) if you have it. |
| **Vulnerabilities** | `brew vulns`, `npm audit` and `composer audit` on the repos you choose, once a day. |
| **Recent advisories** | Critical and high advisories from the last few days, from the [smzstudio.it/advisories](https://smzstudio.it/advisories/) feed, searchable by package or CVE in Details. CSIRT Italia alerts sit on a separate line and don't count toward the number. |
| **Containers** | colima and Kiri: containers by project, CPU, RAM, ports and logs; start and stop. |
| **Tokens saved** | RTK, tokensave and Claude Code usage at a glance. |
| **AI tools** | In Settings → AI setup: global switches that install or uninstall (with a confirmation plan) RTK, caveman, tokensave and the statusline on the harnesses you pick; with Claude Code enabled you also get the statusline and Code Mode (experimental optimisation, with a link to the docs) (Claude Code, OpenCode, Copilot…). In the same window you pick a project, see what is missing (RTK, caveman, tokensave, `AGENTS.md`) and fix it: it writes the tokensave rules into `AGENTS.md` and, for Claude Code, the `CLAUDE.md -> AGENTS.md` symlink, without losing existing content. |
| **Local inference engines** | In AI setup you install [Strata](https://github.com/Niko1221/Strata) (`curl`) or [oMLX](https://github.com/jundot/omlx) (Homebrew) and remove engine and models separately. Installed ones show in the panel: start them, stop them and, when running, open their dashboard. A new Strata version is flagged too; oMLX is covered by the Homebrew packages. |
| **SkillSpector** | The "Scan skill" button in the panel opens a window: pick a folder, a file or a git URL and get a score, severity and findings; the report (JSON, Markdown or SARIF) lives in `~/Library/Application Support/devbar/skillspector/`. Always without an LLM. If it is missing, devbar offers to install it (with a confirmation plan). |
| **Claude Code statusline** | Including the minutes left on the prompt cache. |
| **devbar updates** | A new release triggers a notification with the changelog and an Update button. In Settings you can have new versions install themselves (off by default). |
| **Details** | Sortable tables in a window, not lists that expand inside the menu. |

<p align="center">
  <img src="docs/assets/details-light.png" alt="The Details window with the vulnerabilities table" width="720">
</p>

## Installation

You need macOS 14 or later and [Homebrew](https://brew.sh) with `jq` (`brew install jq`).

Download `devbar-x.y.z.zip` from the [latest release](https://github.com/savez/devbar/releases/latest), then:

```bash
cd "$(mktemp -d)" && unzip ~/Downloads/devbar-X.Y.Z.zip
./install.sh
```

The icon appears in the menu bar and devbar starts by itself at every login. With the GitHub CLI
you can download and install in one go:

```bash
cd "$(mktemp -d)" && gh release download --repo savez/devbar --pattern 'devbar-*.zip' && unzip -q devbar-*.zip && ./install.sh
```

**Updating**: use the Update button in the notification or panel, or the same steps with the new version's zip. The configuration in
`~/.config/devbar` is left untouched. **Uninstalling**: `./install.sh uninstall` (the configuration stays).

The app is ad-hoc signed, with no Developer ID and no notarisation: `install.sh` removes the
macOS quarantine flag from the installed bundle. Download the zip only from this repo's releases.
If you open `devbar.app` by hand from the zip, first run `xattr -dr com.apple.quarantine devbar.app`.
To install from source see [docs/SVILUPPO.md](docs/SVILUPPO.md) (in Italian).

## Getting started

1. Open the panel from the menu bar icon.
2. In **Settings** pick the folders of your repos: `npm audit` and `composer audit`
   only run inside them.
3. In **Settings, Automatic checks** choose how often to check vulnerabilities (daily by
   default) and Homebrew updates (every 6 hours by default).
4. Optional: in **AI tools** pick the harnesses you use and install what you need.

## Security first

devbar writes to files that are not its own, so it follows rules:

- **Nothing without confirmation**: every action that writes or installs shows the plan and asks for the go-ahead. The one exception, if you turn it on: automatic devbar updates.
- **Everything is undoable**: each change to other programs' files is logged with a backup. `devbar undo` restores it as it was, without overwriting what another program changed in the meantime.
- **No server, no telemetry**: checks are local commands. On its own devbar downloads the public advisory feed from smzstudio.it and reads the latest devbar and Strata releases from GitHub, sending no data (`brew`, `npm` and `composer` make their own).

To report a vulnerability see [SECURITY.md](SECURITY.md).

## From the terminal

The engine also works without the app:

```bash
devbar check all          # all checks, as JSON
devbar check brew-vulns   # a single check
devbar journal            # the changes devbar made
devbar undo               # the plan to undo the last one
```

Commands, configuration keys and exit codes are in [docs/RIFERIMENTO.md](docs/RIFERIMENTO.md) (in Italian).

## Known issues

**The icon is not visible.** The icon starts on the right of the bar, next to the system icons.
If you moved it and can't find it any more, restore the default position and restart devbar:

```bash
defaults delete it.savez.devbar "NSStatusItem Preferred Position Item-0"
```

**Hidden Bar hides it.** With Hidden Bar 1.13 devbar can disappear when the bar
collapses, even if it is set to "Visible". There is no fix yet: if you have ideas, write
in the [issues](https://github.com/savez/devbar/issues).

## How it works

Two parts: a bash **engine** (`bin/devbar` + `lib/`) that prints JSON, with all the check
logic, and a SwiftUI **app** (`app/`) that runs it and draws the result. The engine can be
tested on its own; the app has no check logic.

## Contributing

Issues and pull requests are welcome: read [CONTRIBUTING.md](CONTRIBUTING.md) (in Italian). Every change
to `main` goes through a pull request reviewed by the maintainer.

## Support the project

devbar is free. If it is useful to you, you can [buy me a beer](https://buymeacoffee.com/goeokwihgz) or [sponsor me on GitHub](https://github.com/sponsors/savez); the beer is also in the app settings.

## License and origin

GPLv3, see [LICENSE](LICENSE).

- The statusline (`statusline/devbar-claude-statusline`) and the caveman and RTK setup (`lib/ai/`) are ported from [Sparkdock](https://github.com/sparkfabrik/sparkdock) (SparkFabrik, GPLv3). Ported files carry a header with their origin; there is no runtime dependency on Sparkdock.
- The rule `lib/project/caveman-rule.md` (caveman-init) comes from the [caveman](https://github.com/JuliusBrussee/caveman) plugin (Apache-2.0).
