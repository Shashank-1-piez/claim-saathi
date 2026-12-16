// ─────────────────────────────────────────────────────────────
//  tts — text to speech via Sarvam Bulbul (Indian languages).
//  In : { text, language?, speaker? }
//  Out: { audio }  (base64 WAV)
//  The Sarvam key is a server secret, never in the app.
// ─────────────────────────────────────────────────────────────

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
    if (body?.warmup) return json({ ok: true }); // boot the isolate, return fast

    // NOTE: bulbul:v3 uses a different speaker set than v2 — "anushka" (v2)
    // is rejected. Valid v3 voices: aditya, ritu, priya, neha, kavya, shreya…
    const { text, language = "en-IN", speaker = "priya" } = body;
    if (!text) return json({ error: "text required" }, 400);

    const res = await fetch("https://api.sarvam.ai/text-to-speech", {
      method: "POST",
      headers: {
        "api-subscription-key": Deno.env.get("SARVAM_API_KEY")!,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        text,
        target_language_code: language, // BCP-47, e.g. en-IN, hi-IN, te-IN
        speaker,
        model: "bulbul:v3",
        pace: 1.0,
      }),
    });

    if (!res.ok) return json({ error: `sarvam ${res.status}`, detail: await res.text() }, 502);
    const data = await res.json();
    return json({ audio: data.audios?.[0] ?? null }); // base64 WAV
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
