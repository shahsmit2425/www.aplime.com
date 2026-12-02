import test from "node:test";
import assert from "node:assert/strict";
import { actionSchema, type Project, type ProjectAction, type User } from "../src/shared/domain.js";
import { projectCapabilities, projectActionTypes } from "../src/shared/project-capabilities.js";
import { callActionSchema, callRequestSchema } from "../src/shared/meetings.js";
import { reviewInput } from "../src/shared/reviews.js";

// Adding a backend action requires an intentional native presentation decision.
const exhaustive: Record<Exclude<ProjectAction["type"], typeof projectActionTypes[number]>, never> = {};
void exhaustive;
const customer = { id: "customer", role: "customer" } as User;
const pro = { id: "pro", role: "pro" } as User;
const base = { customerId: customer.id, proId: pro.id, status: "booked", awardAccepted: false } as Project;

test("native capabilities preserve award and two-party completion rules", () => {
  assert.ok(projectCapabilities(base, pro).includes("accept_award"));
  assert.ok(!projectCapabilities(base, pro).includes("start"));
  assert.ok(!projectCapabilities(base, customer).includes("accept_award"));
  const work = { ...base, status: "in_progress", awardAccepted: true, completionRequested: true, completionRequestedBy: pro.id } as Project;
  assert.ok(projectCapabilities(work, customer).includes("confirm_completion"));
  assert.ok(!projectCapabilities(work, pro).includes("confirm_completion"));
  assert.ok(!projectCapabilities(work, { ...customer, id: "stranger" }).includes("confirm_completion"));
});

test("native capabilities hide stale proposals and distinguish archive/restore", () => {
  assert.ok(!projectCapabilities(base, customer).includes("respond_appointment"));
  const proposal = { ...base, proposedAt: "2027-01-02T15:00:00.000Z", proposedBy: customer.id };
  assert.ok(!projectCapabilities(proposal, customer).includes("respond_appointment"));
  assert.ok(projectCapabilities(proposal, pro).includes("respond_appointment"));
  const done = { ...base, status: "completed", awardAccepted: true } as Project;
  assert.ok(projectCapabilities(done, customer).includes("archive"));
  assert.ok(!projectCapabilities(done, customer).includes("restore"));
  assert.ok(!projectCapabilities(done, customer).includes("update_details"));
  assert.ok(projectCapabilities({ ...done, archived: true }, customer).includes("restore"));
  assert.ok(!projectCapabilities({ ...done, archived: true }, customer).includes("archive"));
});

test("native mutation contracts require versioned meetings and valid assessment estimates", () => {
  const assessment = { type: "quote", assessmentRequired: true, laborAmount: 0, materialsAmount: 0, estimatedDays: null, description: "Assess the work", exclusions: "", timeline: "", expiresAt: null };
  assert.ok(actionSchema.safeParse(assessment).success);
  assert.ok(!actionSchema.safeParse({ ...assessment, laborAmount: 100 }).success);
  assert.ok(!callActionSchema.safeParse({ type: "cancel" }).success);
  assert.ok(callActionSchema.safeParse({ type: "cancel", expectedVersion: 2 }).success);
  const instant = { id: "152d016d-4c22-4819-97ae-fc087be4e84d", projectId: "252d016d-4c22-4819-97ae-fc087be4e84d", proId: "pro", instant: true, mode: "video" };
  assert.ok(callRequestSchema.safeParse(instant).success);
  assert.ok(!callRequestSchema.safeParse({ ...instant, mode: "audio" }).success);
  assert.ok(reviewInput.safeParse({ rating: 5, body: "Completed as agreed", showName: false }).success);
  assert.ok(!reviewInput.safeParse({ rating: 5, body: "Completed", editable: true }).success);
});
