# Contributing

Contributions are welcome through focused issues and pull requests.

## Development rules

- Preserve the permanent plugin ID `io.github.ofilafoo.idle-timer`.
- Do not require root access or add runtime network calls.
- Never edit files under `/usr/share/omarchy`; use them only as references.
- Keep configuration writes atomic and all state-changing plugin actions serialized with stable lock files.
- Keep QA notes, draft requirements, agent communication, local paths, and other internal artifacts outside Git. The repository ignores `.internal/`, `QA_FINDINGS.md`, `QA_*.md`, and `REQUIREMENTS.md` as an additional safeguard.
- Add an isolated regression test for every behavioral fix.

## Local validation

Run before submitting a change:

```bash
bash -n cycle-timer stay-awake-for cleanup tests/test.sh
tests/test.sh
jq -e . manifest.json >/dev/null
omarchy plugin validate .
```

If QML changed and the project is installed for manual testing, update the installed checkout, restart Omarchy Shell completely, verify its process and journal, and restore the user's original state and settings afterward.
