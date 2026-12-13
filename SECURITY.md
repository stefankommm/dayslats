# Security policy

## Supported versions

Only the latest release gets security fixes.

## Reporting a vulnerability

Please do not open a public issue for a security problem.

Report it privately through GitHub: open the repository's **Security** tab and
choose **Report a vulnerability**. I aim to reply within a week.

## Scope

Dayslats makes no network connections and has no account. It stores your events
in one local file, `~/Library/Application Support/Dayslats/events.json`. The
widget extension is sandboxed and can only read that folder.

The app is signed ad hoc and is not notarized by Apple. To avoid trusting a
downloaded build, build it from source with `./build.sh install`.
