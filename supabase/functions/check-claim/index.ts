// ─────────────────────────────────────────────────────────────
//  check-claim — hospital paper photos → claim report, BEFORE submitting.
//  In : { language, plan_id, policy_start?, photos: [base64 JPEG, ...] }
//       Photos come UNLABELLED, in any order: the AI works out which is the
//       hospital bill, discharge summary, pharmacy bill (or something else).
//       (Old form { documents: { bill, discharge?, pharmacy? } } still works.)
//  Out: ClaimReport JSON (see lib/models/claim_report.dart)
//
//  1. READ   Gemini vision sorts the photos and extracts the facts (JSON).
//  2. CHECK  Fixed rules compare them with the chosen sample plan and compute
//            every ₹ amount. The AI never decides money.
//  3. SAY    Sarvam LLM rewrites titles, reasons, fixes and a spoken summary
//            in the family's language.
//  The AI flags risks; the insurer decides the claim. Photos are not stored.
// ─────────────────────────────────────────────────────────────

const GEMINI_MODEL = Deno.env.get("GEMINI_MODEL") ?? "gemini-3.5-flash-lite"; // ~8s per bill; full flash took 50–100s
const SARVAM_MODEL = Deno.env.get("SARVAM_LLM_MODEL") ?? "sarvam-105b";

// Same FICTIONAL plans as lib/models/policy.dart and policy-chat.
type Plan = {
  name: string;
  sumInsured: number;
  roomPerDay: number;
  icuPerDay: number;
  coPayPct: number;
  wait2y: string[]; // illnesses with a specific waiting period
  waitYears: number;
  preExistingYears: number;
};
const PLANS: Record<string, Plan> = {
  family: {
    name: "Arogya Parivar", sumInsured: 300000, roomPerDay: 3000, icuPerDay: 6000,
    coPayPct: 0,
    wait2y: ["cataract", "hernia", "joint replacement", "knee replacement", "hip replacement", "kidney stone", "renal calculus"],
    waitYears: 2, preExistingYears: 3,
  },
  basic: {
    name: "Jan Suraksha", sumInsured: 200000, roomPerDay: 2000, icuPerDay: 4000,
    coPayPct: 0,
    wait2y: ["cataract", "hernia", "joint replacement", "knee replacement", "hip replacement", "kidney stone", "renal calculus"],
    waitYears: 2, preExistingYears: 3,
  },
  senior: {
    name: "Ashirwad Senior", sumInsured: 500000, roomPerDay: 5000, icuPerDay: 10000,
    coPayPct: 20,
    wait2y: ["cataract", "joint replacement", "knee replacement", "hip replacement"],
    waitYears: 1, preExistingYears: 2,
  },
  nocap: {
    name: "Prime Care Plus", sumInsured: 1000000, roomPerDay: 0, icuPerDay: 0,
    coPayPct: 0,
    wait2y: ["cataract", "hernia", "joint replacement", "knee replacement", "hip replacement", "kidney stone", "renal calculus"],
    waitYears: 2, preExistingYears: 3,
  },
  micro: {
    name: "Gramin Bachat", sumInsured: 100000, roomPerDay: 1500, icuPerDay: 3000,
    coPayPct: 0,
    wait2y: ["cataract", "hernia", "joint replacement", "knee replacement", "hip replacement", "kidney stone", "renal calculus"],
    waitYears: 2, preExistingYears: 3,
  },
  joint: {
    name: "Sampoorna Parivar", sumInsured: 1000000, roomPerDay: 5000, icuPerDay: 10000,
    coPayPct: 10,
    wait2y: ["cataract", "hernia", "joint replacement", "knee replacement", "hip replacement", "kidney stone", "renal calculus"],
    waitYears: 2, preExistingYears: 3,
  },
};

type PaperType = "hospital_bill" | "discharge_summary" | "pharmacy_bill" | "other";

type Extracted = {
  readable: boolean;
  photos: { index: number; type: PaperType }[];
  patient_name: string;
  patient_age: number | null;
  hospital: string;
  admission_date: string;
  discharge_date: string;
  diagnosis: string;
  room_type: string;
  room_rent_per_day: number | null;
  room_days: number | null;
  icu_rent_per_day: number | null;
  icu_days: number | null;
  pre_existing_condition: boolean | null;
  total_billed: number;
  items: { description: string; amount: number; category: string }[];
  discharge_summary_signed: boolean | null; // null = no discharge summary photo
};

const EXTRACT_PROMPT = `You read Indian hospital papers for a health insurance claim.
The photos are numbered (Photo 1, Photo 2, ...) and NOT labelled. First decide what each
photo is: hospital_bill (final or interim hospital bill / invoice), discharge_summary
(discharge summary / discharge card from the doctor), pharmacy_bill (pharmacy or medicine
bill, test/lab bill, prescription), or other (anything else, unreadable, not a hospital
paper). List every photo in "photos". Then extract the claim facts from all of them
together. Extract ONLY what is printed; never guess. Use null or "" when
a value is not visible. Amounts are numbers in rupees without commas.
discharge_summary_signed: true only if a discharge summary shows a doctor's signature
or stamp, false if a discharge summary has none, null if there is no discharge summary.
icu_rent_per_day and icu_days: daily ICU charge and ICU days if billed, else null.
pre_existing_condition: true only if papers explicitly state the illness is a known or
pre-existing condition (e.g. "known case of", "K/C/O", long-standing history), false if
clearly acute/new, null if not stated.
total_billed and items come from the hospital bill (not pharmacy bills).
Categorise every bill line as one of: room, icu, doctor, nursing, investigation,
procedure, medicine, consumable_medical, non_medical (gloves, kits, toiletries, food,
admission/registration/file charges, attendant), other.
If none of the photos are hospital papers, set readable=false.`;

const EXTRACT_SCHEMA = {
  type: "OBJECT",
  properties: {
    readable: { type: "BOOLEAN" },
    photos: {
      type: "ARRAY",
      items: {
        type: "OBJECT",
        properties: {
          index: { type: "NUMBER" },
          type: { type: "STRING", enum: ["hospital_bill", "discharge_summary", "pharmacy_bill", "other"] },
        },
        required: ["index", "type"],
      },
    },
    patient_name: { type: "STRING" },
    patient_age: { type: "NUMBER", nullable: true },
    hospital: { type: "STRING" },
    admission_date: { type: "STRING" },
    discharge_date: { type: "STRING" },
    diagnosis: { type: "STRING" },
    room_type: { type: "STRING" },
    room_rent_per_day: { type: "NUMBER", nullable: true },
    room_days: { type: "NUMBER", nullable: true },
    icu_rent_per_day: { type: "NUMBER", nullable: true },
    icu_days: { type: "NUMBER", nullable: true },
    pre_existing_condition: { type: "BOOLEAN", nullable: true },
    total_billed: { type: "NUMBER" },
    items: {
      type: "ARRAY",
      items: {
        type: "OBJECT",
        properties: {
          description: { type: "STRING" },
          amount: { type: "NUMBER" },
          category: { type: "STRING" },
        },
        required: ["description", "amount", "category"],
      },
    },
    discharge_summary_signed: { type: "BOOLEAN", nullable: true },
  },
  required: ["readable", "photos", "total_billed", "items"],
};

// ── 1. READ ──────────────────────────────────────────────────
async function extract(photos: string[]): Promise<Extracted> {
  const parts: unknown[] = [{ text: EXTRACT_PROMPT }];
  photos.forEach((b64, i) => {
    parts.push({ text: `Photo ${i + 1}:` });
    parts.push({ inline_data: { mime_type: "image/jpeg", data: b64 } });
  });
  const body = JSON.stringify({
    contents: [{ parts }],
    generationConfig: {
      temperature: 0,
      responseMimeType: "application/json",
      responseSchema: EXTRACT_SCHEMA,
    },
  });
  // Google sometimes answers 503 "high demand" / 429. Retry, then fall back
  // to other fast models so a live demo doesn't fail on a busy moment.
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
    if (![429, 500, 503, 504].includes(res.status)) break; // real error: stop
  }
  if (!res?.ok) throw new Error(lastErr);
  const data = await res.json();
  const text = (data.candidates?.[0]?.content?.parts ?? [])
    .map((p: { text?: string }) => p.text ?? "").join("");
  const x = JSON.parse(text) as Extracted;
  x.items ??= [];
  x.photos ??= [];
  if (!x.photos.some((p) => p.type === "discharge_summary")) x.discharge_summary_signed = null;
  return x;
}

// ── 2. CHECK (deterministic) ─────────────────────────────────
type Risk = {
  level: "high" | "medium" | "ok";
  title: string;
  reason: string;
  clause: string;
  fix: string;
  amount_at_risk: number;
};
const r0 = (n: number) => Math.max(0, Math.round(n));
const inr = (n: number) => "₹" + r0(n).toLocaleString("en-IN");

const PAPER_NAME: Record<string, string> = {
  hospital_bill: "hospital bill",
  discharge_summary: "discharge summary",
  pharmacy_bill: "pharmacy bills",
};

function check(x: Extracted, plan: Plan, policyStart: string | null) {
  const types = new Set(x.photos.map((p) => p.type));
  const hasPharmacy = types.has("pharmacy_bill");
  // The three papers a claim needs; the app shows/speaks what is missing.
  const found = ["hospital_bill", "discharge_summary", "pharmacy_bill"].filter((t) => types.has(t as PaperType));
  const missing = ["hospital_bill", "discharge_summary", "pharmacy_bill"].filter((t) => !types.has(t as PaperType));
  const others = x.photos.filter((p) => p.type === "other").length;
  const sum = (cats: string[]) =>
    x.items.filter((i) => cats.includes(i.category)).reduce((a, i) => a + (i.amount || 0), 0);
  const itemsTotal = sum(["room", "icu", "doctor", "nursing", "investigation", "procedure",
    "medicine", "consumable_medical", "non_medical", "other"]);
  const claimed = r0(x.total_billed || itemsTotal);
  const risks: Risk[] = [];
  let cut = 0;

  // Room rent cap → proportionate deduction on room-linked charges.
  const rent = x.room_rent_per_day ?? 0;
  if (plan.roomPerDay > 0 && rent > plan.roomPerDay) {
    const ratio = plan.roomPerDay / rent;
    const linked = sum(["room", "doctor", "nursing", "investigation", "procedure"]);
    const amt = r0(linked * (1 - ratio));
    cut += amt;
    risks.push({
      level: "high",
      title: "Room rent above your limit",
      reason: `Room was ${inr(rent)} a day; ${plan.name} allows ${inr(plan.roomPerDay)}. ` +
        `So room, doctor and test charges are paid only in the ratio ${Math.round(ratio * 100)}%.`,
      clause: `${plan.name}: room rent limit`,
      fix: "Ask the hospital if a lower room category can be billed, or keep this amount ready.",
      amount_at_risk: amt,
    });
  } else if (rent > 0) {
    risks.push({
      level: "ok", title: plan.roomPerDay > 0 ? "Room rent within limit" : "No room rent limit",
      reason: plan.roomPerDay > 0
        ? `Room ${inr(rent)} a day is within ${inr(plan.roomPerDay)}.`
        : `${plan.name} has no daily room rent cap.`,
      clause: `${plan.name}: room rent limit`, fix: "", amount_at_risk: 0,
    });
  }

  // ICU rent cap.
  const icuTotal = r0(sum(["icu"]));
  const icuRent = x.icu_rent_per_day ?? (x.icu_days && x.icu_days > 0 ? icuTotal / x.icu_days : 0);
  if (plan.icuPerDay > 0 && icuRent > plan.icuPerDay && icuTotal > 0) {
    const icuRatio = plan.icuPerDay / icuRent;
    const icuAmt = r0(icuTotal * (1 - icuRatio));
    cut += icuAmt;
    risks.push({
      level: "high",
      title: "ICU rent above your limit",
      reason: `ICU was ${inr(icuRent)} a day; ${plan.name} allows ${inr(plan.icuPerDay)} a day.`,
      clause: `${plan.name}: ICU rent limit`,
      fix: "Keep this extra ICU amount ready; check the ICU break-up with billing.",
      amount_at_risk: icuAmt,
    });
  } else if (icuRent > 0) {
    risks.push({
      level: "ok", title: plan.icuPerDay > 0 ? "ICU rent within limit" : "No ICU rent limit",
      reason: plan.icuPerDay > 0
        ? `ICU ${inr(icuRent)} a day is within ${inr(plan.icuPerDay)}.`
        : `${plan.name} has no daily ICU cap.`,
      clause: `${plan.name}: ICU rent limit`, fix: "", amount_at_risk: 0,
    });
  }

  // Discharge summary.
  if (x.discharge_summary_signed !== true) {
    risks.push({
      level: "high",
      title: x.discharge_summary_signed === null
        ? "Discharge summary missing"
        : "Discharge summary not signed",
      reason: "Claims are not processed without a discharge summary signed by the doctor.",
      clause: "Claim documents",
      fix: "Get the signed discharge summary from the hospital before you leave.",
      amount_at_risk: 0,
    });
  }

  // Non-payable items.
  const nonMed = r0(sum(["non_medical"]));
  if (nonMed > 0) {
    cut += nonMed;
    risks.push({
      level: "medium",
      title: "Non-medical items on the bill",
      reason: `${inr(nonMed)} is for items like gloves, kits, food or admission charges, which are not paid.`,
      clause: "Not covered: non-medical items",
      fix: "Expect to pay this part yourself.",
      amount_at_risk: nonMed,
    });
  }

  // Waiting period for pre-existing conditions, listed illnesses, and first 30 days.
  const dx = (x.diagnosis || "").toLowerCase();
  const listed = plan.wait2y.find((w) => dx.includes(w));
  const parsedStart = policyStart ? Date.parse(policyStart) : NaN;
  const ageDays = Number.isFinite(parsedStart) ? (Date.now() - parsedStart) / 86400000 : null;
  if (policyStart && ageDays === null) {
    risks.push({
      level: "medium",
      title: "Check policy start date",
      reason: "The policy start date could not be read, so waiting periods could not be verified.",
      clause: `${plan.name}: waiting periods`,
      fix: "Re-enter your policy start date from your policy card.",
      amount_at_risk: 0,
    });
  }
  if (x.pre_existing_condition === true && (ageDays === null || ageDays < plan.preExistingYears * 365)) {
    risks.push({
      level: ageDays === null ? "medium" : "high",
      title: "Pre-existing condition waiting period",
      reason: `Conditions already present at purchase have a ${plan.preExistingYears}-year waiting period in ${plan.name}.` +
        (ageDays === null ? " Check when your policy started." : " Your policy is newer than that."),
      clause: `${plan.name}: pre-existing waiting period`,
      fix: "Ask the insurer to confirm whether prior policy tenure applies.",
      amount_at_risk: ageDays === null ? 0 : claimed,
    });
    if (ageDays !== null) cut = claimed;
  } else if (listed) {
    const inWait = ageDays === null || ageDays < plan.waitYears * 365;
    if (inWait) {
      risks.push({
        level: ageDays === null ? "medium" : "high",
        title: "Waiting period may apply",
        reason: `${listed} has a ${plan.waitYears}-year waiting period in ${plan.name}.` +
          (ageDays === null ? " Check when your policy started." : " Your policy is newer than that."),
        clause: `${plan.name}: specific waiting period`,
        fix: "Check your policy start date with the insurer before submitting.",
        amount_at_risk: ageDays === null ? 0 : claimed,
      });
      if (ageDays !== null) cut = claimed;
    } else {
      risks.push({
        level: "ok", title: "Waiting period passed",
        reason: `${plan.waitYears}-year waiting period for ${listed} is over.`,
        clause: `${plan.name}: specific waiting period`, fix: "", amount_at_risk: 0,
      });
    }
  } else if (ageDays !== null && ageDays < 30 && !/accident|injury|fracture/.test(dx)) {
    risks.push({
      level: "high", title: "First 30 days waiting period",
      reason: "Illness claims in the first 30 days of the policy are not paid (accidents are).",
      clause: `${plan.name}: initial waiting period`,
      fix: "Ask the insurer to confirm; accidents are covered from day 1.",
      amount_at_risk: claimed,
    });
    cut = claimed;
  } else if (ageDays !== null) {
    risks.push({
      level: "ok", title: "Waiting period passed",
      reason: "No waiting period applies to this illness.",
      clause: `${plan.name}: waiting periods`, fix: "", amount_at_risk: 0,
    });
  }

  // Co-pay.
  let payable = Math.max(0, claimed - cut);
  if (plan.coPayPct > 0 && payable > 0) {
    const cp = r0(payable * plan.coPayPct / 100);
    payable -= cp;
    risks.push({
      level: "medium",
      title: `You pay ${plan.coPayPct}% co-pay`,
      reason: `${plan.name} pays ${100 - plan.coPayPct}% of every claim; ${inr(cp)} is your share.`,
      clause: `${plan.name}: co-payment`,
      fix: "Keep this amount ready.",
      amount_at_risk: cp,
    });
  }
  payable = Math.min(payable, plan.sumInsured);

  // High first, then medium, then ok.
  const order = { high: 0, medium: 1, ok: 2 };
  risks.sort((a, b) => order[a.level] - order[b.level]);

  const pending = [
    "Claim form (pre-filled below)",
    ...(x.discharge_summary_signed === true ? [] : ["Signed discharge summary"]),
    ...(hasPharmacy ? [] : ["Pharmacy bills with prescriptions"]),
    "Test reports",
    "ID proof",
    "Cancelled cheque (give only to the insurer)",
  ];

  const fields = [
    ["Patient", x.patient_name],
    ["Age", x.patient_age?.toString() ?? ""],
    ["Hospital", x.hospital],
    ["Admitted", x.admission_date],
    ["Discharged", x.discharge_date],
    ["Diagnosis", x.diagnosis],
    ["Room", [x.room_type, rent ? `${inr(rent)}/day` : ""].filter(Boolean).join(", ")],
    ["Plan", plan.name],
    ["Amount claimed", inr(claimed)],
  ].filter(([, v]) => v).map(([label, value]) => ({ label, value }));

  return {
    fields, claimed, likely_payable: r0(payable), risks, pending_docs: pending,
    found, missing, other_photos: others,
  };
}

// ── 3. SAY (in the family's language) ────────────────────────
const LANG: Record<string, string> = {
  "en-IN": "English", "hi-IN": "Hindi", "te-IN": "Telugu", "ta-IN": "Tamil",
  "kn-IN": "Kannada", "ml-IN": "Malayalam", "mr-IN": "Marathi",
  "gu-IN": "Gujarati", "bn-IN": "Bengali", "pa-IN": "Punjabi", "od-IN": "Odia",
};

function englishSummary(r: ReturnType<typeof check>): string {
  const { claimed, likely_payable: payable, risks } = r;
  const bad = risks.filter((r) => r.level !== "ok");
  const names = (l: string[]) => {
    const n = l.map((t) => PAPER_NAME[t] ?? t);
    return n.length > 1 ? `${n.slice(0, -1).join(", ")} and ${n[n.length - 1]}` : n.join("");
  };
  let s = `I found your ${names(r.found)}.`;
  if (r.missing.length) s += ` Still needed: ${names(r.missing)}.`;
  if (r.other_photos) s += ` ${r.other_photos} photo${r.other_photos > 1 ? "s were" : " was"} not a hospital paper.`;
  s += ` You billed ${inr(claimed)}. About ${inr(payable)} is likely to be paid.`;
  if (bad.length) s += ` Watch out: ${bad.slice(0, 2).map((r) => r.title.toLowerCase()).join(", and ")}.`;
  else s += " I found no problems.";
  return s + " The insurer makes the final decision.";
}

async function localise(report: ReturnType<typeof check>, language: string) {
  const summary = englishSummary(report);
  if (language === "en-IN" || !LANG[language]) return { ...report, spoken_summary: summary };
  const name = LANG[language];
  const input = {
    summary,
    fields: report.fields.map((f) => f.label),
    risks: report.risks.map((r) => ({ title: r.title, reason: r.reason, clause: r.clause, fix: r.fix })),
    pending_docs: report.pending_docs,
  };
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
        max_tokens: 1800,
        messages: [
          {
            role: "system",
            content: `Translate this JSON's string values into simple spoken ${name} in native script, ` +
              `for a family in a small town. Keep the same JSON keys and array order. Keep numbers ` +
              `and "₹" amounts exactly. Words like policy, claim, bill, room rent may stay in English. ` +
              `Return ONLY the JSON.`,
          },
          { role: "user", content: JSON.stringify(input) },
        ],
      }),
    });
    if (!res.ok) throw new Error(`sarvam ${res.status}`);
    const data = await res.json();
    let t = (data.choices?.[0]?.message?.content ?? "").toString();
    t = t.replace(/<think>[\s\S]*?<\/think>/g, "").replace(/^```(json)?|```$/gm, "").trim();
    const out = JSON.parse(t);
    const fields = report.fields.map((f, i) => ({
      ...f,
      label: (Array.isArray(out.fields) && typeof out.fields[i] === "string" && out.fields[i].trim())
        ? out.fields[i]
        : f.label,
    }));
    const risks = report.risks.map((r, i) => ({
      ...r,
      title: out.risks?.[i]?.title || r.title,
      reason: out.risks?.[i]?.reason || r.reason,
      clause: out.risks?.[i]?.clause || r.clause,
      fix: out.risks?.[i]?.fix ?? r.fix,
    }));
    return {
      ...report,
      fields,
      risks,
      pending_docs: Array.isArray(out.pending_docs) && out.pending_docs.length === report.pending_docs.length
        ? out.pending_docs
        : report.pending_docs,
      spoken_summary: out.summary || summary,
    };
  } catch (e) {
    console.error("localise failed", e);
    return { ...report, spoken_summary: summary }; // English beats nothing
  }
}

// ── HTTP ─────────────────────────────────────────────────────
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
    const { language = "en-IN", plan_id = "family", policy_start = null, policy_rules = null } = body;
    const photos: string[] = (Array.isArray(body.photos) ? body.photos : Object.values(body.documents ?? {}))
      .filter((p: unknown) => typeof p === "string" && p.length > 0)
      .slice(0, 8);
    if (!photos.length) return json({ error: "no_photos" }, 400);
    const plan: Plan = policy_rules && typeof policy_rules === "object"
      ? {
          name: String(policy_rules.name || "Uploaded Policy"),
          sumInsured: Number(policy_rules.sum_insured ?? 300000),
          roomPerDay: Number(policy_rules.room_per_day ?? 0),
          icuPerDay: Number(policy_rules.icu_per_day ?? 0),
          coPayPct: Number(policy_rules.co_pay_pct ?? 0),
          wait2y: Array.isArray(policy_rules.wait_illnesses)
            ? policy_rules.wait_illnesses.map((w: unknown) => String(w).toLowerCase())
            : PLANS.family.wait2y,
          waitYears: Number(policy_rules.wait_years ?? 2),
          preExistingYears: Number(policy_rules.pre_existing_years ?? 3),
        }
      : (PLANS[plan_id] ?? PLANS.family);

    const x = await extract(photos);
    const found = x.photos.map((p) => p.type);
    // Outcomes the app speaks about (200, not errors): nothing readable, or
    // papers but no hospital bill to check yet.
    // Judge by what was found, not the model's "readable" flag (it said
    // unreadable for a clear pharmacy bill with no hospital bill).
    if (!found.some((t) => t !== "other")) return json({ error: "unreadable", found });
    if (!found.includes("hospital_bill")) return json({ error: "no_bill", found });
    const report = check(x, plan, policy_start);
    return json(await localise(report, language));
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
