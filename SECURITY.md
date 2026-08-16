# Security Policy

## Supported version

Security fixes are provided for the latest version on the default branch.

## Reporting a vulnerability

Please use GitHub's private security-advisory feature for this repository. Do not open a public issue for a vulnerability that could put users at risk. Include the affected version, reproduction steps, impact, and any suggested mitigation. You can expect an initial response within seven days.

## Runtime security model

Idle Timer runs as the current user inside Omarchy Shell. It requires no root privileges and performs no runtime network requests. It changes only the documented Omarchy idle configuration, toggle, indicator, plugin state, and transient user-unit state.

Plugins execute without a sandbox. Review changes before installing or updating, and install only from a repository you trust.
