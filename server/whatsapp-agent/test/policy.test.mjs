import test from "node:test";
import assert from "node:assert/strict";
import { GROUP_ACTIONS, createAuditEvent, createPolicyContext, evaluateGroupAction } from "../src/policy.mjs";

test("group mutations require owner approval", () => {
  const ctx = createPolicyContext({ groupAllowlisted: true, botIsAdmin: true });
  assert.equal(evaluateGroupAction(GROUP_ACTIONS.SET_GROUP_NAME, ctx).decision, "approval_required");
});

test("approved mutation remains simulation-only in mock mode", () => {
  const ctx = createPolicyContext({ ownerApproval: true, groupAllowlisted: true, botIsAdmin: true });
  assert.equal(evaluateGroupAction(GROUP_ACTIONS.SET_ANNOUNCEMENT_ONLY, ctx).decision, "simulate");
});

test("emergency stop denies actions", () => {
  const ctx = createPolicyContext({ emergencyStop: true, ownerApproval: true, groupAllowlisted: true, botIsAdmin: true });
  assert.equal(evaluateGroupAction(GROUP_ACTIONS.REMOVE_PARTICIPANT, ctx).reason, "emergency_stop_enabled");
});

test("non-admin bot cannot mutate a group", () => {
  const ctx = createPolicyContext({ ownerApproval: true, groupAllowlisted: true });
  assert.equal(evaluateGroupAction(GROUP_ACTIONS.SET_GROUP_DESCRIPTION, ctx).reason, "bot_must_be_group_admin");
});

test("unknown action is denied", () => {
  assert.equal(evaluateGroupAction("delete_entire_group", createPolicyContext()).decision, "deny");
});

test("audit event validates required fields", () => {
  const event = createAuditEvent({ action: GROUP_ACTIONS.REMOVE_PARTICIPANT, groupId: "mock-group", decision: "approval_required", reason: "owner_confirmation_required" });
  assert.equal(event.decision, "approval_required");
  assert.throws(() => createAuditEvent({ action: "x" }), TypeError);
});
