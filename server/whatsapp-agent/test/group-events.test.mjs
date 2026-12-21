import test from "node:test";
import assert from "node:assert/strict";
import { normalizeParticipantUpdate } from "../src/group-events.mjs";

test("normalizes a participant join event", () => {
  const events = normalizeParticipantUpdate({
    groupId: "group-123",
    action: "add",
    participants: ["user-a"],
    observedAt: "2026-12-21T08:00:00.000Z",
  });
  assert.equal(events.length, 1);
  assert.equal(events[0].type, "member_joined");
  assert.equal(events[0].participantId, "user-a");
  assert.equal(events[0].groupId, "group-123");
});

test("normalizes multiple participants leaving", () => {
  const events = normalizeParticipantUpdate({
    groupId: "group-123",
    action: "remove",
    participants: ["user-a", "user-b"],
  });
  assert.deepEqual(events.map((event) => event.type), ["member_left", "member_left"]);
  assert.deepEqual(events.map((event) => event.participantId), ["user-a", "user-b"]);
});

test("ignores promotions and demotions as join/leave events", () => {
  assert.deepEqual(normalizeParticipantUpdate({
    groupId: "group-123",
    action: "promote",
    participants: ["user-a"],
  }), []);
});

test("ignores malformed or incomplete membership updates", () => {
  assert.deepEqual(normalizeParticipantUpdate(null), []);
  assert.deepEqual(normalizeParticipantUpdate({ action: "add", participants: ["user-a"] }), []);
  assert.deepEqual(normalizeParticipantUpdate({
    groupId: "group-123",
    action: "remove",
    participants: ["", null, 4],
  }), []);
});
