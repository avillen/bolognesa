# 0034. QR code sign-in from a signed-in device

Status: Implemented locally.

## Context

[0002](0002-initial-access.md) signs a browser in with an email and password. Typing
them on a TV remote is slow and error-prone. Most people in the household already have
a signed-in phone.

## Decision

`/login` shows a QR code beside the password form. Its LiveView generates a random
pairing code (16 CSPRNG bytes, Base64url), subscribes to the PubSub topic
`"pairing:<code>"` and renders the absolute `/pair/<code>` URL, built from the endpoint
URL, as a server-side SVG. The code rotates every three minutes; the old topic is
unsubscribed, so a rotated or closed screen receives nothing. There is no table and no
server-side pairing state: the pairing lives only in that LiveView process.

`/pair/<code>` is an authenticated LiveView. Opening it changes nothing; it asks the
account to confirm, and only that confirmation broadcasts `{:approved, user_id}` on the
topic. The waiting screen signs the account ID into a `Phoenix.Token` and submits it
with `phx-trigger-action` to `POST /login/pair`. The controller accepts tokens up to
30 seconds old and starts a session through `Accounts.start_paired_session/1`. That
session is the same as a password session: a hashed random token, 30-day expiry,
sign-out revocation and the account's `live_socket_id`.

## Consequences

Scanning a QR code shown by someone else and confirming would sign their device into
the scanning account. Explicit confirmation, a warning to approve only one's own screen,
code rotation and the short token lifetime reduce this risk; access stays limited to the
LAN or a VPN as in 0002. A signed token is not single-use: it can be replayed until it
expires, including after a password reset or sign-out that happens within those 30
seconds. The token is submitted in a POST body and filtered from logs, which limits its
exposure. A phone without a session signs in normally and must scan again; there is no
typed short code fallback.
