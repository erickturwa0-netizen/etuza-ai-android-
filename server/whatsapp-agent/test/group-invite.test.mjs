import test from "node:test";
import assert from "node:assert/strict";
import { classifyDirectAddOutcome, planDirectParticipantAdds } from "../src/group-invite.mjs";

test("plans direct adds only and never enables invitation links", () => {
  const plan = planDirectParticipantAdds({
    groupId: "g1",
    participantIds: ["user-a", "user-b"],
    policyDecision: { decision: "ready_after_approval" },
  });
  assert.equal(plan.method, "direct_add_only");
  assert.equal(plan.invitationLinksEnabled, false);
  assert.deepEqual(plan.items.map((item) => item.fallback), ["none", "none"]);
});

test("blocks direct add when owner approval or policy gate is missing", () => {
  const plan = planDirectParticipantAdds({
    groupId: "g1",
    participantIds: ["user-a"],
    policyDecision: { decision: "approval_required", reason: "owner_confirmation_required" },
  });
  assert.equal(plan.status, "blocked");
  assert.equal(plan.items.length, 0);
});

test("privacy-restricted participant is skipped without an invite link", () => {
  const result = classifyDirectAddOutcome({
    participantId: "user-a",
    outcome: "privacy_restricted",
  });
  assert.equal(result.status, "privacy_restricted");
  assert.equal(result.nextAction, "skip_without_invitation_link");
  assert.equal(result.invitationLink, null);
});

test("successful direct add is recorded", () => {
  const result = classifyDirectAddOutcome({ participantId: "user-a", outcome: "added" });
  assert.equal(result.status, "added");
  assert.equal(result.nextAction, "record_added");
});

test("unknown adapter result is a failure and still has no invite link", () => {
  const result = classifyDirectAddOutcome({ participantId: "user-a", outcome: "unexpected" });
  assert.equal(result.status, "failed");
  assert.equal(result.invitationLink, null);
});
