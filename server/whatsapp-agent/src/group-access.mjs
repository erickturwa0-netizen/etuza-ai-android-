/** Plan group access for mock-first WhatsApp group selection. No network calls. */
export function planGroupAccess({ groupId, linkedAccountId, groupMemberIds = [], botIdentityMode = "same_account", botIdentityId = linkedAccountId, botMemberIds = [] }) {
  if (typeof groupId !== "string" || !groupId.trim()) {
    return { status: "invalid", reason: "group_id_required" };
  }
  if (botIdentityMode === "same_account") {
    if (!linkedAccountId) return { status: "invalid", reason: "linked_account_id_required" };
    if (groupMemberIds.includes(linkedAccountId)) {
      return {
        status: "already_member",
        groupId,
        identityId: linkedAccountId,
        role: "unverified",
        nextStep: "fetch_live_group_metadata_and_verify_role",
      };
    }
    return {
      status: "admin_invitation_required",
      groupId,
      identityId: linkedAccountId,
      nextStep: "existing_group_admin_must_invite_linked_account",
    };
  }
  if (botIdentityMode === "separate_bot_account") {
    if (!botIdentityId) return { status: "invalid", reason: "bot_identity_id_required" };
    if (!botMemberIds.includes(botIdentityId)) {
      return {
        status: "admin_invitation_required",
        groupId,
        identityId: botIdentityId,
        nextStep: "existing_group_admin_must_invite_bot_account",
      };
    }
    return {
      status: "member_admin_promotion_required",
      groupId,
      identityId: botIdentityId,
      nextStep: "existing_group_admin_must_promote_bot_then_role_must_be_verified",
    };
  }
  return { status: "invalid", reason: "unsupported_bot_identity_mode" };
}
