# Third-party components, provenance and disclaimer

This repository contains original glue code, documentation and patches for a
rooted Yandex Station Max. It does **not** ship third-party binaries, APKs,
SDK archives or firmware images; get them from their upstream projects:

- **Mali GPU exploit / offsets** — [qprots/station-max](https://github.com/qprots/station-max)
  (CVE-2022-36449). Binary `permissive` is built from that project.
- **ADB activation via DNS** — [krevetkqqq/lite-kit](https://github.com/krevetkqqq/lite-kit).
- **scrcpy** — [Genymobile/scrcpy](https://github.com/Genymobile/scrcpy) (Apache-2.0).
- **Dropbear SSH** — [mkj/dropbear](https://github.com/mkj/dropbear) (MIT-style).
- **librespot** — [librespot-org/librespot](https://github.com/librespot-org/librespot) (MIT).
- **shairport-sync / nqptp** — [mikebrady](https://github.com/mikebrady) (GPL/ MIT).
- **SmartTube** — [yuliskov/SmartTube](https://github.com/yuliskov/SmartTube) (Apache-2.0).
- **FkCensorData / F_ckCensor** — [fcensor-data](https://github.com/fcensor-data/FkCensorData),
  [S4YN3X](https://github.com/S4YN3X/F_ckCensor).

Configs derived from the above keep their respective licenses.

## Trademarks

Yandex, Alice, Yandex Station and related marks are trademarks of Yandex.
Gemini and Google are trademarks of Google LLC. All other product names are
trademarks of their respective owners. This project is not affiliated with,
endorsed by or sponsored by Yandex or Google.

## Disclaimer

The code is provided **as is**, without warranty of any kind. Rooting and
modifying the device voids warranties, can break OTA/security updates and can
brick the hardware. Use it only on devices you own, in your own network, and at
your own risk. The authors are not responsible for any damage, data loss or
legal consequences.

## Secrets

No API keys, SSH private keys, keystores, device identifiers or firmware
archives are included. If you find a leaked secret in the history, open an
issue and rotate it immediately.
