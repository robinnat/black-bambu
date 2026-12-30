# Security

## Report a problem
Please do not open a public issue. Use **Report a vulnerability** in the Security tab of this repository: the message stays private between you and the maintainer.

Say what happens, with which version, and how to see it. **Never send an access code, a serial number, an address on your network or a camera image**, not even in private: invented values are enough. You will get an answer, but this is the work of one person: it can take a few days.

Only the last version is corrected.

## What matters most here
- **The access code** gives control of a printer to anyone on the same network. It is only in the keychain of the Mac: never in a file, a log or a test.
- **What leaves the app for a printer**: a request for the state, and the light on a click. Any way to make it send something else to a printer is a security problem.
- **The certificate of the printer** is kept at the first connection, then compared at each one. The app stops when it carries the serial number of another printer, or when it changes, until you accept the new one. The first connection is therefore the one to make on a network you trust.
- **The camera image** is shown, and never kept.
- **The license** of the app sold on the website is a key and a signed text, both only in the keychain. The app checks the signature alone, with a public key, and only talks to the
  website over HTTPS, on a click. A build of this repository has no address and no key for it. Never send your license key either.
- **The updates** of the distributed app are signed, the list of versions too. A build of this repository has no update address and no key.

A printer that refuses a command because of the authorizations of Bambu Lab is not a problem of this app, and we do not look for a way around it.
