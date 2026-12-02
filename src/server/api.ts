import type pg from "pg";
import { projectCapabilities } from "../shared/project-capabilities.js";
import { assertNotPaused } from "./platform-settings.js";
import { publicFeedback } from "./feedback.js";
import { checkAuthenticatedLimit } from "./abuse-limits.js";
import { reviewImages } from "./review-images.js";
import { pushRouter } from "./push.js";
import { projectContacts } from "./project-contacts.js";
import { categories, questionsFor } from "../shared/service-questionnaires.js";
import { contactInput } from "../shared/project-contact.js";
import {
  reviewInput,
  reviewSorts,
  reviewerDisplayName,
} from "../shared/reviews.js";
import { publicReviews, submitReviewReply } from "./reviews.js";
import { guardCreation } from "./abuse-limits.js";
import { publicIntake } from "./public-intake.js";
import { projectDrafts } from "./project-drafts.js";
import { realtimeTicket } from "./realtime.js";
import { cachedValue, redis } from "./redis.js";
import {
  decideReview,
  preservePublication,
  publishContact,
  requeueReview,
} from "./business-publication.js";
import { callMeetings } from "./call-meetings.js";
import {
  assertProjectQuota,
  assertMessageQuota,
  assertSupportRequestQuota,
} from "./quotas.js";
import { projectImages } from "./project-images.js";
import { identityVerification } from "./identity-verification.js";
import { adminConsole } from "./admin-console.js";
import { supportRouter } from "./support.js";
import { preferencesSchema } from "../shared/preferences.js";
import { hasBusinessBranding } from "../shared/business-images.js";
import { liveContactKeys, businessFields } from "../shared/business.js";
import {
  recordProjectActivity,
  readProjectActivity,
  notifyProjectMembers,
  notifyMatchingProfessionals,
} from "./project-events.js";
import {
  autocompleteAddress,
  locateAddress,
  assertServiceArea,
} from "./integrations/address.js";
import {
  assertIndependentParties,
  assertMatch,
  isOpenLead,
} from "./matching.js";
import { assertAppointment } from "./scheduling.js";
import { businessImages, publicBusinessImages } from "./business-images.js";
import { notificationStream } from "./notification-stream.js";
import { discussions, ensurePairConversation } from "./discussions.js";
import { subscriptions } from "./subscriptions.js";
import { Router, json, type Request } from "express";
import { randomUUID, createHash } from "node:crypto";
import { previousProjectRequest } from "./project-retries.js";
import { z } from "zod";
import {
  signupSchema,
  profileSchema,
  projectSchema,
  actionSchema,
  isMember,
  assertFuture,
  type User,
  type Project,
} from "../shared/domain.js";
import { pool, camel, transaction } from "./db/index.js";
import { assertAdmin } from "./admin-policy.js";
import rateLimit from "express-rate-limit";
import {
  verifyToken,
  deleteFirebaseUser,
  revokeUserSessions,
  requireEmailVerification,
} from "./integrations/firebase.js";
import { clearTokenCache } from "./token-cache.js";
import {
  assertRecentSignIn,
  deleteAccountData,
  exportAccountData,
} from "./account-data.js";
import { env, publicConfig } from "./config.js";
import { fail } from "./errors.js";
import {
  notifyAdministrators,
  publicProfiles,
  workspace,
  getProject,
  notify,
  audit,
} from "./repository.js";
import { projectAction } from "./projects.js";
import { stripe } from "./integrations/stripe.js";
import { downloadUrl, imageUrl, removeObject } from "./integrations/storage.js";
import { locate } from "./integrations/maps.js";
import { distributedLimiter } from "./integrations/redis.js";
declare global {
  namespace Express {
    interface Request {
      account: User;
      identity: {
        uid: string;
        email: string;
        admin?: boolean;
        authTime?: number;
      };
    }
  }
}
type AuthRequest = Request;
export const api = Router();
api.use("/feedback", publicFeedback);
api.use(publicBusinessImages);
api.use("/intake/locations", publicIntake);
api.get("/config", (_q, r) => r.json(publicConfig));
// Public, static questionnaire metadata only. Anonymous address lookups retain
// their existing quotas; publishing and image uploads still require an account.
api.get("/intake/form", (_q, r) => {
  r.set("Cache-Control", "public, max-age=3600");
  r.json(categories.map((category) => ({ category, questions: questionsFor(category) })));
});
const PUBLIC_PROFILE_TTL_MS = 30_000;
const publicProfileMemo = new Map<
  string,
  { at: number; value: Awaited<ReturnType<typeof publicProfiles>> }
>();
async function cachedPublicProfiles(id?: string) {
  // Do not stack local and shared TTLs: publication changes must age out in 30s.
  if (redis?.isReady)
    return cachedValue("profiles:" + (id || "all"), 30, () =>
      publicProfiles(id),
    );
  const key = id ?? "";
  const hit = publicProfileMemo.get(key);
  if (hit && Date.now() - hit.at < PUBLIC_PROFILE_TTL_MS) return hit.value;
  const value = await publicProfiles(id);
  if (publicProfileMemo.size >= 500) publicProfileMemo.clear();
  publicProfileMemo.set(key, { at: Date.now(), value });
  return value;
}
const publicListCache = "public, max-age=15, stale-while-revalidate=30";
api.get("/professionals/:id/reviews", async (q, r) => {
  const id = z.string().min(1).max(128).parse(q.params.id);
  const offset = z.coerce
    .number()
    .int()
    .min(0)
    .max(10000)
    .default(0)
    .parse(q.query.offset);
  const sort = z.enum(reviewSorts).default("newest").parse(q.query.sort);
  if (!(await cachedPublicProfiles(id)).length)
    fail(404, "Business profile not available.");
  r.set("Cache-Control", "no-store").json(
    await publicReviews(id, offset, sort),
  );
});
api.get("/professionals/:id", async (q, r) => {
  const value = await cachedPublicProfiles(String(q.params.id));
  r.set("Cache-Control", publicListCache).json(value);
});
api.get("/professionals", async (_q, r) => {
  const value = await cachedPublicProfiles();
  r.set("Cache-Control", publicListCache).json(value);
});
api.get("/health", async (_q, r) => {
  if (!env.DATABASE_URL)
    return r
      .status(503)
      .json({ ok: false, reason: "Database configuration required" });
  await pool.query("SELECT 1");
  r.json({
    ok: true,
    environment: env.APP_ENV,
    release: env.RENDER_GIT_COMMIT,
  });
});
api.use(json({ limit: "64kb" }));
api.use(async (req, res, next) => {
  const token = req.headers.authorization?.match(/^Bearer (.+)$/)?.[1];
  if (!token) fail(401, "Sign in to continue.");
  const decoded = await verifyToken(token);
  const q = req as AuthRequest;
  q.identity = {
    uid: decoded.uid,
    email: decoded.email!,
    admin: decoded.admin === true,
    authTime: decoded.auth_time,
  };
  if (distributedLimiter) {
    await checkAuthenticatedLimit(
      distributedLimiter,
      decoded.uid,
      req.method === "GET" && req.path === "/workspace",
    );
  }
  const record = (
    await pool.query("SELECT * FROM users WHERE id=$1", [decoded.uid])
  ).rows[0];
  if (record?.deleted_at) {
    clearTokenCache();
    void deleteFirebaseUser(decoded.uid).catch(() => {
      console.error("Deleted-account sign-in cleanup failed");
    });
    fail(403, "This account was deleted.");
  }
  if (
    record?.sessions_revoked_at &&
    decoded.auth_time * 1000 <= new Date(record.sessions_revoked_at).getTime()
  )
    fail(401, "Your sessions were signed out. Please sign in again.");
  if (record?.suspended_at && record.role !== "admin")
    fail(
      403,
      "This account is suspended." +
        (env.SUPPORT_EMAIL ? ` Contact ${env.SUPPORT_EMAIL} for help.` : ""),
    );
  if (record) {
    q.account = camel<User>(record);
  }
  if (
    /^\/admin(?:\/|$)/i.test(req.path) ||
    q.account?.role === "admin" ||
    q.identity.admin
  ) {
    assertAdmin(
      decoded,
      q.account,
      env.ADMIN_ALLOWED_UIDS.split(",")
        .map((x) => x.trim())
        .filter(Boolean),
    );
    if (!/^\/admin(?:\/|$)/i.test(req.path))
      fail(403, "Use the separate administrator application.");
  }
  next();
});
api.post("/account", async (req, res) => {
  const q = req as AuthRequest;
  const data = signupSchema.parse(q.body);
  if (q.account) return res.json(q.account);
  await assertNotPaused("pauseRegistrations");
  await guardCreation("signup", req);
  await transaction(async (c) => {
    const created = await c.query(
      "INSERT INTO users(id,email,name,role) VALUES($1,$2,$3,$4) ON CONFLICT(id) DO NOTHING RETURNING id",
      [q.identity.uid, q.identity.email, data.name, data.role],
    );
    if (created.rowCount)
      await notify(
        c,
        q.identity.uid,
        "Welcome to Aplime",
        data.role === "pro"
          ? "Complete your business profile, identity verification, and subscription to respond to opportunities."
          : "Create a project or find a professional to get started.",
        { page: data.role === "pro" ? "profile" : "dashboard" },
      );
  });
  res.status(201).json({ ok: true });
});
api.use((req, _res, next) => {
  if (!(req as AuthRequest).account) fail(428, "Complete your account setup.");
  next();
});
api.get("/notifications/stream", notificationStream);
api.use("/push", pushRouter);
api.post("/realtime/ticket", realtimeTicket);
api.use(reviewImages);
api.use(projectContacts);
api.use("/subscription", subscriptions);
api.use("/support", supportRouter(false));
api.get("/workspace", async (q, r) => {
  const result = await workspace((q as AuthRequest).account);
  const decorate = (project: Project) => ({ ...project, allowedActions: projectCapabilities(project, result.user) });
  r.json({ ...result, projects: result.projects.map(decorate), leads: result.leads.map(decorate) });
});
// Native intake uses the same service questions as the website and validator.
api.get("/project-form", (_req, res) => {
  res.json(categories.map((category) => ({ category, questions: questionsFor(category) })));
});
api.get("/business-form", (_req, res) => res.json({ categories, fields: businessFields }));
api.get("/locations/autocomplete", async (req, res) => {
  const q = z
    .object({
      q: z.string().trim().min(3).max(200),
      sessionToken: z.string().uuid(),
    })
    .parse(req.query);
  res.json(await autocompleteAddress(q.q, q.sessionToken));
});
api.get("/locations/details", async (req, res) => {
  const q = z
    .object({
      placeId: z.string().min(3).max(300),
      sessionToken: z.string().uuid(),
    })
    .parse(req.query);
  res.json(await locateAddress(q.placeId, q.sessionToken));
});
api.put("/profile/preferences", async (req, res) => {
  if (req.account.role !== "pro") fail(403, "Professional account required.");
  const p = preferencesSchema.parse(req.body);
  await transaction(async (c) => {
    const updated = await c.query(
      "UPDATE profiles SET service_categories=$2,service_radius_miles=$3,available=$4,weekly_hours=$5,time_zone=$6,availability=$7 WHERE id=$1 RETURNING id",
      [
        req.account.id,
        JSON.stringify([...new Set(p.serviceCategories)]),
        p.serviceRadiusMiles,
        p.available,
        JSON.stringify(p.weeklyHours),
        p.timeZone,
        JSON.stringify(Object.keys(p.weeklyHours)),
      ],
    );
    if (!updated.rowCount) fail(409, "Save your business profile first.");
    await notify(
      c,
      req.account.id,
      "Preferences updated",
      "Your project matches and published hours now use your saved preferences.",
      { page: "availability" },
    );
  });
  res.json({ ok: true });
});
api.put("/account/language", async (req, res) => {
  const { language } = z
    .object({ language: z.literal("en") })
    .strict()
    .parse(req.body);
  await pool.query(
    "UPDATE users SET settings=settings || jsonb_build_object('language',$2::text) WHERE id=$1",
    [req.account.id, language],
  );
  res.json({ ok: true });
});
api.put("/account", async (req, res) => {
  const q = req as AuthRequest;
  const data = z
    .object({
      name: z.string().trim().min(1).max(80),
      emailAlerts: z.boolean(),
      emailCategories: z
        .object({
          projects: z.boolean(),
          messages: z.boolean(),
          meetings: z.boolean(),
          business: z.boolean(),
          reviews: z.boolean(),
          support: z.boolean(),
        })
        .strict()
        .optional(),
    })
    .strict()
    .parse(q.body);
  await pool.query(
    "UPDATE users SET name=$2,settings=settings || $3::jsonb WHERE id=$1",
    [
      q.account.id,
      data.name,
      JSON.stringify({
        emailAlerts: data.emailAlerts,
        ...(data.emailCategories
          ? { emailCategories: data.emailCategories }
          : {}),
      }),
    ],
  );
  res.json({ ok: true });
});
const exportLimiter = rateLimit({
  windowMs: 3_600_000,
  limit: 5,
  keyGenerator: (req) => (req as AuthRequest).account.id,
  standardHeaders: "draft-8",
  legacyHeaders: false,
  validate: { keyGeneratorIpFallback: false },
  message: { error: "Data exports are limited. Try again later." },
});
api.get("/account/export", exportLimiter, async (req, res) => {
  const q = req as AuthRequest;
  if (q.account.role === "admin") fail(403, "Use the administrator tools.");
  assertRecentSignIn(q.identity.authTime);
  const data = await exportAccountData(q.account.id);
  res
    .set(
      "Content-Disposition",
      'attachment; filename="aplime-account-data.json"',
    )
    .json(data);
});
api.post("/account/revoke-sessions", async (req, res) => {
  assertRecentSignIn(req.identity.authTime);
  await revokeUserSessions(req.account.id);
  await pool.query(
    "UPDATE users SET sessions_revoked_at=to_timestamp($2) WHERE id=$1",
    [req.account.id, Math.floor(Date.now() / 1000)],
  );
  clearTokenCache();
  await transaction((c) =>
    notify(
      c,
      req.account.id,
      "All devices signed out",
      "You signed out of all devices. Sign in again to continue. If you did not request this, reset your password.",
      { page: "settings" },
    ),
  );
  res.json({ ok: true });
});
// After a password change every device is signed out, and the new password
// only signs in once the emailed verification link has been opened.
api.post("/account/password-changed", async (req, res) => {
  assertRecentSignIn(req.identity.authTime);
  await requireEmailVerification(req.account.id);
  await revokeUserSessions(req.account.id);
  await pool.query(
    "UPDATE users SET sessions_revoked_at=to_timestamp($2) WHERE id=$1",
    [req.account.id, Math.floor(Date.now() / 1000)],
  );
  clearTokenCache();
  await transaction((c) =>
    notify(
      c,
      req.account.id,
      "Password changed",
      "Your password was changed and all devices were signed out. Verify your email, then sign in with the new password. If this was not you, reset your password.",
      { page: "settings" },
    ),
  );
  res.json({ ok: true });
});
api.post("/account/delete", async (req, res) => {
  const q = req as AuthRequest;
  z.object({ confirm: z.literal("DELETE") })
    .strict()
    .parse(q.body);
  assertRecentSignIn(q.identity.authTime);
  await deleteAccountData(q.account.id);
  clearTokenCache();
  try {
    await deleteFirebaseUser(q.account.id);
  } catch {
    console.error("Deleted-account sign-in removal failed; will retry on use");
  }
  res.json({ ok: true });
});
// Stable stringify so jsonb key reordering never looks like an edit.
const canonical = (value: unknown): string =>
  JSON.stringify(value, (_key, v) =>
    v && typeof v === "object" && !Array.isArray(v)
      ? Object.fromEntries(
          Object.entries(v as Record<string, unknown>).sort(([a], [b]) =>
            a.localeCompare(b),
          ),
        )
      : v,
  );
api.put("/profile", async (req, res) => {
  const q = req as AuthRequest;
  if (q.account.role !== "pro") fail(403, "Professional account required.");
  const p = profileSchema.parse(q.body);
  const location = await locateAddress(p.placeId);
  if (!location) fail(400, "Select a complete street address.");
  await transaction(async (c) => {
    const existing = (
      await c.query("SELECT * FROM profiles WHERE id=$1 FOR UPDATE", [
        q.account.id,
      ])
    ).rows[0];
    await preservePublication(c, q.account.id);
    // Customer-facing listing content needs review; availability, schedule,
    // service radius and contact details never send a business back to review.
    const reviewed = (details?: Record<string, unknown> | null) =>
      canonical(
        Object.fromEntries(
          Object.entries(details ?? {}).filter(
            ([key]) => !liveContactKeys.includes(key),
          ),
        ),
      );
    const material =
      !existing ||
      existing.business !== p.business ||
      existing.category !== p.category ||
      existing.bio !== p.bio ||
      Number(existing.rate) !== p.rate ||
      existing.place_id !== location.placeId ||
      reviewed(existing.details) !== reviewed(p.details);
    await c.query(
      "INSERT INTO profiles(id,business,category,bio,zip,rate,available,availability,details,service_radius_miles,latitude,longitude,address,place_id,service_categories) VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,jsonb_build_array($3::text)) ON CONFLICT(id) DO UPDATE SET business=$2,category=$3,bio=$4,zip=$5,rate=$6,available=$7,availability=$8,details=$9,service_radius_miles=$10,latitude=$11,longitude=$12,address=$13,place_id=$14",
      [
        q.account.id,
        p.business,
        p.category,
        p.bio,
        location.zip,
        p.rate,
        p.available,
        JSON.stringify(p.availability),
        JSON.stringify(p.details),
        p.serviceRadiusMiles,
        location.lat,
        location.lng,
        location.label,
        location.placeId,
      ],
    );
    await publishContact(c, q.account.id);
    const business = material && (await requeueReview(c, q.account.id));
    if (business)
      await notifyAdministrators(
        c,
        "Listed business profile updated",
        business +
          " changed its live listing. Review the updates in the administrator console.",
      );
  });
  res.json({ ok: true });
});
api.post("/profile/submit-review", async (req, res) => {
  const q = req as AuthRequest;
  if (q.account.role !== "pro") fail(403, "Professional account required.");
  await transaction(async (c) => {
    const profile = (
      await c.query(
        "SELECT p.*,COALESCE(array_agg(i.slot) FILTER (WHERE i.slot IS NOT NULL),ARRAY[]::text[]) AS ready_slots FROM profiles p LEFT JOIN business_images i ON i.profile_id=p.id AND i.status='ready' WHERE p.id=$1 GROUP BY p.id",
        [q.account.id],
      )
    ).rows[0];
    if (!profile) fail(409, "Save your business details first.");
    if (!profile.verified) fail(409, "Complete identity verification first.");
    if (!hasBusinessBranding(profile.ready_slots))
      fail(409, "Add your business logo and advertising image before review.");
    if (profile.review_status === "pending")
      fail(409, "Your business profile is already under review.");
    if (profile.review_status === "approved")
      fail(409, "Your business profile is already approved.");
    await c.query(
      "UPDATE profiles SET review_status='pending',review_note=NULL,submitted_at=now() WHERE id=$1",
      [q.account.id],
    );
    await notifyAdministrators(
      c,
      "Business profile ready for review",
      profile.business + " submitted its marketplace listing.",
    );
    await notify(
      c,
      q.account.id,
      "Business profile submitted for review",
      "Your business profile is under review. We will notify you when a decision is available.",
      { page: "profile" },
    );
    await audit(c, q.account.id, "submit_profile_review", q.account.id);
  });
  res.json({ ok: true });
});
api.use("/profile/images", businessImages);
api.use(discussions);
api.use(callMeetings);
api.use(projectImages);
api.use(projectDrafts);
api.post("/projects", async (req, res) => {
  const q = req as AuthRequest;
  if (q.account.role !== "customer") fail(403, "Customer account required.");
  await assertNotPaused("pauseProjectSubmissions");
  const { clientKey, expectedZip, ...payload } = z
    .object({
      clientKey: z.string().uuid().optional(),
      expectedZip: z
        .string()
        .regex(/^\d{5}$/)
        .optional(),
    })
    .passthrough()
    .parse(q.body);
  const p = projectSchema.parse(payload);
  const contact = contactInput.parse(p);
  await guardCreation("project", req);
  const fingerprint = createHash("sha256").update(canonical(p)).digest("hex");
  assertFuture(p.scheduledAt);
  const location = await locateAddress(p.placeId);
  if (!location) fail(400, "Select a complete street address.");
  assertServiceArea(location);
  if (expectedZip && expectedZip !== location.zip)
    fail(
      400,
      "The service address does not match your starting ZIP. Update your ZIP or address before publishing.",
    );
  let id: string = randomUUID();
  await transaction(async (c) => {
    const previous = await previousProjectRequest(
      c,
      q.account.id,
      clientKey,
      fingerprint,
    );
    if (previous) {
      id = previous;
      return;
    }
    await assertProjectQuota(c, q.account.id);
    await c.query(
      "INSERT INTO projects(id,customer_id,pro_id,title,description,category,zip,scheduled_at,intake,urgency,property_type,budget_min,budget_max,latitude,longitude,address,place_id,address_unit) VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17,$18)",
      [
        id,
        q.account.id,
        p.proId,
        p.title,
        p.description,
        p.category,
        location.zip,
        null,
        JSON.stringify(p.intake),
        p.urgency,
        p.propertyType,
        p.budgetMin,
        p.budgetMax,
        location.lat,
        location.lng,
        location.label,
        location.placeId,
        p.addressUnit,
      ],
    );
    await c.query(
      "INSERT INTO project_contacts(project_id,phone,consent_at) VALUES($1,$2,CASE WHEN $3::boolean THEN now() END)",
      [id, contact.contactPhone, contact.contactConsent],
    );
    if (clientKey)
      await c.query(
        "INSERT INTO project_publish_requests(user_id,client_key,project_id,fingerprint) VALUES($1,$2,$3,$4)",
        [q.account.id, clientKey, id, fingerprint],
      );
    if (p.proId) await assertMatch(c, p.proId, id);
    if (p.scheduledAt) await assertAppointment(c, p.proId, p.scheduledAt, id);
    if (p.proId)
      await c.query(
        "INSERT INTO project_discussions(id,project_id,pro_id) VALUES($1,$2,$3)",
        [randomUUID(), id, p.proId],
      );
    if (p.scheduledAt)
      await c.query(
        "UPDATE projects SET proposed_at=$2,proposed_by=$3 WHERE id=$1",
        [id, p.scheduledAt, q.account.id],
      );
    if (!p.proId) await notifyMatchingProfessionals(c, id);
    const created = await getProject(c, id);
    await recordProjectActivity(
      c,
      id,
      q.account.id,
      "publish",
      "Project published",
    );
    await notifyProjectMembers(
      c,
      created,
      "Project published",
      p.title + ": your project is ready for discussion.",
    );
  });
  res.status(201).json({ id });
});
api.post("/projects/:id/actions", async (req, res) => {
  const { expectedVersion, ...action } = z
    .object({ expectedVersion: z.number().int().positive() })
    .passthrough()
    .parse(req.body);
  res.json(
    await projectAction(
      z.string().uuid().parse(req.params.id),
      (req as AuthRequest).account,
      actionSchema.parse(action),
      expectedVersion,
    ),
  );
});
async function memberProject(id: string, user: User) {
  const p = (
    await pool.query("SELECT * FROM projects WHERE id=$1", [
      z.string().uuid().parse(id),
    ])
  ).rows[0];
  if (!p || !isMember(camel<Project>(p), user))
    fail(403, "This project is private.");
  return camel<Project>(p);
}
api.get("/projects/:id/activity", async (req, res) => {
  res.json(
    await readProjectActivity(
      z.string().uuid().parse(req.params.id),
      req.account.id,
    ),
  );
});
api.post("/projects/:id/messages", async (req, res) => {
  const q = req as AuthRequest;
  const body = z
    .object({ body: z.string().trim().min(1).max(4000) })
    .strict()
    .parse(q.body);
  const p = await memberProject(String(q.params.id), q.account);
  if (!p.proId)
    fail(409, "Choose an estimate before messaging a professional.");
  const other = q.account.id === p.customerId ? p.proId : p.customerId;
  if (
    (
      await pool.query("SELECT 1 FROM profiles WHERE id=$1 AND suspended", [
        p.proId,
      ])
    ).rowCount
  )
    fail(403, "This business cannot receive or send messages right now.");
  await transaction(async (c) => {
    if (
      (
        await c.query(
          "SELECT 1 FROM blocked WHERE (user_id=$1 AND other_id=$2) OR (user_id=$2 AND other_id=$1)",
          [q.account.id, other],
        )
      ).rowCount
    )
      fail(403, "This conversation is blocked.");
    const conversation = await ensurePairConversation(
      c,
      p.id,
      p.customerId,
      p.proId!,
    );
    const messageId = randomUUID();
    await assertMessageQuota(c, q.account.id);
    await c.query(
      "INSERT INTO messages(id,project_id,sender_id,body) VALUES($1,$2,$3,$4)",
      [messageId, p.id, q.account.id, body.body],
    );
    await c.query(
      "INSERT INTO discussion_messages(id,discussion_id,sender_id,body) VALUES($1,$2,$3,$4)",
      [messageId, conversation.contextId, q.account.id, body.body],
    );
    await notify(
      c,
      other,
      "New message",
      "You have a new message about " + p.title + ".",
      { page: "messages", id: conversation.id },
    );
  });
  res.json({ ok: true });
});
api.post("/projects/:id/call", (_req, _res) => {
  fail(
    410,
    "Direct calls are no longer available. Schedule and confirm a meeting to call.",
  );
});
api.post("/projects/:id/review", async (req, res) => {
  const q = req as AuthRequest;
  const p = await memberProject(String(q.params.id), q.account);
  const data = reviewInput.parse(q.body);
  if (q.account.id !== p.customerId || p.status !== "completed" || !p.proId)
    fail(403, "Only the customer can review completed work.");
  await transaction(async (c) => {
    // Lock this project to serialize review submission with photo changes.
    const current = (
      await c.query(
        "SELECT status,customer_id,pro_id FROM projects WHERE id=$1 FOR UPDATE",
        [p.id],
      )
    ).rows[0];
    if (
      !current ||
      current.status !== "completed" ||
      current.customer_id !== q.account.id ||
      current.pro_id !== p.proId
    )
      fail(409, "This project changed. Refresh before reviewing.");
    if (
      (await c.query("SELECT 1 FROM reviews WHERE project_id=$1", [p.id]))
        .rowCount
    )
      fail(409, "You already reviewed this project.");
    const photos = await c.query(
      "SELECT count(*)::int AS count FROM review_images WHERE project_id=$1",
      [p.id],
    );
    if (photos.rows[0].count > 5)
      fail(
        400,
        "Remove extra photos before submitting. Reviews allow up to five photos.",
      );
    await assertIndependentParties(c, p.customerId, p.proId!);
    await c.query(
      "INSERT INTO reviews(id,project_id,pro_id,rating,body,reviewer_name) VALUES($1,$2,$3,$4,$5,$6)",
      [
        randomUUID(),
        p.id,
        p.proId,
        data.rating,
        data.body,
        data.showName ? reviewerDisplayName(q.account.name) : null,
      ],
    );
    await notify(
      c,
      p.proId,
      "New customer review",
      p.title + ": a customer shared their experience.",
      { page: "reviews" },
    );
  });
  res.json({ ok: true });
});
api.post("/reviews/:id/reply", async (req, res) => {
  const q = req as AuthRequest;
  const { reply } = z
    .object({ reply: z.string().trim().min(1).max(1500) })
    .strict()
    .parse(q.body);
  await transaction(async (c) => {
    const projectId = await submitReviewReply(
      c,
      z.string().uuid().parse(q.params.id),
      q.account.id,
      reply,
    );
    const p = (
      await c.query("SELECT customer_id FROM projects WHERE id=$1", [projectId])
    ).rows[0];
    await notify(
      c,
      p.customer_id,
      "Professional replied to your review",
      "Open your reviews to read the response.",
      { page: "reviews" },
    );
  });
  res.json({ ok: true });
});
api.post("/saved/:id", async (req, res) => {
  const q = req as AuthRequest;
  if (q.account.role !== "customer") fail(403, "Customer account required.");
  const { saved } = z.object({ saved: z.boolean() }).strict().parse(q.body);
  if (saved) {
    const inserted = await pool.query(
      "INSERT INTO saved(user_id,pro_id) SELECT $1,id FROM profiles WHERE id=$2 AND NOT suspended ON CONFLICT DO NOTHING",
      [q.account.id, q.params.id],
    );
    if (
      !inserted.rowCount &&
      !(
        await pool.query("SELECT 1 FROM saved WHERE user_id=$1 AND pro_id=$2", [
          q.account.id,
          q.params.id,
        ])
      ).rowCount
    )
      fail(404, "This professional is not available to save.");
  } else
    await pool.query("DELETE FROM saved WHERE user_id=$1 AND pro_id=$2", [
      q.account.id,
      q.params.id,
    ]);
  res.json({ ok: true });
});
api.post("/blocked/:id", async (req, res) => {
  const q = req as AuthRequest;
  const { blocked } = z.object({ blocked: z.boolean() }).strict().parse(q.body);
  if (q.params.id === q.account.id) fail(400, "Choose another account.");
  if (
    !(
      await pool.query(
        "SELECT 1 FROM projects p LEFT JOIN project_discussions d ON d.project_id=p.id WHERE (p.customer_id=$1 AND (p.pro_id=$2 OR d.pro_id=$2)) OR (p.customer_id=$2 AND (p.pro_id=$1 OR d.pro_id=$1))",
        [q.account.id, q.params.id],
      )
    ).rowCount
  )
    fail(403, "No shared project.");
  if (blocked)
    await pool.query(
      "INSERT INTO blocked VALUES($1,$2) ON CONFLICT DO NOTHING",
      [q.account.id, q.params.id],
    );
  else
    await pool.query("DELETE FROM blocked WHERE user_id=$1 AND other_id=$2", [
      q.account.id,
      q.params.id,
    ]);
  res.json({ ok: true });
});
api.post("/notifications/:id/read", async (req, res) => {
  await pool.query(
    "UPDATE notifications SET read=true WHERE id=$1 AND user_id=$2 AND NOT read",
    [z.string().uuid().parse(req.params.id), req.account.id],
  );
  res.json({ ok: true });
});
api.post("/notifications/read", async (req, res) => {
  await pool.query(
    "UPDATE notifications SET read=true WHERE user_id=$1 AND NOT read",
    [(req as AuthRequest).account.id],
  );
  res.json({ ok: true });
});
// Empties the member's list up to the newest notification they were shown, so
// one that arrives while they click is not lost.
api.post("/notifications/clear", async (req, res) => {
  const { through } = z
    .object({ through: z.string().datetime().optional() })
    .strict()
    .parse(req.body);
  await pool.query(
    "UPDATE notifications SET read=true,cleared_at=now() WHERE user_id=$1 AND cleared_at IS NULL AND ($2::timestamptz IS NULL OR date_trunc('milliseconds',created_at)<=$2::timestamptz)",
    [(req as AuthRequest).account.id, through ?? null],
  );
  res.json({ ok: true });
});
api.post("/support", async (req, res) => {
  const q = req as AuthRequest;
  const data = z
    .object({
      subject: z.string().trim().min(1).max(120),
      body: z.string().trim().min(1).max(3000),
    })
    .strict()
    .parse(q.body);
  await transaction(async (c) => {
    await assertSupportRequestQuota(c, q.account.id);
    await c.query(
      "INSERT INTO tickets(id,user_id,subject,body) VALUES($1,$2,$3,$4)",
      [randomUUID(), q.account.id, data.subject, data.body],
    );
    await notifyAdministrators(
      c,
      "New support request",
      "A user opened a support request. Review it in the administrator console.",
    );
    await notify(
      c,
      q.account.id,
      "Support request received",
      "Your support request was saved. View its status in Help.",
      { page: "help" },
    );
  });
  res.json({ ok: true });
});
api.get("/location/:zip", async (req, res) =>
  res.json(
    await locate(
      z
        .string()
        .regex(/^\d{5}$/)
        .parse(req.params.zip),
    ),
  ),
);
// Retired project-payment routes fail closed for old clients.
api.post(["/projects/:id/checkout", "/profile/connect"], () => {
  fail(
    410,
    "Aplime does not process payments between customers and professionals.",
  );
});
api.use("/profile/identity", identityVerification);
api.get("/payments/:id/receipt", async (req, res) => {
  const q = req as AuthRequest;
  const row = (
    await pool.query(
      "SELECT pay.*,p.customer_id,p.pro_id FROM payments pay JOIN projects p ON p.id=pay.project_id WHERE pay.id=$1",
      [z.string().uuid().parse(q.params.id)],
    )
  ).rows[0];
  if (
    !row ||
    !(
      q.account.role === "admin" ||
      row.customer_id === q.account.id ||
      row.pro_id === q.account.id
    )
  )
    fail(403, "This receipt is private.");
  if (!row.intent_id) fail(409, "A receipt is not available yet.");
  const intent = await stripe().paymentIntents.retrieve(row.intent_id, {
    expand: ["latest_charge"],
  });
  const charge = intent.latest_charge;
  if (!charge || typeof charge === "string" || !charge.receipt_url)
    fail(404, "Receipt not available.");
  res.json({ url: charge.receipt_url });
});
api.delete("/uploads/:id", async (req, res) => {
  const q = req as AuthRequest;
  await transaction(async (c) => {
    const f = (
      await c.query(
        "SELECT * FROM uploads WHERE id=$1 AND user_id=$2 AND status='pending' FOR UPDATE",
        [z.string().uuid().parse(q.params.id), q.account.id],
      )
    ).rows[0];
    if (!f) fail(404, "Unfinished upload not found.");
    await memberProject(f.project_id, q.account);
    await removeObject(f.object_key);
    await c.query("DELETE FROM uploads WHERE id=$1", [f.id]);
  });
  res.json({ ok: true });
});
api.get("/uploads/:id", async (req, res) => {
  const q = req as AuthRequest;
  const f = (
    await pool.query("SELECT * FROM uploads WHERE id=$1 AND status='ready'", [
      z.string().uuid().parse(q.params.id),
    ])
  ).rows[0];
  if (!f) fail(404, "File not found.");
  if (q.account.role === "pro") {
    const denied = await pool.query(
      "SELECT 1 FROM projects p JOIN profiles f ON f.id=$2 WHERE p.id=$1 AND (f.suspended OR EXISTS(SELECT 1 FROM blocked b WHERE (b.user_id=$2 AND b.other_id=p.customer_id) OR (b.other_id=$2 AND b.user_id=p.customer_id)))",
      [f.project_id, q.account.id],
    );
    if (denied.rowCount) fail(403, "Project photos are unavailable.");
  }
  const openLead =
    q.account.role === "pro" &&
    String(f.content_type).startsWith("image/") &&
    (await isOpenLead(q.account.id, f.project_id));
  const conversationPhoto =
    q.account.role === "pro" &&
    String(f.content_type).startsWith("image/") &&
    (
      await pool.query(
        `SELECT 1 FROM project_discussions d JOIN projects p ON p.id=d.project_id JOIN profiles f ON f.id=d.pro_id
        WHERE d.project_id=$1 AND d.pro_id=$2 AND NOT f.suspended
        AND (p.pro_id IS NULL OR p.pro_id=$2)
        AND NOT EXISTS(SELECT 1 FROM blocked b WHERE (b.user_id=$2 AND b.other_id=p.customer_id) OR (b.other_id=$2 AND b.user_id=p.customer_id))`,
        [f.project_id, q.account.id],
      )
    ).rowCount;
  if (!openLead && !conversationPhoto)
    await memberProject(f.project_id, q.account);
  // Images open inline so participants can view photos in the browser;
  // documents keep the attachment disposition.
  const inline = String(f.content_type).startsWith("image/");
  res.json({
    url: inline
      ? await imageUrl(f.object_key)
      : await downloadUrl(f.object_key),
    inline,
  });
});
api.use("/admin", (req, _res, next) => {
  if ((req as AuthRequest).account.role !== "admin")
    fail(403, "Administrator access required.");
  next();
});
api.get("/admin/notifications/stream", notificationStream);
api.post("/admin/realtime/ticket", realtimeTicket);
api.post("/admin/notifications/read", async (req, res) => {
  await pool.query(
    "UPDATE notifications SET read=true WHERE user_id=$1 AND NOT read",
    [req.account.id],
  );
  res.json({ ok: true });
});
api.get("/admin/workspace", async (q, r) => r.json(await workspace(q.account)));
api.use("/admin", adminConsole);
api.use("/admin/support", supportRouter(true));
api.post("/admin/profiles/:id", async (req, res) => {
  const q = req as AuthRequest;
  const { suspended, note } = z
    .object({
      suspended: z.boolean(),
      note: z.string().trim().max(2000).default(""),
    })
    .strict()
    .parse(q.body);
  if (suspended && note.length < 10)
    fail(400, "Explain why this business is being suspended.");
  await transaction(async (c) => {
    const prior = (
      await c.query(
        "SELECT suspended,suspension_note FROM profiles WHERE id=$1 FOR UPDATE",
        [q.params.id],
      )
    ).rows[0];
    if (!prior) fail(404, "Professional not found.");
    await c.query(
      "UPDATE profiles SET suspended=$2,suspension_note=CASE WHEN $2 THEN $3 END WHERE id=$1",
      [q.params.id, suspended, note],
    );
    await audit(
      c,
      q.account.id,
      suspended ? "suspend" : "restore",
      String(q.params.id),
      {
        before: { suspended: prior.suspended, note: prior.suspension_note },
        after: { suspended, note: suspended ? note : null },
      },
    );
    await notify(
      c,
      String(q.params.id),
      suspended ? "Business profile suspended" : "Business profile restored",
      suspended ? note : "Your business profile has marketplace access again.",
      { page: "profile" },
    );
  });
  res.json({ ok: true });
});
api.post("/admin/profiles/:id/review", async (req, res) => {
  const q = req as AuthRequest;
  const decision = z
    .object({
      status: z.enum(["approved", "changes_requested", "rejected"]),
      note: z.string().trim().max(2000),
      submittedAt: z.string().datetime(),
    })
    .strict()
    .parse(q.body);
  if (decision.status !== "approved" && decision.note.length < 10)
    fail(400, "Explain what the professional needs to change.");
  await transaction(async (c) => {
    await decideReview(c, String(q.params.id), decision, q.account.id);
    await audit(
      c,
      q.account.id,
      "profile_review_" + decision.status,
      String(q.params.id),
      {
        before: { reviewStatus: "pending" },
        after: { reviewStatus: decision.status, note: decision.note || null },
      },
    );
    await notify(
      c,
      String(q.params.id),
      decision.status === "approved"
        ? "Business profile approved"
        : "Business profile review updated",
      decision.status === "approved"
        ? "Your listing is approved. Keep your subscription active and availability current to appear in search."
        : decision.note,
      { page: "profile" },
    );
  });
  res.json({ ok: true });
});
async function refundPayment(c: pg.PoolClient, projectId: string) {
  await getProject(c, projectId);
  const pay = (
    await c.query("SELECT * FROM payments WHERE project_id=$1 FOR UPDATE", [
      projectId,
    ])
  ).rows[0];
  if (!pay?.intent_id || pay.status !== "paid")
    fail(409, "No refundable payment.");
  const refundResult = await stripe().refunds.create(
    {
      payment_intent: pay.intent_id,
      reverse_transfer: true,
      refund_application_fee: true,
    },
    { idempotencyKey: "refund:" + pay.id },
  );
  if (refundResult.status !== "succeeded")
    fail(
      409,
      "Refund submitted and processing. Wait for Stripe confirmation before trying again.",
    );
  await c.query("UPDATE payments SET status='refunded' WHERE id=$1", [pay.id]);
  await c.query("UPDATE projects SET status='cancelled' WHERE id=$1", [
    projectId,
  ]);
  return pay;
}
api.post("/admin/tickets/:id", async (req, res) => {
  const q = req as AuthRequest;
  const { resolution, refund } = z
    .object({
      resolution: z.string().trim().min(10).max(3000),
      refund: z.boolean(),
    })
    .strict()
    .parse(q.body);
  await transaction(async (c) => {
    const t = (
      await c.query("SELECT * FROM tickets WHERE id=$1 FOR UPDATE", [
        z.string().uuid().parse(q.params.id),
      ])
    ).rows[0];
    if (!t || t.status !== "open")
      fail(409, "This case is already closed or unavailable.");
    if (refund) {
      if (!t.project_id) fail(400, "This case has no payment.");
      await refundPayment(c, t.project_id);
    } else if (t.project_id)
      await c.query(
        "UPDATE projects SET status=COALESCE(previous_status,'completed'),previous_status=NULL,version=version+1 WHERE id=$1 AND status='disputed'",
        [t.project_id],
      );
    await c.query(
      "UPDATE tickets SET status='resolved',resolution=$2 WHERE id=$1",
      [t.id, resolution],
    );
    await audit(c, q.account.id, refund ? "refund" : "resolve", t.id, {
      before: { status: t.status },
      after: { status: "resolved", refund },
    });
    await notify(c, t.user_id, "Support case resolved", resolution, {
      page: "messages",
      id: "support:" + t.id,
    });
    if (t.project_id) {
      const p = await getProject(c, t.project_id);
      await recordProjectActivity(
        c,
        p.id,
        q.account.id,
        "resolve_issue",
        "Support case resolved",
        resolution,
      );
      await notify(
        c,
        t.user_id === p.customerId ? p.proId : p.customerId,
        "Project issue resolved",
        "Open your project for its updated status.",
        { page: "project", id: p.id },
      );
    }
  });
  res.json({ ok: true });
});
api.post("/admin/payments/:id/refund", async (req, res) => {
  const q = req as AuthRequest;
  const { reason } = z
    .object({ reason: z.string().trim().min(10).max(2000) })
    .strict()
    .parse(q.body);
  await transaction(async (c) => {
    const pay = (
      await c.query("SELECT id,project_id,status FROM payments WHERE id=$1", [
        z.string().uuid().parse(q.params.id),
      ])
    ).rows[0];
    if (!pay) fail(404, "Payment not found.");
    await refundPayment(c, pay.project_id);
    await audit(c, q.account.id, "refund", pay.id, {
      before: { status: pay.status },
      after: { status: "refunded" },
      reason,
    });
  });
  res.json({ ok: true });
});
