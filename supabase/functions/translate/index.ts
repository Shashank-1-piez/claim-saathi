// ─────────────────────────────────────────────────────────────
//  translate — the app's screen words into the family's chosen language.
//  In : { texts: string[], language }   (e.g. "ta-IN")
//  Out: { texts: string[] }              same length, same order
//  Used for languages without built-in screen text (all but en/hi/te).
//  Brain: Sarvam LLM (same SARVAM_API_KEY), reasoning off for speed.
// ─────────────────────────────────────────────────────────────

const MODEL = Deno.env.get("SARVAM_LLM_MODEL") ?? "sarvam-105b";

const LANG_NAMES: Record<string, string> = {
  "en-IN": "English", "hi-IN": "Hindi", "te-IN": "Telugu", "ta-IN": "Tamil",
  "kn-IN": "Kannada", "ml-IN": "Malayalam", "mr-IN": "Marathi",
  "gu-IN": "Gujarati", "bn-IN": "Bengali", "pa-IN": "Punjabi", "od-IN": "Odia",
};

async function translateChunk(texts: string[], name: string): Promise<string[]> {
  const res = await fetch("https://api.sarvam.ai/v1/chat/completions", {
    method: "POST",
    headers: {
      "api-subscription-key": Deno.env.get("SARVAM_API_KEY")!,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      model: MODEL,
      reasoning_effort: null,
      temperature: 0.1,
      max_tokens: 4000,
      messages: [
        {
          role: "system",
          content:
            `Translate EVERY string of a health-insurance mobile app into simple ` +
            `everyday ${name}, written in native ${name} script, for families in small ` +
            `towns. Translate every item, including short labels and ALL-CAPS headings ` +
            `(write those normally in ${name}). Only these stay unchanged: numbers, ₹ ` +
            `amounts, the name "Saathi" and plan names (Arogya Parivar, Jan Suraksha, ` +
            `Ashirwad Senior, Prime Care Plus, Gramin Bachat, Sampoorna Parivar). A common insurance word (policy, claim, bill) may be written ` +
            `in ${name} script the way people say it. Input is a JSON array of strings. ` +
            `Return ONLY a JSON array of the same length and order.`,
        },
        { role: "user", content: JSON.stringify(texts) },
      ],
    }),
  });
  if (!res.ok) throw new Error(`sarvam ${res.status}: ${await res.text()}`);
  const data = await res.json();
  let t = (data.choices?.[0]?.message?.content ?? "").toString();
  t = t.replace(/<think>[\s\S]*?<\/think>/g, "").replace(/^```(json)?|```$/gm, "").trim();
  const out = JSON.parse(t);
  if (!Array.isArray(out) || out.length !== texts.length) throw new Error("length mismatch");
  return out.map((x, i) => (typeof x === "string" && x.trim() ? x : texts[i]));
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
    const { texts = [], language = "en-IN" } = body;
    const name = LANG_NAMES[language];
    if (!Array.isArray(texts) || !name) return json({ error: "texts and a supported language required" }, 400);
    if (language === "en-IN" || texts.length === 0) return json({ texts });

    // Small chunks keep each reply well-formed and fast; run them in parallel.
    const chunks: string[][] = [];
    for (let i = 0; i < texts.length; i += 25) chunks.push(texts.slice(i, i + 25));
    const parts = await Promise.all(
      chunks.map((c) => translateChunk(c, name).catch(() => c)), // a failed chunk stays English
    );
    return json({ texts: parts.flat() });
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
