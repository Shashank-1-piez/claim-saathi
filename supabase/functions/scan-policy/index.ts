// ─────────────────────────────────────────────────────────────
//  scan-policy — photos of a family's own health insurance policy / e-card
//                → structured Plan + Policy JSON + spoken summary.
//  In : { language, photos: [base64 JPEG, ...] }
//  Out: { policy: { plan: {...}, number, since }, spoken_summary }
//       or { error: "unreadable" }
//  Photos are never stored.
// ─────────────────────────────────────────────────────────────

const GEMINI_MODEL = Deno.env.get("GEMINI_MODEL") ?? "gemini-3.5-flash-lite";
const SARVAM_MODEL = Deno.env.get("SARVAM_LLM_MODEL") ?? "sarvam-105b";

type ExtractedPolicy = {
  readable: boolean;
  plan_name: string;
  insurer: string;
  policy_number: string;
  policy_start: string;
  for_whom: string;
  sum_insured: number;
  premium_per_year: number;
  room_rent_per_day: number;
  icu_per_day: number;
  co_pay_pct: number;
  wait_years_listed: number;
  pre_existing_years: number;
  wait_illnesses: string[];
  not_covered: string[];
};

const EXTRACT_POLICY_PROMPT = `You read Indian health insurance policy schedules, policy cards, or brochures.
Extract ONLY what is printed; never invent terms.
- policy_start: inception / start / risk commencement date in YYYY-MM-DD format, or "" if not visible.
- sum_insured, premium_per_year, room_rent_per_day, icu_per_day: numbers in rupees without commas.
  If room rent is expressed as a percentage of sum insured (e.g. "1% of SI per day" on ₹5,00,000),
  compute the rupee amount (5000). Use 0 if there is no room limit ("any room", "single private room",
  "at actuals", "no capping") or if not shown. Same rule for icu_per_day (use 0 if no limit / actuals).
- co_pay_pct: co-payment percentage as integer (0 if none or not mentioned).
- wait_years_listed: specific disease waiting period in years (e.g. 2, or 1; default 2 if not stated).
- pre_existing_years: pre-existing disease (PED) waiting period in years (e.g. 3, 2, or 4; default 3 if not stated).
- wait_illnesses: lowercase keywords of specific listed waiting illnesses if shown (e.g. ["cataract", "hernia", "joint replacement", "knee replacement", "kidney stone"]).
- not_covered: short plain-English exclusion items visible (max 5 items).
If none of the photos look like an insurance policy or e-card, set readable=false.`;

const EXTRACT_POLICY_SCHEMA = {
  type: "OBJECT",
  properties: {
    readable: { type: "BOOLEAN" },
    plan_name: { type: "STRING" },
    insurer: { type: "STRING" },
    policy_number: { type: "STRING" },
    policy_start: { type: "STRING" },
    for_whom: { type: "STRING" },
    sum_insured: { type: "NUMBER" },
    premium_per_year: { type: "NUMBER" },
    room_rent_per_day: { type: "NUMBER" },
    icu_per_day: { type: "NUMBER" },
    co_pay_pct: { type: "NUMBER" },
    wait_years_listed: { type: "NUMBER" },
    pre_existing_years: { type: "NUMBER" },
    wait_illnesses: { type: "ARRAY", items: { type: "STRING" } },
    not_covered: { type: "ARRAY", items: { type: "STRING" } },
  },
  required: ["readable", "plan_name", "insurer", "sum_insured"],
};

const LANG: Record<string, string> = {
  "en-IN": "English", "hi-IN": "Hindi", "te-IN": "Telugu", "ta-IN": "Tamil",
  "kn-IN": "Kannada", "ml-IN": "Malayalam", "mr-IN": "Marathi",
  "gu-IN": "Gujarati", "bn-IN": "Bengali", "pa-IN": "Punjabi", "od-IN": "Odia",
};

const inr = (n: number) => "₹" + Math.max(0, Math.round(n)).toLocaleString("en-IN");

async function extractPolicy(photos: string[]): Promise<ExtractedPolicy> {
  const parts: unknown[] = [{ text: EXTRACT_POLICY_PROMPT }];
  photos.forEach((b64, i) => {
    parts.push({ text: `Photo ${i + 1}:` });
    parts.push({ inline_data: { mime_type: "image/jpeg", data: b64 } });
  });
  const body = JSON.stringify({
    contents: [{ parts }],
    generationConfig: {
      temperature: 0,
      responseMimeType: "application/json",
      responseSchema: EXTRACT_POLICY_SCHEMA,
    },
  });
  const models = [GEMINI_MODEL, GEMINI_MODEL, "gemini-3.1-flash-lite", "gemini-flash-lite-latest"];
  let res: Response | null = null;
  let lastErr = "";
  for (const [i, m] of models.entries()) {
    if (i > 0) await new Promise((r) => setTimeout(r, 800));
    res = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/${m}:generateContent`,
      {
        method: "POST",
        headers: {
          "x-goog-api-key": Deno.env.get("GEMINI_API_KEY")!,
          "Content-Type": "application/json",
        },
        body,
      },
    );
    if (res.ok) break;
    lastErr = `gemini ${m} ${res.status}: ${await res.text()}`;
    console.error(lastErr);
    if (![429, 500, 503, 504].includes(res.status)) break;
  }
  if (!res?.ok) throw new Error(lastErr);
  const data = await res.json();
  const text = (data.candidates?.[0]?.content?.parts ?? [])
    .map((p: { text?: string }) => p.text ?? "").join("");
  return JSON.parse(text) as ExtractedPolicy;
}

async function localiseSummary(
  summary: string,
  notCovered: string[],
  language: string,
): Promise<{ spoken_summary: string; not_covered: string[] }> {
  const name = LANG[language];
  if (language === "en-IN" || !name) {
    return { spoken_summary: summary, not_covered: notCovered };
  }
  try {
    const res = await fetch("https://api.sarvam.ai/v1/chat/completions", {
      method: "POST",
      headers: {
        "api-subscription-key": Deno.env.get("SARVAM_API_KEY")!,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        model: SARVAM_MODEL,
        reasoning_effort: null,
        temperature: 0.2,
        max_tokens: 900,
        messages: [
          {
            role: "system",
            content: `Translate this JSON into simple spoken ${name} in native script for a family ` +
              `in a small town. Keep numbers, plan/insurer names and "₹" amounts exact. Return ONLY JSON.`,
          },
          { role: "user", content: JSON.stringify({ summary, not_covered: notCovered }) },
        ],
      }),
    });
    if (!res.ok) throw new Error(`sarvam ${res.status}`);
    const data = await res.json();
    let t = (data.choices?.[0]?.message?.content ?? "").toString();
    t = t.replace(/<think>[\s\S]*?<\/think>/g, "").replace(/^```(json)?|```$/gm, "").trim();
    const out = JSON.parse(t);
    return {
      spoken_summary: out.summary || summary,
      not_covered: Array.isArray(out.not_covered) && out.not_covered.length === notCovered.length
        ? out.not_covered
        : notCovered,
    };
  } catch (e) {
    console.error("scan-policy localise failed", e);
    return { spoken_summary: summary, not_covered: notCovered };
  }
}

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const body = await req.json();
    if (body?.warmup) return json({ ok: true });
    const { language = "en-IN" } = body;
    const photos: string[] = (Array.isArray(body.photos) ? body.photos : [])
      .filter((p: unknown) => typeof p === "string" && p.length > 0)
      .slice(0, 6);
    if (!photos.length) return json({ error: "no_photos" }, 400);

    const x = await extractPolicy(photos);
    const hasCore = Boolean((x.plan_name || "").trim() || (x.insurer || "").trim() || (x.sum_insured || 0) > 0);
    if (!x.readable || !hasCore) return json({ error: "unreadable" });

    const sumInsured = Math.max(0, Math.round(x.sum_insured || 300000));
    const roomPerDay = Math.max(0, Math.round(x.room_rent_per_day || 0));
    const icuPerDay = Math.max(0, Math.round(x.icu_per_day || 0));
    const coPay = Math.min(100, Math.max(0, Math.round(x.co_pay_pct || 0)));
    const waitListed = Math.max(1, Math.round(x.wait_years_listed || 2));
    const preEx = Math.max(1, Math.round(x.pre_existing_years || 3));
    const planName = (x.plan_name || "").trim() || "Uploaded Policy";
    const insurer = (x.insurer || "").trim() || "Your Insurer";
    const number = (x.policy_number || "").trim() || "UPLOADED-POLICY";
    const sinceValid = /^\d{4}-\d{2}-\d{2}$/.test((x.policy_start || "").trim());
    const since = sinceValid ? x.policy_start.trim() : new Date().toISOString().slice(0, 10);

    const rawNotCovered = (Array.isArray(x.not_covered) ? x.not_covered : [])
      .map((s) => String(s).trim())
      .filter(Boolean)
      .slice(0, 5);
    const roomPhrase = roomPerDay > 0 ? `room limit is ${inr(roomPerDay)} per day` : "there is no daily room limit";
    const coPayPhrase = coPay > 0 ? `, with ${coPay}% co-pay` : ", with no co-pay";
    const engSummary =
      `Saved ${planName} from ${insurer}. Your cover is ${inr(sumInsured)}, ${roomPhrase}${coPayPhrase}. ` +
      `You can now check a hospital bill or ask me anything about it.`;

    const loc = await localiseSummary(engSummary, rawNotCovered, language);
    const waitIllnesses = (Array.isArray(x.wait_illnesses) && x.wait_illnesses.length > 0
      ? x.wait_illnesses
      : ["cataract", "hernia", "joint replacement", "knee replacement", "hip replacement", "kidney stone", "renal calculus"])
      .map((s) => String(s).trim().toLowerCase())
      .filter(Boolean);

    return json({
      policy: {
        number,
        since,
        plan: {
          id: "custom",
          name: planName,
          insurer,
          for_whom: (x.for_whom || "").trim() || "Policyholder",
          sum_insured: sumInsured,
          premium_per_year: Math.max(0, Math.round(x.premium_per_year || 0)),
          room_rent_per_day: roomPerDay,
          icu_per_day: icuPerDay,
          co_pay_pct: coPay,
          wait_years_listed: waitListed,
          pre_existing_years: preEx,
          wait_illnesses: waitIllnesses,
          not_covered: loc.not_covered,
        },
      },
      spoken_summary: loc.spoken_summary,
    });
  } catch (e) {
    console.error(e);
    return json({ error: String(e) }, 500);
  }
});

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}
