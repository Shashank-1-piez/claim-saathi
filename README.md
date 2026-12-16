# Claim Saathi

Voice-first health-claim helper for families in Tier 2/3 India (Telugu, Hindi, English).
Paytm Build for India AI Hackathon, Team Vediq. **Prototype in progress.**

## What it does
1. **Ask about my policy** by voice: Sarvam speech-to-text → Sarvam LLM → Sarvam text-to-speech
2. **Photograph policy, hospital bill, discharge summary**: AI reads them *(building)*
3. **Rejection-risk check** against policy rules, each risk with a reason and ₹ at risk *(building)*
4. **Pre-filled claim, pending-documents checklist, spoken summary**

The insurer side is simulated with a fictional sample policy. The AI only guides and checks;
the insurer decides the claim. Health documents are read only after explicit consent.

## Layout
```
lib/
  core/        config (app name, languages, strings), theme (all colours), app_state
  services/    voice_service.dart (mic + STT + TTS), saathi_voice.dart, backend.dart
  screens/     root_shell (bottom bar: Policies · Saathi mic · Bill check),
               policies, voice, bill_check, report, claim_summary
  widgets/     ai_orb.dart, lang_switch.dart
  models/      policy.dart (3 sample plans), claim_report.dart
supabase/functions/
  stt/ tts/      Sarvam Saarika / Bulbul
  policy-chat/   policy Q&A in the user's language
  check-claim/   Gemini reads the photos → fixed rules compute ₹ → Sarvam explains
```
The voice layer (`voice_service.dart`, `ai_orb.dart`, `stt`, `tts`) comes from our earlier
project AutoAssist (same authors).

## Run
```bash
cp .env.example .env      # fill in Supabase URL + anon key
flutter run --dart-define-from-file=.env
```
Server secrets (never in the app or repo):
```bash
supabase secrets set SARVAM_API_KEY=... GEMINI_API_KEY=...
supabase functions deploy stt tts policy-chat check-claim
```
