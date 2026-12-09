# Iwora — the collector's book for rotating savings circles

> **Status (6 Dec 2026): LIVE on the Onyx testnet.**
> Deployed at
> [`gno.land/r/g1v455vl5wghnj96cpzfp43fz5t6hjpuyeflqsf8/iwora`](https://onyx.testnets.gno.land/r/g1v455vl5wghnj96cpzfp43fz5t6hjpuyeflqsf8/iwora)
> (addpkg tx `X9kDDn8f71R6eYD+JuuAiA+12XHkZj0saCHw3+Y7M4M=`, height
> 1657729). Home and Collector's Notebook pages verified unauthenticated
> on the public gnoweb, and a full demo circle season (3 members ×
> 3 rounds, every payout) has been run on-chain — see "Live demo circle"
> below. Testnet only; the GNOT involved has no real-world value.

**Iwora** (from *ìwé*, Yoruba for "book", with the *-ora* finish) is an
ajo / esusu circle with no human collector — and, more importantly, no
collector's private notebook. Ajo (Nigeria), esusu, susu, tanda, chit
fund, arisan — the rotating savings and credit association (ROSCA) is
how millions of people save together: a fixed group pays a fixed amount
every round, and each round the whole pot goes to one member, in turn,
until everyone has received it once.

Off-chain, a circle runs on two trusts: trust that the collector won't
disappear with the pot, and trust that the collector's book — who paid,
who is next, what went out — is honest. Iwora removes both. The realm
holds the pot, and the realm keeps the book.

## The Collector's Notebook

Every circle gets a public **Collector's Notebook** page
(`Render("notebook/<id>")`): a clean, shareable circle book showing

- the circle summary — name/ID, contribution, member count, current
  round and how many members have paid it;
- the member list **in locked payout order**, each marked paid or
  awaiting payment for the current round;
- **who is next** (and who follows them);
- the complete payout history;
- a season summary — rounds completed, total contributed, total paid
  out;
- and a plain-text version of the whole book in a copy-paste block,
  written for one job: a collector drops it into the circle's WhatsApp
  group and every member can verify the state of the circle — no
  wallet, no explorer, no trusting anyone's screenshot of a private
  spreadsheet.

## How it works

- `CreateCircle(name, contribution, size)` — opens a circle; the
  creator is member #1. Contribution 1,000–100,000,000,000 ugnot,
  size 2–12 members.
- `JoinCircle(id)` — join order **is** the payout order, locked the
  moment the circle fills.
- `Contribute(id)` — payable; the exact fixed amount is read from the
  transaction's send, never from a parameter, so it cannot be faked.
- `Payout(id)` — only when the round is fully paid; the pot goes
  solely to the member whose turn the rotation names. Anyone may
  trigger it; nobody can redirect it.
- Caller identity always comes from the realm caller, never a
  parameter. All state changes happen before coins move
  (checks-effects-interactions).

Multiple circles run side by side, each with its own notebook.

## How Iwora differs from the ROSCA realms already on Gno.land

Rotating circles already exist on the Onyx testnet — that is not the
claim here. Live examples include CirclePot (an on-chain Ajo/Esusu
ROSCA with collateral bonds, slashing and credit scoring), a `rosca`
package and the Kolektif/rosca toolkit, and ArisanKu (trustless arisan
with reputation/debt handling). Those projects compete on financial
machinery: collateral, penalties, scoring.

Iwora competes on the **book**. Real ajo groups live on WhatsApp, and
their failure mode is rarely the money math — it is the record: "I
paid last week", "it was supposed to be my turn", a notebook only the
collector can see. Iwora's differentiation is the Collector's Notebook
verification UX — a public, un-editable, WhatsApp-ready rendering of
the circle's state — plus plain-language documentation aimed at the
people who actually run these circles. The core circle logic is kept
deliberately small and auditable so the book can be the product.

## Layout

```
realm/
  iwora.gno        circle state machine (create / join / contribute / payout)
  render.gno       gnoweb pages: home, circle page, Collector's Notebook
  iwora_test.gno   12 tests (full cycle, rotation, rejection paths, notebook)
  gnomod.toml      module gno.land/r/g1v455vl5wghnj96cpzfp43fz5t6hjpuyeflqsf8/iwora
tools/
  rpc-shim.py      local JSON-RPC forwarder used for the deploy (see below)
```

Local only, deliberately not in this repo: `tooling/` (Gno v1.8.0
binaries + source tree used as GNOROOT) and `keybase/` (the
testnet-only dev keys).

## Run the tests

The prebuilt `gno` binary needs the v1.8.0 source tree as GNOROOT, and
tests must run from a copy inside that tree's `examples/` so the
testutils package resolves locally:

```sh
export GNOROOT=$PWD/tooling/gno-src
mkdir -p $GNOROOT/examples/gno.land/r/g1v455vl5wghnj96cpzfp43fz5t6hjpuyeflqsf8/iwora
cp realm/*.gno realm/gnomod.toml $GNOROOT/examples/gno.land/r/g1v455vl5wghnj96cpzfp43fz5t6hjpuyeflqsf8/iwora/
cd $GNOROOT/examples/gno.land/r/g1v455vl5wghnj96cpzfp43fz5t6hjpuyeflqsf8/iwora
$OLDPWD/tooling/bin/gno lint -root-dir $GNOROOT .
$OLDPWD/tooling/bin/gno test  -root-dir $GNOROOT -v .
# 12/12 PASS (verified 6 Dec 2026)
```

## Run it locally (gnodev + gnoweb)

```sh
export GNOROOT=$PWD/tooling/gno-src
cd realm
../tooling/bin/gnodev -root $GNOROOT .
# in a second terminal:
curl http://localhost:8888/r/g1v455vl5wghnj96cpzfp43fz5t6hjpuyeflqsf8/iwora            # home / circle list
curl http://localhost:8888/r/g1v455vl5wghnj96cpzfp43fz5t6hjpuyeflqsf8/iwora:notebook/1  # a circle's notebook
```

## Deploy (done — 6 Dec 2026)

Network: **Onyx (Test17)**, chain-id `onyx-1`,
RPC `https://rpc.onyx.testnets.gno.land:443`.

- Faucet: 300 test GNOT to the dev key
  (`g1v455vl5wghnj96cpzfp43fz5t6hjpuyeflqsf8`, keybase in `keybase/`,
  testnet only); balance verified on-chain as `300000000ugnot`
  before deploying.
- `RealmPath` in `realm/iwora.gno` and `gnomod.toml` point at the
  address-based path above; the full test suite was re-run after the
  change (**12/12 pass**, lint clean).
- Deployed with `gnokey maketx addpkg` through `tools/rpc-shim.py`
  (gnokey's TLS cannot traverse this machine's egress proxy; the shim
  forwards JSON-RPC through it). Tx
  `X9kDDn8f71R6eYD+JuuAiA+12XHkZj0saCHw3+Y7M4M=`, gas used 26,678,167,
  height 1657729. Note: this chain parks new packages as "inert" on
  submission; the package became live a few minutes after broadcast
  (activation is performed by the chain's package approvers) and was
  then verified on the public gnoweb.
- Live pages (no sign-in needed):
  - Home: https://onyx.testnets.gno.land/r/g1v455vl5wghnj96cpzfp43fz5t6hjpuyeflqsf8/iwora
  - Demo circle's notebook: https://onyx.testnets.gno.land/r/g1v455vl5wghnj96cpzfp43fz5t6hjpuyeflqsf8/iwora:notebook/1

## Live demo circle (on Onyx, 6 Dec 2026)

Circle #1 "Iwora Demo Circle" — 3 members, 10 GNOT contribution:

- Members (payout order): creator
  `g1v455vl5wghnj96cpzfp43fz5t6hjpuyeflqsf8`, then
  `g1q4dry65vc0kdyym2uklrzccusr4frcx99w7a2j` and
  `g1xxcunp0e6dr360ch7d4xsg8uffqhsaxxru77g0` (testnet-only keys
  created for this demo; funded 20 GNOT each from the dev key).
- All three contributed 10 GNOT per round for all 3 rounds; each
  `Payout` released the 30 GNOT pot to the member whose turn it was —
  member #1 in Round 1, member #2 in Round 2, member #3 in Round 3.
- The notebook page (link above) shows the completed season: status
  **completed**, season totals of 90 GNOT contributed / 90 GNOT paid
  out, and the full payout history. Full tx hashes are in the project
  deployment record.

## Hackathon

Built for the **Gnome Tavern Hackathon** (DoraHacks, Gno.land) —
registered 6 Dec 2026; submission target 16 Dec 2026, hard deadline
18 Dec 2026 01:00 UTC. Solo build by Daniel Okeke (@theweb3dan_).
