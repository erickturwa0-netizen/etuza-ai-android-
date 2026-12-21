import test from "node:test";
import assert from "node:assert/strict";
import { planGroupAccess } from "../src/group-access.mjs";

test("same linked identity already in target group is not a second bot member", () => {
  const plan = planGroupAccess({
    groupId: "g1",
    linkedAccountId: "me",
    groupMemberIds: ["me", "friend"],
  });
  assert.equal(plan.status, "already_member");
  assert.equal(plan.nextStep, "fetch_live_group_metadata_and_verify_role");
});

test("same linked identity not in group requires an existing admin invitation", () => {
  const plan = planGroupAccess({
    groupId: "g1",
    linkedAccountId: "me",
    groupMemberIds: ["friend"],
  });
  assert.equal(plan.status, "admin_invitation_required");
});

test("separate bot account requires invitation then admin promotion", () => {
  const plan = planGroupAccess({
    groupId: "g1",
    linkedAccountId: "owner",
    botIdentityMode: "separate_bot_account",
    botIdentityId: "bot-number",
    botMemberIds: ["bot-number"],
  });
  assert.equal(plan.status, "member_admin_promotion_required");
  assert.match(plan.nextStep, /existing_group_admin/);
});

test("does not claim bot is admin after promotion request", () => {
  const plan = planGroupAccess({
    groupId: "g1",
    botIdentityMode: "separate_bot_account",
    botIdentityId: "bot-number",
    botMemberIds: ["bot-number"],
  });
  assert.equal(plan.role, undefined);
});

test("rejects missing group and unsupported identity mode", () => {
  assert.equal(planGroupAccess({ groupId: "" }).status, "invalid");
  assert.equal(planGroupAccess({ groupId: "g1", botIdentityMode: "unknown" }).reason, "unsupported_bot_identity_mode");
});
