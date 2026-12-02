import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { parse } from "yaml";

const workflow = (name: string) =>
  parse(readFileSync(new URL(`../.github/workflows/${name}.yml`, import.meta.url), "utf8"));

test("enabled push releases use SwiftUI even for native-only changes", () => {
  const release = workflow("release");
  assert.deepEqual(release.on.push.branches, ["development", "stagging", "main"]);
  assert.equal(release.jobs.ios.uses, "./.github/workflows/ios-native.yml");
  assert.equal(release.jobs.ios.with.upload_testflight, true);
  assert.equal(release.jobs.ios.secrets, "inherit");
  assert.match(release.jobs.ios.if, /ios-enabled == 'true'/);
  assert.match(release.jobs.ios.if, /!= 'pull_request'/);
  assert.doesNotMatch(release.jobs.ios.if, /outputs.mobile/);
  assert.deepEqual(release.jobs.ios.needs, ["validate", "web"]);
  assert.equal(release.jobs.ios.steps, undefined);
});

test("native reusable release gates TestFlight on simulator tests and uses native signing lane", () => {
  const native = workflow("ios-native");
  assert.ok(native.on.workflow_call);
  assert.equal(native.on.workflow_dispatch.inputs.upload_testflight.default, false);
  const job = native.jobs["native-ios"];
  assert.equal(job.if, "github.event_name != 'pull_request'");
  assert.match(job.environment, /github.ref_name/);
  const steps = job.steps as Array<{ name?: string; run?: string; if?: string; "working-directory"?: string }>;
  const testIndex = steps.findIndex((s) => s.run?.includes("xcodebuild test"));
  const uploadIndex = steps.findIndex((s) => s.run === "bundle exec fastlane beta");
  assert.ok(testIndex >= 0 && uploadIndex > testIndex);
  assert.equal(steps[uploadIndex]["working-directory"], "apps/ios");
  assert.equal(steps[uploadIndex].if, "inputs.upload_testflight");
  assert.ok(steps.some((s) => s.run?.includes("GITHUB_RUN_NUMBER * 100 + GITHUB_RUN_ATTEMPT")));
  assert.ok(steps.some((s) => s.run === "python3 apps/ios/prepare.py"));
  assert.ok(!steps.some((s) => /cap sync|pod install|build:web/.test(s.run || "")));
});
