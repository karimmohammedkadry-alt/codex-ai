/**
 * Code-owned allowlist for CODEX AI Agent tools.
 *
 * Database tool rows may enable/disable these keys and narrow their approval
 * policy, but they can never introduce executable code or SQL.
 */
export type CodexToolRisk = "low" | "medium" | "high" | "critical";
export type CodexToolDefinition = {
  key: string;
  description: string;
  permissionKey: string;
  risk: CodexToolRisk;
  approvalRequired: boolean;
  inputSchema: Record<string, unknown>;
};

const definitions: Record<string, CodexToolDefinition> = {
  "tasks.summary": {
    key: "tasks.summary",
    description: "Summarize up to the requested number of tasks visible to the signed-in employee. The result reports its row limit and whether it may be truncated.",
    permissionKey: "tasks.view",
    risk: "low",
    approvalRequired: false,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        status: { type: "string", enum: ["todo", "in_progress", "blocked", "done", "cancelled"] },
        limit: { type: "integer", minimum: 1, maximum: 100 },
      },
    },
  },
  "projects.summary": {
    key: "projects.summary",
    description: "Summarize up to the requested number of projects visible to the signed-in employee. The result reports its row limit and whether it may be truncated.",
    permissionKey: "projects.view",
    risk: "low",
    approvalRequired: false,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        status: { type: "string", enum: ["planned", "active", "on_hold", "completed", "cancelled"] },
        limit: { type: "integer", minimum: 1, maximum: 100 },
      },
    },
  },
  "clients.summary": {
    key: "clients.summary",
    description: "Summarize clients visible to the signed-in employee by status and source, including overdue and upcoming follow-ups. Never returns client names, phone numbers, emails, addresses, or notes.",
    permissionKey: "clients.view",
    risk: "low",
    approvalRequired: false,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        days: { type: "integer", minimum: 1, maximum: 90 },
        limit: { type: "integer", minimum: 1, maximum: 1000 },
      },
    },
  },
  "sales.pipeline.summary": {
    key: "sales.pipeline.summary",
    description: "Summarize up to the requested number of sales opportunities visible to the signed-in employee, grouped by currency. The result flags possible truncation.",
    permissionKey: "sales.view",
    risk: "low",
    approvalRequired: false,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        stage: { type: "string", enum: ["lead", "qualified", "proposal", "negotiation"] },
        limit: { type: "integer", minimum: 1, maximum: 100 },
      },
    },
  },
  "tasks.analysis": {
    key: "tasks.analysis",
    description: "Analyze tasks visible to the signed-in employee. Return aggregate counts by status and priority, overdue open tasks, and tasks due soon. Never return task titles, descriptions, or assignee identities.",
    permissionKey: "tasks.view",
    risk: "low",
    approvalRequired: false,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        due_within_days: { type: "integer", minimum: 1, maximum: 90 },
        limit: { type: "integer", minimum: 1, maximum: 500 },
      },
    },
  },
  "projects.analysis": {
    key: "projects.analysis",
    description: "Analyze projects visible to the signed-in employee. Return aggregate counts by status and priority, overdue open projects, and projects due soon. Never return project names, descriptions, or client identities.",
    permissionKey: "projects.view",
    risk: "low",
    approvalRequired: false,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        due_within_days: { type: "integer", minimum: 1, maximum: 180 },
        limit: { type: "integer", minimum: 1, maximum: 300 },
      },
    },
  },
  "sales.pipeline.analysis": {
    key: "sales.pipeline.analysis",
    description: "Analyze open sales opportunities visible to the signed-in employee. Return counts by stage, unweighted and probability-weighted pipeline totals by currency, and expected closing dates. Exclude won and lost opportunities and never return titles, notes, client identities, or owner identities.",
    permissionKey: "sales.view",
    risk: "low",
    approvalRequired: false,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        close_within_days: { type: "integer", minimum: 1, maximum: 180 },
        limit: { type: "integer", minimum: 1, maximum: 300 },
      },
    },
  },
  "sales.team_performance": {
    key: "sales.team_performance",
    description: "Analyze current sales-rep performance for authorized Sales Managers and Owners. Returns per-rep opportunity counts, current open pipeline totals by currency, new opportunities, and recent sales activity counts without contact details or private notes.",
    permissionKey: "sales.manage",
    risk: "low",
    approvalRequired: false,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        period_days: { type: "integer", minimum: 7, maximum: 90 },
        limit: { type: "integer", minimum: 1, maximum: 100 },
      },
    },
  },
  "performance.compare_periods": {
    key: "performance.compare_periods",
    description: "Compare timestamped operational activity across two equal consecutive periods. Returns aggregate task creation/completion, project creation, sales opportunity creation, and sales activity counts only; it does not reconstruct historical status snapshots.",
    permissionKey: "ai.view",
    risk: "low",
    approvalRequired: false,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        period_days: { type: "integer", minimum: 7, maximum: 90 },
        limit: { type: "integer", minimum: 1, maximum: 500 },
      },
    },
  },
  "sales.opportunities.discover": {
    key: "sales.opportunities.discover",
    description: "Find recent non-archived clients with no currently open sales opportunity visible under RLS. Returns a review list only and never creates opportunities or contacts clients.",
    permissionKey: "sales.view",
    risk: "low",
    approvalRequired: false,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        recent_client_days: { type: "integer", minimum: 1, maximum: 365 },
        limit: { type: "integer", minimum: 1, maximum: 100 },
      },
    },
  },
  "goals.review": {
    key: "goals.review",
    description: "Review targets visible to the signed-in user under employee_targets RLS. Return achievement aggregates by department, metric, and unit without employee identities or notes.",
    permissionKey: "targets.view",
    risk: "low",
    approvalRequired: false,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        period_type: { type: "string", minLength: 1, maxLength: 30 },
        limit: { type: "integer", minimum: 1, maximum: 500 },
      },
    },
  },
  "reports.generate": {
    key: "reports.generate",
    description: "Generate an on-demand operational report from the user's permitted aggregate company overview and task productivity snapshot. Does not persist or send the report.",
    permissionKey: "reports.view",
    risk: "low",
    approvalRequired: false,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        due_within_days: { type: "integer", minimum: 1, maximum: 90 },
        limit: { type: "integer", minimum: 1, maximum: 300 },
      },
    },
  },
  "followups.suggest": {
    key: "followups.suggest",
    description: "Suggest follow-up priorities using RLS-visible client names and dates, and provide Arabic and English message drafts only. Never return contact details or notes and never send messages or contact clients.",
    permissionKey: "clients.view",
    risk: "low",
    approvalRequired: false,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        days: { type: "integer", minimum: 1, maximum: 90 },
        limit: { type: "integer", minimum: 1, maximum: 1000 },
      },
    },
  },
  "company.overview": {
    key: "company.overview",
    description: "Create an operational overview using only business modules the signed-in user is authorized to view. Excludes Finance and Social Media. Return only the permitted modules' existing aggregate summaries.",
    permissionKey: "ai.view",
    risk: "low",
    approvalRequired: false,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        due_within_days: { type: "integer", minimum: 1, maximum: 90 },
        limit: { type: "integer", minimum: 1, maximum: 300 },
      },
    },
  },
  "productivity.analysis": {
    key: "productivity.analysis",
    description: "Analyze the completion and time-tracking snapshot of tasks visible to the signed-in user under existing task RLS. Return aggregate counts and durations only, never task content or employee identities.",
    permissionKey: "tasks.view",
    risk: "low",
    approvalRequired: false,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        limit: { type: "integer", minimum: 1, maximum: 500 },
      },
    },
  },
  "team.workload": {
    key: "team.workload",
    description: "Analyze team-wide task workload for authorized Managers and Owners. Return employee names with department, job title, open-task counts, overdue and due-soon counts, urgent-task counts, and estimated minutes, plus team-level status/priority totals and unassigned workload. Never return employee IDs, task titles, descriptions, or contact details.",
    permissionKey: "tasks.manage_team",
    risk: "low",
    approvalRequired: false,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        due_within_days: { type: "integer", minimum: 1, maximum: 90 },
        limit: { type: "integer", minimum: 1, maximum: 500 },
      },
    },
  },
  "team.performance": {
    key: "team.performance",
    description: "Analyze current-period employee target achievement for authorized Owners and Managers. Return employee names, department, job title, metric, target, actual, achievement percentage, and aggregate totals by department and metric. Never return employee IDs, contact details, or target notes.",
    permissionKey: "reports.view_all",
    risk: "low",
    approvalRequired: false,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        period_type: { type: "string", minLength: 1, maxLength: 30 },
        limit: { type: "integer", minimum: 1, maximum: 500 },
      },
    },
  },
  "clients.followups": {
    key: "clients.followups",
    description: "List active clients visible to the signed-in user who have overdue or upcoming follow-ups, plus clients with no scheduled follow-up. Return names and dates only, never contact details or notes.",
    permissionKey: "clients.view",
    risk: "low",
    approvalRequired: false,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        days: { type: "integer", minimum: 1, maximum: 90 },
        limit: { type: "integer", minimum: 1, maximum: 100 },
      },
    },
  },
  "clients.detail": {
    key: "clients.detail",
    description: "Load a minimal RLS-scoped profile for one uniquely matched active client. Return business status, source, company name, and follow-up dates only; never return phone, email, address, or notes.",
    permissionKey: "clients.view",
    risk: "low",
    approvalRequired: false,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      required: ["client_name"],
      properties: {
        client_name: { type: "string", minLength: 2, maxLength: 160 },
      },
    },
  },
  "tasks.blockers": {
    key: "tasks.blockers",
    description: "Detect blocked tasks from dependency edges whose dependent and prerequisite tasks are both visible under current task RLS. Return aggregate counts only, never task titles or employee identities.",
    permissionKey: "tasks.view",
    risk: "low",
    approvalRequired: false,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        limit: { type: "integer", minimum: 1, maximum: 100 },
      },
    },
  },
  "sales.close_plan": {
    key: "sales.close_plan",
    description: "Provide stage-aware, non-executing next-step recommendations for one RLS-visible sales opportunity. Never send messages, change stages, or update the opportunity.",
    permissionKey: "sales.view",
    risk: "low",
    approvalRequired: false,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      required: ["opportunity_title"],
      properties: {
        opportunity_title: { type: "string", minLength: 2, maxLength: 180 },
      },
    },
  },
  "sales.opportunity.detail": {
    key: "sales.opportunity.detail",
    description: "Load a minimal RLS-scoped summary for one uniquely matched sales opportunity. Return stage, amount, currency, probability, and expected close date only; never return notes, client identifiers, or employee identities.",
    permissionKey: "sales.view",
    risk: "low",
    approvalRequired: false,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      required: ["opportunity_title"],
      properties: {
        opportunity_title: { type: "string", minLength: 2, maxLength: 180 },
      },
    },
  },
  "tasks.reassign_for_team": {
    key: "tasks.reassign_for_team",
    description: "Reassign one uniquely matched open task to an active employee after independent human approval. Owners and Managers can reassign tasks across their managed team. Never modify task title, description, priority, or due date.",
    permissionKey: "tasks.manage_team",
    risk: "high",
    approvalRequired: true,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      required: ["task_title", "assignee_name"],
      properties: {
        task_title: { type: "string", minLength: 2, maxLength: 180 },
        assignee_name: { type: "string", minLength: 2, maxLength: 160 },
      },
    },
  },
  "tasks.create_for_team": {
    key: "tasks.create_for_team",
    description: "Create one task for an active employee after independent human approval. Owners and Managers may assign to active employee team members across departments; Employees cannot use this tool.",
    permissionKey: "tasks.manage_team",
    risk: "high",
    approvalRequired: true,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      required: ["assignee_name", "title"],
      properties: {
        assignee_name: { type: "string", minLength: 2, maxLength: 160 },
        title: { type: "string", minLength: 2, maxLength: 180 },
        description: { type: "string", maxLength: 1000 },
        priority: { type: "string", enum: ["low", "medium", "high", "urgent"] },
        due_at: { type: "string", format: "date-time" },
      },
    },
  },
  "project.task_breakdown": {
    key: "project.task_breakdown",
    description: "Create an approved task breakdown for one project the requester owns or belongs to. Tasks are assigned to the requester only and linked to the selected project. Requires tasks.manage and projects.view plus a different human approver.",
    permissionKey: "tasks.manage",
    risk: "high",
    approvalRequired: true,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      required: ["project_name", "tasks"],
      properties: {
        project_name: { type: "string", minLength: 2, maxLength: 180 },
        tasks: {
          type: "array",
          minItems: 1,
          maxItems: 20,
          items: {
            type: "object",
            additionalProperties: false,
            required: ["title"],
            properties: {
              title: { type: "string", minLength: 2, maxLength: 180 },
              description: { type: "string", maxLength: 1000 },
              priority: { type: "string", enum: ["low", "medium", "high", "urgent"] },
              due_at: { type: "string", format: "date-time" },
            },
          },
        },
      },
    },
  },
  "quotes.draft": {
    key: "quotes.draft",
    description: "Create a draft-only sales quotation for one uniquely matched client using the existing atomic quotation RPC. Never send, accept, or issue the quotation. Requires sales.manage or sales.create_own plus clients.view and always requires human approval.",
    permissionKey: "ai.view",
    risk: "high",
    approvalRequired: true,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      required: ["client_name", "items"],
      properties: {
        client_name: { type: "string", minLength: 2, maxLength: 160 },
        currency: { type: "string", enum: ["EGP", "USD", "SAR"] },
        discount_amount: { type: "number", minimum: 0, maximum: 999999999999.99 },
        tax_amount: { type: "number", minimum: 0, maximum: 999999999999.99 },
        valid_until: { type: "string", maxLength: 10 },
        notes: { type: "string", maxLength: 1000 },
        items: {
          type: "array",
          minItems: 1,
          maxItems: 30,
          items: {
            type: "object",
            additionalProperties: false,
            required: ["description", "quantity", "unit_price"],
            properties: {
              description: { type: "string", minLength: 2, maxLength: 300 },
              quantity: { type: "number", minimum: 0.01, maximum: 1000000 },
              unit_price: { type: "number", minimum: 0, maximum: 999999999999.99 },
            },
          },
        },
      },
    },
  },
  "tasks.create": {
    key: "tasks.create",
    description: "Create one task assigned to the requesting employee.",
    permissionKey: "tasks.manage",
    risk: "high",
    approvalRequired: true,
    inputSchema: {
      type: "object",
      additionalProperties: false,
      required: ["title"],
      properties: {
        title: { type: "string", minLength: 2, maxLength: 180 },
        description: { type: "string", maxLength: 1000 },
        priority: { type: "string", enum: ["low", "medium", "high", "urgent"] },
        due_at: { type: "string", format: "date-time" },
      },
    },
  },
};

export function getCodexToolDefinition(key: string): CodexToolDefinition | null {
  return definitions[key] ?? null;
}

export function listCodexToolDefinitions(): CodexToolDefinition[] {
  return Object.values(definitions);
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

/** Strict validation for the initial supported JSON Schema subset. */
export function validateCodexToolInput(
  definition: CodexToolDefinition,
  value: unknown,
): { ok: true; value: Record<string, unknown> } | { ok: false; error: string } {
  if (!isRecord(value)) return { ok: false, error: "Tool input must be a JSON object." };
  const schema = definition.inputSchema;
  const properties = (schema.properties ?? {}) as Record<string, Record<string, unknown>>;
  const required = (schema.required ?? []) as string[];

  if (schema.additionalProperties === false) {
    const unknown = Object.keys(value).find((key) =>
      !Object.prototype.hasOwnProperty.call(properties, key));
    if (unknown) return { ok: false, error: `Unsupported input field: ${unknown}` };
  }
  for (const key of required) {
    if (!Object.prototype.hasOwnProperty.call(value, key)) {
      return { ok: false, error: `Missing required input: ${key}` };
    }
  }
  for (const [key, item] of Object.entries(value)) {
    if (!Object.prototype.hasOwnProperty.call(properties, key)) continue;
    const rule = properties[key];
    if (rule.type === "string") {
      if (typeof item !== "string") return { ok: false, error: `${key} must be a string.` };
      if (typeof rule.minLength === "number" && item.length < rule.minLength) {
        return { ok: false, error: `${key} is too short.` };
      }
      if (typeof rule.maxLength === "number" && item.length > rule.maxLength) {
        return { ok: false, error: `${key} is too long.` };
      }
      if (Array.isArray(rule.enum) && !rule.enum.includes(item)) {
        return { ok: false, error: `${key} has an unsupported value.` };
      }
      if (rule.format === "date-time") {
        const isRfc3339DateTime =
          /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})$/.test(item);
        if (!isRfc3339DateTime || Number.isNaN(Date.parse(item))) {
          return { ok: false, error: `${key} must be an ISO date-time with an explicit timezone.` };
        }
      }
    } else if (rule.type === "integer" || rule.type === "number") {
      if (typeof item !== "number" || !Number.isFinite(item) ||
          (rule.type === "integer" && !Number.isInteger(item))) {
        return { ok: false, error: `${key} must be a valid ${rule.type}.` };
      }
      if (typeof rule.minimum === "number" && item < rule.minimum) {
        return { ok: false, error: `${key} is below its minimum.` };
      }
      if (typeof rule.maximum === "number" && item > rule.maximum) {
        return { ok: false, error: `${key} exceeds its maximum.` };
      }
    } else if (rule.type === "array") {
      if (!Array.isArray(item)) return { ok: false, error: `${key} must be an array.` };
      if (typeof rule.minItems === "number" && item.length < rule.minItems) {
        return { ok: false, error: `${key} has too few items.` };
      }
      if (typeof rule.maxItems === "number" && item.length > rule.maxItems) {
        return { ok: false, error: `${key} has too many items.` };
      }
      const itemRule = rule.items as Record<string, unknown> | undefined;
      if (itemRule?.type === "object") {
        const itemProperties = (itemRule.properties ?? {}) as Record<string, Record<string, unknown>>;
        const itemRequired = (itemRule.required ?? []) as string[];
        for (let index = 0; index < item.length; index++) {
          const entry = item[index];
          if (!isRecord(entry)) return { ok: false, error: `${key}[${index}] must be an object.` };
          if (itemRule.additionalProperties === false) {
            const unknownItemKey = Object.keys(entry).find((entryKey) =>
              !Object.prototype.hasOwnProperty.call(itemProperties, entryKey));
            if (unknownItemKey) return { ok: false, error: `Unsupported ${key} item field: ${unknownItemKey}.` };
          }
          for (const requiredItemKey of itemRequired) {
            if (!Object.prototype.hasOwnProperty.call(entry, requiredItemKey)) {
              return { ok: false, error: `Missing ${key} item field: ${requiredItemKey}.` };
            }
          }
          for (const [entryKey, entryValue] of Object.entries(entry)) {
            const entryRule = itemProperties[entryKey];
            if (!entryRule) continue;
            if (entryRule.type === "string") {
              if (typeof entryValue !== "string") return { ok: false, error: `${key} item ${entryKey} must be a string.` };
              if (typeof entryRule.minLength === "number" && entryValue.length < entryRule.minLength) {
                return { ok: false, error: `${key} item ${entryKey} is too short.` };
              }
              if (typeof entryRule.maxLength === "number" && entryValue.length > entryRule.maxLength) {
                return { ok: false, error: `${key} item ${entryKey} is too long.` };
              }
              if (Array.isArray(entryRule.enum) && !entryRule.enum.includes(entryValue)) {
                return { ok: false, error: `${key} item ${entryKey} has an unsupported value.` };
              }
              if (entryRule.format === "date-time") {
                const validDateTime =
                  /^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]+)?(Z|[+-][0-9]{2}:[0-9]{2})$/.test(entryValue) &&
                  !Number.isNaN(Date.parse(entryValue));
                if (!validDateTime) {
                  return { ok: false, error: `${key} item ${entryKey} must be an ISO date-time with an explicit timezone.` };
                }
              }
            } else if (entryRule.type === "number") {
              if (typeof entryValue !== "number" || !Number.isFinite(entryValue)) {
                return { ok: false, error: `${key} item ${entryKey} must be a valid number.` };
              }
              if (typeof entryRule.minimum === "number" && entryValue < entryRule.minimum) {
                return { ok: false, error: `${key} item ${entryKey} is below its minimum.` };
              }
            }
          }
        }
      }
    }
  }
  return { ok: true, value };
}
