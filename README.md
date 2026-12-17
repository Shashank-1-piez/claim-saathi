# Claim Saathi

**A voice-first AI companion that makes health insurance claims work, so families trust insurance and buy it.**
Telugu, Hindi, English and 8 more Indian languages. Built for families in Tier 2/3 India.

Paytm Build for India AI Hackathon · Team Vediq · Theme: *Insurance: from afterthought to default*

> Indians don't buy health insurance because they don't trust it will pay.
> Cashless works in big-city hospitals; in Tier 2/3 India families are often left alone with
> reimbursement claims, and that is where claims fail. Saathi is their guide.

## What the family does

One screen, a conversation. Tap the mic, speak, tap again; Saathi answers by voice in the same language.

| Stage | What Saathi does |
|---|---|
| **Before buying** | "What insurances are there?" → all plans on screen; Saathi asks about the family and **suggests** one with a reason (the family decides). Every plan card has a speaker to hear it explained, and "What would it pay?" for a sample stay. |
| **At the hospital** | "My mother is admitted, what do I do?" → steps for *their* plan: e-card at the insurance desk, cashless, a room within the room-rent limit (with the amount), keep every bill, get the signed discharge summary. Then an **upload card** asks for the papers. |
| **Before submitting** | One button picks **all photos at once, in any order**. AI works out which photo is the hospital bill, discharge summary, pharmacy bill (or not a hospital paper), reads them, and fixed rules compute **how much will likely be paid, every cut with the ₹ and a reason, and which papers are still missing**. Spoken summary + result card. |
| **After submitting** | Claim pre-filled; status explained simply as the (simulated) insurer moves it. |

Also: the spoken language is **detected automatically** and the whole app switches to it; the
chat is **saved on the phone** (bill photos never are); a Profile page holds language,
insurance, chat history and help.

## AI is the core

```
Voice   ─ Sarvam Saarika (speech → text, language auto-detect) → Sarvam LLM → Sarvam Bulbul (text → speech)
Papers  ─ Gemini vision sorts + reads unlabelled photos → deterministic policy rules compute ₹ → Sarvam explains in the family's language
```

**AI explains; fixed rules decide the money; the insurer decides the claim.** The ₹ figures never
come from the LLM, so they are repeatable and auditable.

## Architecture

```
lib/
  core/       app_state (policy, bill check, claim; saved on device), config (languages, all UI text), theme
  models/     policy (sample plans), claim_report, chat_log (saved conversation), payout, journey
  services/   voice_service + saathi_voice (tap-to-talk, TTS, interruptible), backend (edge functions), translator
  screens/    home (the companion conversation), profile, result (bill check details), claim_summary
  widgets/    cards (bill result, claim status, speaker toggle), plans_view, ai_orb, pick_photo
supabase/functions/   (Deno, keys stay server-side)
  stt/ tts/      Sarvam Saarika / Bulbul
  policy-chat/   Saathi's brain: knows the family's plan, bill result and claim stage; returns reply + action
  check-claim/   Gemini reads the photos → rules compute ₹ and missing papers → localised summary
  translate/     UI text for languages beyond Telugu / Hindi / English
demo/sample-papers/  fictional SAMPLE hospital bill, discharge summary, pharmacy bill (+ a non-paper photo)
test/                payout rules, saved chat, language switching, plans kept in sync with the server rules
```

## Run

```bash
cp .env.example .env      # Supabase URL + anon key
flutter run --dart-define-from-file=.env
```

Server secrets live only in Supabase (never in the app or this repo):

```bash
supabase secrets set SARVAM_API_KEY=... GEMINI_API_KEY=...
supabase functions deploy stt tts policy-chat check-claim translate
```

To try the bill check, put the images from `demo/sample-papers/` on the phone and upload them together.

## Honest scope (prototype)

- Plans and the insurer are **simulated** with fictional sample policies; nothing is bought or submitted for real.
- Saathi guides, checks and explains; it **never decides a claim** and gives **no medical advice**.
- Health documents are read only after **explicit consent** (DPDP Act); photos are not stored.
- Saathi never asks for PINs, OTPs, passwords or bank details.
- Next: reading the family's own policy document, and the cashless approval / denial letter
  (out-of-pocket at discharge, switching a denied cashless claim to reimbursement).

The voice layer (`voice_service.dart`, `ai_orb.dart`, `stt`, `tts`) comes from our earlier project
AutoAssist (same authors).
