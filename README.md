# HELIX Standards

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/branding/banners/readme-banner-1280x320-dark.png">
    <source media="(prefers-color-scheme: light)" srcset=".github/branding/banners/readme-banner-1280x320-light.png">
    <img src=".github/branding/banners/readme-banner-1280x320-dark.png" alt="HELIX Standards banner" width="100%">
  </picture>
</p>

Public engineering standards, reusable agent skills, coding rules, automation templates, and TUI tooling shared across HELIX Origin projects (`https://github.com/HELIX-Origin-Dev/HELIX-Standards`).

Read the hosted overview at [docs.helix-origin.club/developer/standards](https://docs.helix-origin.club/developer/standards).

---

## Layout

| Path | Purpose |
| --- | --- |
| `rules/` | Primary language-agnostic coding and security standards (`rules/helix-standards.md`) |
| `skills/` | Reusable operational skills (`tauri`, `electron`, `git-gh-ops`, `helix-platform`, `release`, `release-notes`, `research`, `verify`) |
| `templates/` | Shared agent, automation, release, and test templates (`templates/agents/`, `templates/automation/`, etc.) |
| `tools/` | Cross-platform PowerShell TUI browser (`tools/HelixTui/`, `tools/app.{ps1,sh,cmd}`) |
| `scripts/` | Installers (`install.{ps1,sh,bat}`), validator (`validate.mjs`), and markdown formatter (`format-md.mjs`) |
| `docs/` | Developer documentation (`getting-started/`, `rules/`, `skills/`, `electron/`) |

---

## Quick Start

```bash
# Validate plugin bundle structure
node scripts/validate.mjs

# Install into your agent config (copy mode; pass --link / -Link for symlink/junction)
bash scripts/install.sh
```

```powershell
# Windows (PowerShell 5.1 & 7+)
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/install.ps1

# Launch the interactive TUI browser
powershell -NoProfile -ExecutionPolicy Bypass -File tools/app.ps1
```

---

## Documentation Index

- **Getting Started:** [`docs/getting-started/installation.md`](docs/getting-started/installation.md), [`docs/getting-started/tui.md`](docs/getting-started/tui.md)
- **Global Rules:** [`docs/rules/global-standards.md`](docs/rules/global-standards.md)
- **Skills:** [`docs/skills/index.md`](docs/skills/index.md)
- **Electron Standards:** [`docs/electron/architecture.md`](docs/electron/architecture.md)
- **Tauri Standards:** [`docs/skills/tauri.md`](docs/skills/tauri.md)

See [`ROADMAP.md`](ROADMAP.md) and [`CHANGELOG.md`](CHANGELOG.md) for current status and history.
