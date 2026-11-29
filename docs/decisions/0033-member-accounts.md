# 0033. Member accounts created by the administrator

Status: Implemented locally.

## Context

[0002](0002-initial-access.md) creates a single administrator and has no mail service
or password recovery. A household also needs separate accounts so watched and
listening state belongs to each person, without self-registration.

## Decision

Accounts has two roles. `:admin` is the single administrator from `/setup`; the
partial unique index on the admin role remains. `:member` accounts are created only
by the administrator. Both roles can browse every library; there are no per-library
restrictions and no profiles inside an account.

The administrator lists accounts and creates a member with a name and an email,
normalized and validated by the same rules as the administrator's. Bolognesa
generates the initial password on the server from 12 CSPRNG bytes, encoded as 16
Base64url characters, and stores only its bcrypt hash. The plain password is
returned once, by the create or reset operation, and the `/users` screen shows it
until it is dismissed or the page is left. It is never logged, persisted, placed in
a URL or kept in a flash. The administrator hands it over in person.

Resetting a member's password replaces the hash and deletes all of that member's
sessions in one transaction. Deleting a member removes the account; database
cascades remove their sessions, watched movies, watched series entries and
listening activity. Reset and delete only target members: the administrator or an
unknown ID returns `:not_found`, so the administrator cannot be removed or reset
from this screen. Every member management operation requires the `:admin`
permission and returns `:forbidden` otherwise.

Passwords chosen by a person, at setup or in `/settings`, are 8 to 72 bytes. The
floor is the 8-character minimum of NIST SP 800-63B revision 3; revision 4 asks
for 15 when the password is the only factor. Eight is accepted because access is
limited to the LAN or a VPN and bcrypt slows online guessing. The accepted risk is
offline cracking of a hash leaked from a backup.

## Consequences

Every account, including the administrator's, can change its own password in
`/settings` after confirming the current one; this keeps that session and revokes
the others. Members cannot recover a forgotten password; the administrator resets it
and hands over the new one. Names and emails cannot be edited after creation.
Losing the administrator password still locks out management, as in 0002.
