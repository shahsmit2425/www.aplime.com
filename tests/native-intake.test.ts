import test from "node:test";
import assert from "node:assert/strict";
import { projectSchema } from "../src/shared/domain.js";
import { categories, questionsFor } from "../src/shared/service-questionnaires.js";
import { contactInput } from "../src/shared/project-contact.js";

test("native form fields satisfy the shared project contract for every service", () => {
  for (const category of categories) {
    const payload = {
      title: "Project contract test", description: "A detailed project description",
      category, intake: Object.fromEntries(questionsFor(category).map(q => [q.id, q.options?.[0] ?? "Project details"])),
      placeId: "test-address", address: "Test address", propertyType: "home",
      urgency: "flexible", budgetMin: null, budgetMax: null,
      contactPhone: "+12025550123", contactConsent: false,
    };
    assert.equal(projectSchema.parse(payload).category, category);
    assert.equal(contactInput.parse(payload).contactConsent, false);
    assert.equal(contactInput.safeParse({ ...payload, contactConsent: undefined }).success, false);
  }
});
