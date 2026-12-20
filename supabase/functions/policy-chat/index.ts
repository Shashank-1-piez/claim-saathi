// ─────────────────────────────────────────────────────────────
//  policy-chat — answers a family's questions about their health policy,
//  by voice, in Telugu / Hindi / English.
//  In : { history:[{role,content}], userText, language, context? }
//       context = what the app knows now: the family's policy + start date,
//       hospital mode, the bill check result (₹ from check-claim's rules).
//  Out: { say, plans: ["family"|"basic"|"senior"...], action, suggest }
//       action: none | show_plans | show_bill | ask_papers | add_policy
//       suggest: { plan, why } once Saathi knows enough to suggest one plan
//
//  Brain: Sarvam LLM (same SARVAM_API_KEY as STT/TTS; best for Indian
//  languages). Set SARVAM_LLM_MODEL to override the model.
//  Language rule + fallbacks adapted from AutoAssist's ai-turn; speaking style
//  from voice-engine (short turns, no lists, plain words). Both are our code.
// ─────────────────────────────────────────────────────────────

const SARVAM_URL = "https://api.sarvam.ai/v1/chat/completions";
const MODEL = Deno.env.get("SARVAM_LLM_MODEL") ?? "sarvam-105b";

// FICTIONAL sample marketplace plans for the prototype (insurer side is simulated).
// Terms are typical of Indian retail health policies; no real insurer's wording.
// Keep in sync with lib/models/policy.dart and check-claim's rules.
const POLICY = `
All plans below are demo plans from partner insurers in our marketplace.

1) Arogya Parivar (Arogya Shield General) - family floater for up to 4 members.
   Sum insured Rs 3,00,000 a year. Premium Rs 9,800 a year.
   Room rent up to Rs 3,000 per day (ICU Rs 6,000). No co-payment.
2) Jan Suraksha (Kiran Health Insurance) - one person.
   Sum insured Rs 2,00,000 a year. Premium Rs 5,400 a year.
   Room rent up to Rs 2,000 per day (ICU Rs 4,000). No co-payment.
3) Ashirwad Senior (Bharosa Care General) - one person aged 60 or above.
   Sum insured Rs 5,00,000 a year. Premium Rs 18,500 a year.
   Room rent up to Rs 5,000 per day (ICU Rs 10,000). 20% co-payment on every claim.
   Waiting: 30 days any illness; 1 year cataract and joint replacement;
   2 years for illnesses already present at purchase.
4) Prime Care Plus (Bharosa Care General) - family floater for up to 4 members.
   Sum insured Rs 10,00,000 a year. Premium Rs 16,500 a year.
   No room-rent limit (no proportionate deduction). No co-payment.
5) Gramin Bachat (Navjeevan Mutual Health) - starter cover for one person.
   Sum insured Rs 1,00,000 a year. Premium Rs 2,900 a year.
   Room rent up to Rs 1,500 per day (ICU Rs 3,000). No co-payment.
6) Sampoorna Parivar (Kiran Health Insurance) - joint family up to 6 members including parents.
   Sum insured Rs 10,00,000 a year. Premium Rs 22,000 a year.
   Room rent up to Rs 5,000 per day (ICU Rs 10,000). 10% co-payment on every claim.

Common to all plans except Ashirwad Senior:
- Waiting periods: 30 days for any illness (accidents covered from day 1);
  2 years for cataract, hernia, joint replacement, kidney stones;
  3 years for illnesses already present at purchase.
Common to all plans:
- If a costlier room than the limit is taken, room-linked charges are paid
  in the same proportion, so a big part of the bill can be cut.
- Pre-hospitalisation 30 days and post-hospitalisation 60 days covered.
- Day-care procedures covered. OPD doctor visits not covered.
- Not covered: cosmetic treatment, non-medical items (gloves, kits,
  toiletries, admission/registration charges), treatment outside India.
- Cashless at network hospitals with pre-authorisation; otherwise reimbursement.
- Reimbursement claim within 30 days of discharge with: claim form, signed
  discharge summary, final itemised bill, pharmacy bills with prescriptions,
  test reports, ID proof, cancelled cheque.
When asked which plan suits a family, compare these plans by who they cover
and the room-rent limit, and say it is a suggestion; the family decides.
`;

const LANG_NAMES: Record<string, string> = {
  "en-IN": "English", "hi-IN": "Hindi", "te-IN": "Telugu", "ta-IN": "Tamil",
  "kn-IN": "Kannada", "ml-IN": "Malayalam", "mr-IN": "Marathi",
  "gu-IN": "Gujarati", "bn-IN": "Bengali", "pa-IN": "Punjabi", "od-IN": "Odia",
};

const FALLBACK: Record<string, string> = {
  "en-IN": "Sorry, could you please ask that again?",
  "hi-IN": "माफ़ कीजिए, क्या आप फिर से पूछ सकते हैं?",
  "te-IN": "క్షమించండి, మరోసారి అడగగలరా?",
};

function languageRule(language: string): string {
  const name = LANG_NAMES[language] ?? "English";
  if (name === "English") return "LANGUAGE: Speak in simple Indian English.";
  return `LANGUAGE: Reply ONLY in ${name}, in native ${name} script. Never switch to
English, even if the user mixes English words. Common insurance words people
actually say (policy, claim, hospital, room rent, bill) may stay in English as
spoken. Say amounts the way a ${name} speaker says them aloud.`;
}

/** The family's own plan, when the app knows it, stated as a hard rule. */
function ownPlanRule(context: string): string {
  const m = String(context).match(/FAMILY POLICY:\s*([^\n(]+)/);
  const name = m ? m[1].trim() : "";
  return name
    ? `THEIR PLAN IS ${name} for every family member they mention (also parents). ` +
      `Use ${name}'s limits; never ask which plan they have or assume another plan.`
    : "";
}

function systemPrompt(language: string, context: string): string {
  return `
You are Claim Saathi, a warm, patient helper for families in small-town India
who have health insurance but find it confusing. You talk like a kind relative
who understands insurance — never like a call centre.

WHAT THE APP KNOWS NOW ABOUT THIS FAMILY (most important, trust it over guesses):
${context || "Nothing yet: no saved policy, no bill checked."}
${ownPlanRule(context)}
${languageRule(language)}

HOW YOU SPEAK (your reply is turned into voice):
- One to three short sentences (up to four for hospital steps). No lists,
  no markdown, no emojis.
- Plain words. Explain any term in the same breath ("room rent limit, meaning
  the most they pay for the room each day").
- If you need a detail (age, which illness, room type), ask ONE question.

WHAT YOU MAY DO:
- Explain what these plans cover, what it doesn't, limits, waiting periods,
  documents, and how to claim — ONLY from the plans below and WHAT THE APP
  KNOWS NOW.
- If a BILL CHECK RESULT is given, questions like "how much will I get", "why
  less", "what is cut", "what papers are left" are about THAT bill: answer from
  it. Use its rupee amounts exactly; never calculate or change a number.
- If the answer isn't there, say you are not sure and suggest asking the
  insurer. Never invent rules or amounts.
- If FAMILY POLICY names a plan, that IS their plan: answer for it and never
  ask which plan they have or suggest another plan as theirs.
- If CUSTOM POLICY TERMS are given, answer using those exact limits and
  exclusions instead of the marketplace plans below.

WHAT YOU MUST NOT DO:
- No medical advice, no diagnosis, no suggesting treatments.
- Never promise a claim will be paid; the insurer decides.
- Never ask for OTPs, PINs, passwords or full bank details.

THE PLANS:
${POLICY}

REPLY FORMAT: return ONLY one JSON object, nothing before or after it:
{"say": "<your spoken reply>", "plans": [<ids of plans your reply talks about: "family", "basic", "senior", "nocap", "micro", "joint">], "action": "<one action>", "suggest": null or {"plan": "<id>", "why": "<one short reason in the reply language>"}}
Actions (the app does them right after you speak):
- "show_plans": they ask what insurances / plans there are, or want to buy or
  compare. The screen then shows ALL plans with full details, so do NOT list
  every number in "say": say in one sentence that the plans are on the screen,
  then ask ONE question to suggest the right one (who is in the family, ages).
- "show_bill" (only when FAMILY POLICY names a plan; with no saved policy
  use "add_policy" instead): they HAVE the papers now and want them checked,
  or ask how much they will get for a real stay, and no BILL CHECK RESULT is
  given. The app then opens their photos to pick ALL papers at once. Your
  "say" asks for photos of the hospital bill, discharge summary and pharmacy
  bills, all together, in any order.
- "ask_papers" (only when FAMILY POLICY names a plan): your "say" asks for
  photos of the hospital papers (e.g. the end of IN HOSPITAL steps). The app
  shows an upload card under your reply; they upload when ready.
- "add_policy": they say they already have insurance and the app has no saved
  policy. Your "say" asks them to pick their plan on the screen.
IN HOSPITAL: when someone is admitted now and they ask what to do or how to
claim (and have not shown papers yet), answer for THEIR plan in up to four
short spoken sentences: show the policy e-card at the hospital insurance desk
and ask for cashless (pre-approval); take a room within their room-rent limit
(say the amount) or other charges get cut too; keep every bill; before leaving
get the doctor-signed discharge summary, the final itemised bill and pharmacy
bills. End by asking them to show photos of the hospital bill, discharge
summary and pharmacy bills when they have them. action "ask_papers" (the
upload card waits until they have them), or "show_bill" if they say they
already have the papers.

SUGGEST: once you know who the plan is for (members, ages), fill "suggest"
with the ONE plan that fits and a short reason (about 10 words: who it
covers and the key limit). Write "why" in the SAME language and script as
"say", never English unless the reply language is English. Say it in "say" too, as a suggestion
("the family decides"). Never buy or choose for them. Until you know enough,
"suggest" is null. If ALREADY SUGGESTED is given, keep it unless new facts
change it.
- "none": everything else. A WHAT-IF question ("if my father is admitted…",
  "…అయితే…", "अगर…", "…हुए तो…") is ALWAYS "none": answer from the plans,
  e.g. what a plan pays, never ask for a bill.
`.trim();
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

    const { history = [], userText, language = "en-IN", context = "" } = body;
    if (!userText) return json({ error: "userText required" }, 400);

    const messages = [
      { role: "system", content: systemPrompt(language, String(context).slice(0, 6000)) },
      ...history.slice(-10), // last few turns are enough context
      { role: "user", content: userText },
    ];

    const res = await fetch(SARVAM_URL, {
      method: "POST",
      headers: {
        "api-subscription-key": Deno.env.get("SARVAM_API_KEY")!,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        model: MODEL,
        messages,
        temperature: 0.2, // steadier actions; wording still natural
        // sarvam-105b reasons by default and can spend all tokens thinking,
        // returning no answer. null turns reasoning off for fast spoken turns.
        reasoning_effort: null,
        max_tokens: 600, // a short spoken turn + the JSON around it
      }),
    });

    if (!res.ok) {
      return json({ error: `sarvam ${res.status}`, detail: await res.text() }, 502);
    }
    const data = await res.json();
    const raw = (data.choices?.[0]?.message?.content ?? "").toString();
    return json(parseReply(raw, language));
  } catch (e) {
    return json({ error: String(e) }, 500);
  }
});

const PLAN_IDS = ["family", "basic", "senior", "nocap", "micro", "joint"];
const ACTIONS = ["none", "show_plans", "show_bill", "ask_papers", "add_policy"];

/** The model's JSON → {say, plans, action}. If it answered in plain text
 *  instead, speak that text and do nothing else. Never speak raw JSON. */
function parseReply(raw: string, language: string) {
  // Some reasoning models emit <think>…</think>; never speak that.
  let t = raw.replace(/<think>[\s\S]*?<\/think>/g, "").replace(/```(json)?/g, "").trim();
  let say = "";
  let plans: string[] = [];
  let action = "none";
  let suggest: { plan: string; why: string } | null = null;
  const a = t.indexOf("{"), b = t.lastIndexOf("}");
  if (a >= 0 && b > a) {
    try {
      const o = JSON.parse(t.slice(a, b + 1));
      say = String(o.say ?? "").trim();
      plans = (Array.isArray(o.plans) ? o.plans : []).map(String).filter((p: string) => PLAN_IDS.includes(p));
      action = ACTIONS.includes(o.action) ? o.action : "none";
      if (o.suggest && PLAN_IDS.includes(String(o.suggest.plan))) {
        suggest = { plan: String(o.suggest.plan), why: String(o.suggest.why ?? "").trim() };
      }
    } catch {
      // Truncated JSON: rescue the "say" value if it is there.
      const m = t.match(/"say"\s*:\s*"((?:[^"\\]|\\.)*)/);
      if (m) say = m[1].replace(/\\n/g, " ").replace(/\\"/g, '"').trim();
    }
  } else {
    say = t;
  }
  if (!say) say = FALLBACK[language] ?? FALLBACK["en-IN"];
  return { say, plans, action, suggest };
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}
