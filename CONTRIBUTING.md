# Contributing to HELIX Standards

Thanks for your interest in HELIX Standards, part of HELIX Origin.

HELIX Standards is the org's primary, language-agnostic engineering standard plus per-framework skills and agent distribution templates.

## Reporting issues

- **App bugs, feature requests, and app requests** go to the [Release Hub](https://github.com/HELIX-Origin-Dev/Release-Hub) — HELIX Origin's public support hub.
- **Defects in this repository itself** (build, packaging, docs) can be filed as issues here.
- **Vulnerabilities:** please do not open public issues — follow [SECURITY.md](SECURITY.md).

## Development

- Rules changes land here first; per-framework skills only add their own mechanisms on top.
- Run the repo's validation (`scripts/validate.mjs`) before submitting.
- Full documentation lives at [docs.helix-origin.club](https://docs.helix-origin.club/).
- HELIX Origin engineering standards (naming, modularity, security, verification) apply — see the [HELIX Standards](https://github.com/HELIX-Origin-Dev/HELIX-Standards) repository.
- Run the relevant checks for your change (typecheck, tests, release gate where the repo has one) and report what you ran versus what remains unverified.

## Pull requests

- Keep changes focused and purpose-named; match the surrounding code's structure and conventions.
- Describe what changed and how you verified it (commands and outcomes).
- By contributing, you agree your contributions are licensed under the project's MIT license and follow the [Code of Conduct](CODE_OF_CONDUCT.md).
