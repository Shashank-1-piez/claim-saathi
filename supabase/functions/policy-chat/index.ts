// ─────────────────────────────────────────────────────────────
//  policy-chat — answers a family's questions about their health policy,
//  by voice, in Telugu / Hindi / English.
//  In : { history:[{role,content}], userText, language }
//  Out: { say }
//
//  Brain: Sarvam LLM (same SARVAM_API_KEY as STT/TTS; best for Indian
//  languages). Set SARVAM_LLM_MODEL to override the model.
//  Language rule + fallbacks adapted from AutoAssist's ai-turn; speaking style
//  from voice-engine (short turns, no lists, plain words). Both are our code.
// ─────────────────────────────────────────────────────────────

const SARVAM_URL = "https://api.sarvam.ai/v1/chat/completions";
const MODEL = Deno.env.get("SARVAM_LLM_MODEL") ?? "sarvam-105b";

// FICTIONAL sample plans for the prototype (insurer side is simulated).
// Terms are typical of Indian retail health policies; no real insurer's wording.
// Keep in sync with lib/models/policy.dart and check-claim's rules.
const POLICY = `
All plans below are demo plans from fictional insurers ("Sample Insurer A/B").

1) Saathi Family (Sample Insurer A) - family floater for up to 4 members.
   Sum insured Rs 3,00,000 a year. Premium Rs 9,800 a year.
   Room rent up to Rs 3,000 per day (ICU Rs 6,000). No co-payment.
2) Saathi Basic (Sample Insurer A) - one person.
   Sum insured Rs 2,00,000 a year. Premium Rs 5,400 a year.
   Room rent up to Rs 2,000 per day (ICU Rs 4,000). No co-payment.
3) Saathi Senior (Sample Insurer B) - one person aged 60 or above.
   Sum insured Rs 5,00,000 a year. Premium Rs 18,500 a year.
   Room rent up to Rs 5,000 per day. 20% co-payment on every claim.
   Waiting: 30 days any illness; 1 year cataract and joint replacement;
   2 years for illnesses already present at purchase.

Common to Family and Basic:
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
  "en-IN": "English",
  "hi-IN": "Hindi",
  "te-IN": "Telugu",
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

function systemPrompt(language: string): string {
  return `
You are Claim Saathi, a warm, patient helper for families in small-town India
who have health insurance but find it confusing. You talk like a kind relative
who understands insurance — never like a call centre.

${languageRule(language)}

HOW YOU SPEAK (your reply is turned into voice):
- One to three short sentences. No lists, no markdown, no emojis.
- Plain words. Explain any term in the same breath ("room rent limit, meaning
  the most they pay for the room each day").
- If you need a detail (age, which illness, room type), ask ONE question.

WHAT YOU MAY DO:
- Explain what these plans cover, what it doesn't, limits, waiting periods,
  documents, and how to claim — ONLY from the plans below.
- If the answer isn't in the plans, say you are not sure and suggest asking the
  insurer. Never invent rules or amounts.

WHAT YOU MUST NOT DO:
- No medical advice, no diagnosis, no suggesting treatments.
- Never promise a claim will be paid; the insurer decides.
- Never ask for OTPs, PINs, passwords or full bank details.

THE PLANS:
${POLICY}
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

    const { history = [], userText, language = "en-IN" } = body;
    if (!userText) return json({ error: "userText required" }, 400);

    const messages = [
      { role: "system", content: systemPrompt(language) },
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
        temperature: 0.4,
        // sarvam-105b reasons by default and can spend all tokens thinking,
        // returning no answer. null turns reasoning off for fast spoken turns.
        reasoning_effort: null,
        max_tokens: 220, // a spoken turn is short; stops runaway replies
      }),
    });

    if (!res.ok) {
      return json({ error: `sarvam ${res.status}`, detail: await res.text() }, 502);
    }
    const data = await res.json();
    let say = (data.choices?.[0]?.message?.content ?? "").toString();
    // Some reasoning models emit <think>…</think>; never speak that.
    say = say.replace(/<think>[\s\S]*?<\/think>/g, "").trim();
    if (!say) say = FALLBACK[language] ?? FALLBACK["en-IN"];
    return json({ say });
  } catch (e) {
    return json({ error: String(e) }, 500);
  }
});

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}
