# Help wanted

Only things we are sure we can't work out ourselves: they need closed Samsung/Qualcomm knowledge or signed code.
Everything we can still investigate lives in `TODO.md`. Details and dates are in `NOTES.md`.

## Fingerprint (Goodix GW9558)

- The sensor is reached only through a Samsung trusted app (TA) in TrustZone, `securefp`. Its command protocol and its signed TA are not public.
- Samsung's own Android library already runs on Linux here, in a small Android folder tree. It loads the TA and sends commands. Both ways to TrustZone then stop:
  - QTEE (mainline) loads the TA, but takes only about 4 KB per call. The TA wants 2 MB requests and 2 MB answers.
  - The older QSEECOM way has no such limit, but TrustZone refuses to load this TA there, with -47. `esecomm` gets the same answer. What we ruled out is in `NOTES.md`, 2026-12-02.
- Wanted: what -47 means, or what Android does before it loads `securefp`, or a way to hand large buffers to QTEE. `docs/fingerprint.md` has the whole picture.

## TrustZone PAS error codes

- TZ returns raw status codes that mainline maps to -EINVAL. For example, `a0 = 0xffcfffbb` (−0x300045) on `qcom_scm_pas_init_image` came from wrongly signed IPA firmware.
- There is no public table of these codes. A table would make every remaining TZ refusal (NPU, PAS 23) much quicker to debug.
