/** Normalize membership updates into audit-friendly events; no transport side effects. */
export function normalizeParticipantUpdate(update) {
  if (!update || typeof update !== "object") return [];
  const groupId = typeof update.groupId === "string" ? update.groupId.trim() : "";
  const action = update.action;
  if (!groupId || !["add", "remove", "promote", "demote"].includes(action)) return [];

  const participants = Array.isArray(update.participants) ? update.participants : [];
  const eventType = action === "add" ? "member_joined" : action === "remove" ? "member_left" : null;
  if (!eventType) return [];

  return participants
    .filter((id) => typeof id === "string" && id.trim().length > 0)
    .map((participantId) => Object.freeze({
      type: eventType,
      groupId,
      participantId: participantId.trim(),
      source: "participant_update",
      observedAt: typeof update.observedAt === "string" ? update.observedAt : null,
    }));
}
