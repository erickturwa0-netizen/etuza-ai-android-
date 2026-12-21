/**
 * Direct-add-only participant workflow.
 * The transport must normalize WhatsApp's response; this module never creates,
 * fetches, or sends group invitation links.
 */
export const DIRECT_ADD_OUTCOMES = Object.freeze({
  ADDED: "added",
  PRIVACY_RESTRICTED: "privacy_restricted",
  FAILED: "failed",
});

export function planDirectParticipantAdds({ groupId, participantIds, policyDecision }) {
  if (typeof groupId !== "string" || !groupId.trim()) {
    return { status: "invalid", reason: "group_id_required", items: [] };
  }
  if (!Array.isArray(participantIds) || participantIds.length === 0) {
    return { status: "invalid", reason: "participants_required", items: [] };
  }
  if (!policyDecision || !["ready_after_approval", "simulate"].includes(policyDecision.decision)) {
    return { status: "blocked", reason: policyDecision?.reason ?? "policy_check_required", items: [] };
  }

  return {
    status: policyDecision.decision === "simulate" ? "simulation" : "ready",
    groupId,
    method: "direct_add_only",
    invitationLinksEnabled: false,
    items: participantIds
      .filter((id) => typeof id === "string" && id.trim())
      .map((participantId) => ({
        participantId: participantId.trim(),
        action: "attempt_direct_add",
        fallback: "none",
      })),
  };
}

/** Normalize adapter outcomes. Privacy-restricted members are skipped, never sent a link. */
export function classifyDirectAddOutcome({ participantId, outcome }) {
  if (typeof participantId !== "string" || !participantId.trim()) {
    throw new TypeError("participantId is required");
  }
  const normalized = outcome === DIRECT_ADD_OUTCOMES.ADDED
    ? DIRECT_ADD_OUTCOMES.ADDED
    : outcome === DIRECT_ADD_OUTCOMES.PRIVACY_RESTRICTED
      ? DIRECT_ADD_OUTCOMES.PRIVACY_RESTRICTED
      : DIRECT_ADD_OUTCOMES.FAILED;

  return Object.freeze({
    participantId: participantId.trim(),
    status: normalized,
    nextAction: normalized === DIRECT_ADD_OUTCOMES.ADDED
      ? "record_added"
      : normalized === DIRECT_ADD_OUTCOMES.PRIVACY_RESTRICTED
        ? "skip_without_invitation_link"
        : "record_failure_no_invitation_link",
    invitationLink: null,
  });
}
