import { describe, expect, it } from "vitest";
import { normalizeReplyPayload } from "./normalize-reply.js";

describe("normalizeReplyPayload runtime vernacular guard", () => {
  it("removes raw subagent completion phrasing from user-facing text", () => {
    const result = normalizeReplyPayload({
      text: "✅ Subagent cto finished. Subagent cto completed this task.",
    });
    expect(result?.text).toBe("✅ cto finished. cto completed the task.");
    expect(result?.text).not.toMatch(/\bSubagent\b/i);
  });

  it("preserves non-runtime mentions of regular words", () => {
    const result = normalizeReplyPayload({
      text: "This assistant finished the workflow.",
    });
    expect(result?.text).toBe("This assistant finished the workflow.");
  });
});
