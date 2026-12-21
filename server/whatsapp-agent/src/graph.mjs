import { Annotation, END, MemorySaver, START, StateGraph, interrupt } from "@langchain/langgraph";
import { evaluateGroupAction } from "./policy.mjs";

const AgentState = Annotation.Root({
  action: Annotation(),
  groupId: Annotation(),
  policyContext: Annotation(),
  policyDecision: Annotation(),
  approvalDecision: Annotation(),
  status: Annotation(),
});

/**
 * LangGraph orchestration for the WhatsApp group agent.
 * This graph enforces approval and policy, but deliberately has no live
 * WhatsApp transport. Approved actions therefore stop at a safe boundary.
 */
export function createWhatsAppGroupAgentGraph({ checkpointer = new MemorySaver() } = {}) {
  return new StateGraph(AgentState)
    .addNode("policy", (state) => {
      const decision = evaluateGroupAction(state.action, state.policyContext ?? {});
      const status = decision.decision === "deny"
        ? "blocked"
        : decision.decision === "approval_required"
          ? "awaiting_approval"
          : decision.decision === "simulate"
            ? "simulated"
            : "transport_not_connected";
      return { policyDecision: decision, status };
    })
    .addNode("owner_approval", () => {
      const approved = interrupt({
        type: "whatsapp_group_action_approval",
        message: "Owner approval is required before this group action can continue.",
      });
      return {
        approvalDecision: approved === true,
        status: approved === true ? "approved_transport_not_connected" : "rejected",
      };
    })
    .addConditionalEdges("policy", (state) =>
      state.policyDecision?.decision === "approval_required" ? "owner_approval" : END
    )
    .addEdge(START, "policy")
    .addEdge("owner_approval", END)
    .compile({ checkpointer });
}
