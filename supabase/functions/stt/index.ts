// ─────────────────────────────────────────────────────────────
//  stt — speech to text via Sarvam Saarika (Indian languages).
//  In : { audio, language? }   audio = base64 (WAV/M4A/etc.)
//  Out: { transcript, language }
//  Saarika transcribes in the spoken language and detects it, so the
//  reply + TTS can stay in the caller's language.
// ─────────────────────────────────────────────────────────────

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function b64ToBytes(b64: string): Uint8Array {
  const bin = atob(b64);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
  return bytes;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const body = await req.json();
    if (body?.warmup) return json({ ok: true }); // boot the isolate, return fast

    const { audio, language = "unknown", mime = "audio/wav", filename = "audio.wav" } =
      body;
    if (!audio) return json({ error: "audio required" }, 400);

    const form = new FormData();
    form.append("file", new Blob([b64ToBytes(audio)], { type: mime }), filename);
    form.append("model", "saarika:v2.5");
    // language_code is optional for saarika; "unknown" lets it auto-detect.
    form.append("language_code", language);

    const res = await fetch("https://api.sarvam.ai/speech-to-text", {
      method: "POST",
      headers: { "api-subscription-key": Deno.env.get("SARVAM_API_KEY")! },
      body: form,
    });

    if (!res.ok) return json({ error: `sarvam ${res.status}`, detail: await res.text() }, 502);
    const data = await res.json();
    return json({
      transcript: (data.transcript ?? "").toString(),
      language: data.language_code ?? language,
    });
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
