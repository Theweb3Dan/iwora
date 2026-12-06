package iwora

import (
	"chain"
	"chain/banker"
	"strings"
	"testing"

	"gno.land/p/nt/testutils/v0"
)

// Test actors.
var (
	aliceAddr = testutils.TestAddress("alice")
	bobAddr   = testutils.TestAddress("bob")
	carolAddr = testutils.TestAddress("carol")
	daveAddr  = testutils.TestAddress("dave") // never a member
)

const testContribution = int64(100_000) // 0.1 GNOT in ugnot

func resetState() {
	circles = nil
}

func pkgAddr() address {
	return chain.PackageAddress(RealmPath)
}

// --- caller-simulation helpers -------------------------------------------
// NOTE (same shape as other Onyx realms' tests): testing.SetRealm /
// SetOriginCaller override the calling frame's realm value, so every
// helper below sets the caller AND makes its cross(cur) call inside
// itself — never switch caller in one helper and call in another.

func createAs(cur realm, addr address, name string, contribution int64, size int) int {
	testing.SetOriginCaller(addr)
	testing.SetRealm(testing.NewUserRealm(addr))
	return CreateCircle(cross(cur), name, contribution, size)
}

func joinAs(cur realm, addr address, id int) {
	testing.SetOriginCaller(addr)
	testing.SetRealm(testing.NewUserRealm(addr))
	JoinCircle(cross(cur), id)
}

// contributeAs simulates `gnokey maketx call Contribute -send <amount>ugnot`
// from addr: issue the coins, move them into the realm's bank address
// (the send envelope), set OriginSend, then call.
func contributeAs(cur realm, addr address, id int, amount int64) {
	coins := chain.NewCoins(chain.NewCoin(DenomUgnot, amount))
	testing.IssueCoins(addr, coins)
	testing.SetOriginCaller(addr)
	testing.SetOriginSend(coins)
	testing.SetRealm(testing.NewUserRealm(addr))
	banker.NewBanker(banker.BankerTypeRealmSend, cur).SendCoins(addr, pkgAddr(), coins)
	Contribute(cross(cur), id)
}

func payoutAs(cur realm, addr address, id int) {
	testing.SetOriginCaller(addr)
	testing.SetRealm(testing.NewUserRealm(addr))
	Payout(cross(cur), id)
}

func balanceOf(cur realm, addr address) int64 {
	b := banker.NewReadonlyBanker()
	return b.GetCoins(addr).AmountOf(DenomUgnot)
}

func assertPanics(t *testing.T, label string, fn func()) {
	t.Helper()
	if r := revive(fn); r == nil {
		t.Fatalf("%s: expected panic, got none", label)
	}
}

// setupCircle builds a full, active 3-member circle:
// alice (creator, turn 1), bob (turn 2), carol (turn 3).
func setupCircle(cur realm) int {
	resetState()
	id := createAs(cur, aliceAddr, "Market Women", testContribution, 3)
	joinAs(cur, bobAddr, id)
	joinAs(cur, carolAddr, id)
	if got := GetCircle(id).Status; got != StatusActive {
		panic("setup: circle should be active, got " + got)
	}
	return id
}

func payFullRound(cur realm, id int) {
	contributeAs(cur, aliceAddr, id, testContribution)
	contributeAs(cur, bobAddr, id, testContribution)
	contributeAs(cur, carolAddr, id, testContribution)
}

// --- tests ----------------------------------------------------------------

func TestFullRoundPayoutToCorrectMember(cur realm, t *testing.T) {
	id := setupCircle(cur)
	payFullRound(cur, id)

	before := balanceOf(cur, aliceAddr)
	payoutAs(cur, bobAddr, id) // anyone may trigger; pot must go to alice (turn 1)

	c := GetCircle(id)
	if len(c.Payouts) != 1 {
		t.Fatalf("expected 1 payout, got %d", len(c.Payouts))
	}
	p := c.Payouts[0]
	if p.To != aliceAddr {
		t.Fatalf("payout went to %s, want turn member %s", p.To, aliceAddr)
	}
	if p.Amount != 3*testContribution {
		t.Fatalf("payout amount %d, want %d", p.Amount, 3*testContribution)
	}
	if c.Round != 1 {
		t.Fatalf("round should advance to 1, got %d", c.Round)
	}
	if after := balanceOf(cur, aliceAddr); after-before != 3*testContribution {
		t.Fatalf("alice balance delta %d, want pot %d", after-before, 3*testContribution)
	}
}

func TestRotationToNextMember(cur realm, t *testing.T) {
	id := setupCircle(cur)

	payFullRound(cur, id)
	payoutAs(cur, aliceAddr, id)
	if got := TurnMember(id); got != bobAddr {
		t.Fatalf("turn should rotate to bob, got %s", got)
	}

	payFullRound(cur, id)
	payoutAs(cur, carolAddr, id)

	c := GetCircle(id)
	if len(c.Payouts) != 2 || c.Payouts[1].To != bobAddr {
		t.Fatalf("second payout should go to bob, got %+v", c.Payouts)
	}
	if c.Round != 2 {
		t.Fatalf("round should be 2, got %d", c.Round)
	}
}

func TestFullCycleCompletes(cur realm, t *testing.T) {
	id := setupCircle(cur)
	for r := 0; r < 3; r++ {
		payFullRound(cur, id)
		payoutAs(cur, aliceAddr, id)
	}
	c := GetCircle(id)
	if c.Status != StatusCompleted {
		t.Fatalf("circle should be completed, got %s", c.Status)
	}
	if len(c.Payouts) != 3 {
		t.Fatalf("expected 3 payouts, got %d", len(c.Payouts))
	}
}

func TestWrongAmountRejected(cur realm, t *testing.T) {
	id := setupCircle(cur)
	assertPanics(t, "wrong amount", func() {
		contributeAs(cur, aliceAddr, id, testContribution-1)
	})
	c := GetCircle(id)
	if c.PaidRound[0] {
		t.Fatalf("alice must not be marked paid after a rejected contribution")
	}
}

func TestNonMemberRejected(cur realm, t *testing.T) {
	id := setupCircle(cur)
	assertPanics(t, "non-member", func() {
		contributeAs(cur, daveAddr, id, testContribution)
	})
}

func TestDoubleContributionRejected(cur realm, t *testing.T) {
	id := setupCircle(cur)
	contributeAs(cur, aliceAddr, id, testContribution)
	assertPanics(t, "double contribution", func() {
		contributeAs(cur, aliceAddr, id, testContribution)
	})
}

func TestEarlyPayoutRejected(cur realm, t *testing.T) {
	id := setupCircle(cur)
	contributeAs(cur, aliceAddr, id, testContribution)
	contributeAs(cur, bobAddr, id, testContribution)
	// carol has not paid: payout must be refused.
	assertPanics(t, "early payout", func() {
		payoutAs(cur, aliceAddr, id)
	})
	c := GetCircle(id)
	if len(c.Payouts) != 0 || c.Round != 0 {
		t.Fatalf("no payout should be recorded, got %+v round %d", c.Payouts, c.Round)
	}
}

func TestJoinGuards(cur realm, t *testing.T) {
	resetState()
	id := createAs(cur, aliceAddr, "Guards", testContribution, 2)
	assertPanics(t, "duplicate join", func() {
		joinAs(cur, aliceAddr, id)
	})
	joinAs(cur, bobAddr, id) // fills the circle -> active
	assertPanics(t, "join active circle", func() {
		joinAs(cur, carolAddr, id)
	})
}

func TestRenderShowsState(cur realm, t *testing.T) {
	id := setupCircle(cur)
	contributeAs(cur, aliceAddr, id, testContribution)
	out := Render("circle/1")
	for _, want := range []string{"Market Women", "active", aliceAddr.String(), "paid this round"} {
		if !strings.Contains(out, want) {
			t.Fatalf("render missing %q in:\n%s", want, out)
		}
	}
	home := Render("")
	if !strings.Contains(home, "Market Women") {
		t.Fatalf("home render missing circle name:\n%s", home)
	}
}

// --- Collector's Notebook tests -------------------------------------------

func TestNotebookShowsOrderPaidStatusAndNext(cur realm, t *testing.T) {
	id := setupCircle(cur)
	contributeAs(cur, aliceAddr, id, testContribution) // only alice paid

	out := Render("notebook/1")
	for _, want := range []string{
		"Collector's Notebook",
		"Market Women",
		"1 of 3 members have paid this round",
		"PAID ✅",
		"awaiting payment",
		"receives this round's pot",
		"Next payout",
		"IWORA CIRCLE BOOK", // WhatsApp copy-paste block present
		"- PAID",
		"- awaiting payment",
		"Total contributed: 100000 ugnot",
		"Total paid out: 0 ugnot",
	} {
		if !strings.Contains(out, want) {
			t.Fatalf("notebook missing %q in:\n%s", want, out)
		}
	}
	// Members must appear in locked payout order: alice, bob, carol.
	ia := strings.Index(out, aliceAddr.String())
	ib := strings.Index(out, bobAddr.String())
	ic := strings.Index(out, carolAddr.String())
	if !(ia >= 0 && ia < ib && ib < ic) {
		t.Fatalf("notebook member order wrong: alice@%d bob@%d carol@%d\n%s", ia, ib, ic, out)
	}
	// Next recipient is alice (turn 1).
	next := Render("notebook/1")
	if !strings.Contains(next, "Next payout: **"+aliceAddr.String()+"**") {
		t.Fatalf("notebook next recipient should be alice:\n%s", next)
	}
}

func TestNotebookPayoutHistoryAndSeason(cur realm, t *testing.T) {
	id := setupCircle(cur)
	payFullRound(cur, id)
	payoutAs(cur, bobAddr, id) // round 1 pot -> alice

	out := Render("notebook/1")
	for _, want := range []string{
		"Payout history",
		"Round 1: 300000 ugnot → " + aliceAddr.String(),
		"Rounds completed: 1 of 3",
		"Total contributed: 300000 ugnot",
		"Total paid out: 300000 ugnot",
		"Next payout: **" + bobAddr.String() + "**", // rotated to bob
		"300000 ugnot to " + aliceAddr.String(),     // WhatsApp block history
	} {
		if !strings.Contains(out, want) {
			t.Fatalf("notebook missing %q in:\n%s", want, out)
		}
	}
}

func TestNotebookCompletedSeason(cur realm, t *testing.T) {
	id := setupCircle(cur)
	for r := 0; r < 3; r++ {
		payFullRound(cur, id)
		payoutAs(cur, aliceAddr, id)
	}
	out := Render("notebook/1")
	for _, want := range []string{
		"completed",
		"Nobody — the season is complete",
		"Rounds completed: 3 of 3",
		"Total contributed: 900000 ugnot",
		"Total paid out: 900000 ugnot",
	} {
		if !strings.Contains(out, want) {
			t.Fatalf("notebook missing %q in:\n%s", want, out)
		}
	}
}
