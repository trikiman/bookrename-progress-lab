# BookRename Progress Lab

An isolated feasibility experiment for app-owned, request-correlated progress JSON.

This is **not BookPlayer**, not a fork release, not a migration tool, and does not
read or replace another app's data. Planned bundle ID: `org.bookrename.progresslab`.
No shared App Group, cloud, accounts, external audio or signing credentials.
Only self-generated test audio is allowed in the test app.

The initial commit is a deliberately failing RED test, not a working app.
Build/test evidence is in GitHub Actions; a green core test alone is not iOS
acceptance or proof of end-to-end USB latency. No physical device installation
is performed by CI. The workflow uses a standard public-repository macOS runner,
no caches and no artifact uploads.