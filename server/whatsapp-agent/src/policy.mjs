/** Mock-first policy gate. No WhatsApp/Baileys transport is included. */
export const GROUP_ACTIONS = Object.freeze({
  ADD_PARTICIPANT: "add_participant",
  REMOVE_PARTICIPANT: "remove_participant",
  SET_GROUP_NAME: "set_group_name",
  SET_GROUP_DESCRIPTION: "set_group_description",
  SET_ANNOUNCEMENT_ONLY: "set_announcement_only",
  SET_INFO_EDIT_ADMINS_ONLY: "set_info_edit_admins_only",
});

export function createPolicyContext({ mockMode = true, emergencyStop = false, ownerApproval = false, groupAllowlisted = false, botIsAdmin = false } = {}) {
  return Object.freeze({ mockMode, emergencyStop, ownerApproval, groupAllowlisted, botIsAdmin });
}

/** Returns a decision only; it never performs an action. */
export function evaluateGroupAction(action, context) {
  if (!Object.values(GROUP_ACTIONS).includes(action)) return { decision: "deny", reason: "unknown_action" };
  if (context.emergencyStop) return { decision: "deny", reason: "emergency_stop_enabled" };
  if (!context.groupAllowlisted) return { decision: "deny", reason: "group_not_allowlisted" };
  if (!context.botIsAdmin) return { decision: "deny", reason: "bot_must_be_group_admin" };
  if (!context.ownerApproval) return { decision: "approval_required", reason: "owner_confirmation_required" };
  if (context.mockMode) return { decision: "simulate", reason: "mock_mode_no_live_whatsapp_actions" };
  return { decision: "ready_after_approval", reason: "policy_checks_passed_transport_not_invoked" };
}

export function createAuditEvent({ action, groupId, actor = "etuza-ai", decision, reason, createdAt = new Date().toISOString() }) {
  if (!action || !groupId || !decision || !reason) throw new TypeError("action, groupId, decision and reason are required");
  return Object.freeze({ action, groupId, actor, decision, reason, createdAt });
}
