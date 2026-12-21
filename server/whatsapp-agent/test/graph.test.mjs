import test from "node:test";
import assert from "node:assert/strict";
import { Command } from "@langchain/langgraph";
import { createWhatsAppGroupAgentGraph } from "../src/graph.mjs";

test("LangGraph blocks an action when the group is not allowlisted", async () => {
  const graph = createWhatsAppGroupAgentGraph();
  const result = await graph.invoke({
    action: "set_group_name",
    groupId: "group-1",
    policyContext: { groupAllowlisted: false, botIsAdmin: true, ownerApproval: true, mockMode: false },
  }, { configurable: { thread_id: "blocked-test" } });
  assert.equal(result.status, "blocked");
  assert.equal(result.policyDecision.reason, "group_not_allowlisted");
});

test("LangGraph pauses for explicit owner approval", async () => {
  const graph = createWhatsAppGroupAgentGraph();
  const config = { configurable: { thread_id: "approval-test" } };
  const pending = await graph.invoke({
    action: "set_group_name",
    groupId: "group-1",
    policyContext: { groupAllowlisted: true, botIsAdmin: true, ownerApproval: false, mockMode: false },
  }, config);
  assert.equal(pending.status, "awaiting_approval");
  assert.equal(pending.__interrupt__.length, 1);
});

test("approved action does not execute without a live transport", async () => {
  const graph = createWhatsAppGroupAgentGraph();
  const config = { configurable: { thread_id: "approved-test" } };
  await graph.invoke({
    action: "set_group_name",
    groupId: "group-1",
    policyContext: { groupAllowlisted: true, botIsAdmin: true, ownerApproval: false, mockMode: false },
  }, config);
  const resumed = await graph.invoke(new Command({ resume: true }), config);
  assert.equal(resumed.status, "approved_transport_not_connected");
});
