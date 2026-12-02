import { allowedTransition, type Project, type ProjectAction, type User } from "./domain.js";

// Presentation hints only. Every mutation still passes the authoritative server
// authorization, matching, membership and optimistic-version checks.
export const projectActionTypes = [
  "quote", "withdraw_quote", "accept", "decline", "open_request", "update_details",
  "accept_award", "decline_award", "withdraw_award", "start", "complete",
  "confirm_completion", "reject_completion", "pause", "resume", "archive", "restore",
  "delete", "respond_cancellation", "withdraw_cancellation", "respond_appointment",
  "cancel", "reschedule", "dispute",
] as const satisfies readonly ProjectAction["type"][];

export function projectCapabilities(project: Project, user: User) {
  return projectActionTypes.filter((action) => {
    if (action === "archive" && project.archived) return false;
    if (action === "restore" && !project.archived) return false;
    if (action === "respond_appointment" && (!project.proposedAt || project.proposedBy === user.id)) return false;
    return allowedTransition(project, user, action);
  });
}
