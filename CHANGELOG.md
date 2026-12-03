# Changelog

## 1.0.0

- First public version.
- Lists every Xbox / Game Pass Football Manager save and exports the chosen one to `.fm`.
- Waits for Xbox sync to finish, verifies the copy (size, index, header) and retries on changes.
- Optional new-version notice from GitHub Releases (no automatic download).
- Exact size check against the Xbox index; clear warnings when an Xbox file is corrupt or the format changed.
- Output file named `<game> - <save>.fm` (safe on Windows, no clashes between FM versions).
- English and Spanish messages.

