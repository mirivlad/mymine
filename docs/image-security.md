# Безопасность Docker-образов

## Аудит 2026-12-30

Повод: отчёт Arcane на tomas от 30.12.2026 (Trivy 0.77.0): landing — Brotli и libxslt, серверный образ — 24 критические находки. Production-контейнеры и стек при аудите не менялись. Сборки и проверки выполнялись только локально и в CI.

### Исходные находки Arcane (2026-12-27)

| Образ | CRITICAL | HIGH | Основные причины |
|---|---:|---:|---|
| `mymine:engineering-latest` | 24 | 334 | 21 CVE в `linux-libc-dev` (7.0.0-43.43), `scala-library` 2.13.1 (CVE-2022-36944), `gosu` со stdlib Go 1.24.6 (CVE-2025-68121), `bcprov-jdk18on` 1.84 (CVE-2026-8763) |
| `mymine-landing:latest` | 1 | 70 | `brotli-libs` 1.2.0 (CVE-2026-111497), `libxslt` 1.1.43-r3 (CVE-2026-125350, CVE-2026-87636, CVE-2026-9947), устаревшие пакеты Alpine |

### Сверка с официальными источниками и достижимость

- **Brotli (CVE-2026-111497)** — buffer overflow в декодере Brotli 1.0.3–1.2.0 (NVD); Alpine secdb v3.23 фиксит пакет в `brotli-libs` 1.2.1-r0. Обновление базового nginx закрывает находку.
- **libxslt (CVE-2026-125350, CVE-2026-87636, CVE-2026-9947)** — Alpine secdb v3.23 фиксит их в `libxslt` 1.1.43-r4 (в NVD это Chrome XML-уязвимости, пакетный фикс подтверждён официальной secdb Alpine). Заодно обновлены `libxml2` 2.13.9-r5, OpenSSL 3.5.10, curl 8.23 и другие пакеты.
- **linux-libc-dev (21 CVE, `7.0.0-43.43 → 7.0.0-48.48/56.56`)** — это kernel CVE из Ubuntu CVE tracker/USN (netfilter, NVMe, NFSd, ksmbd, Ceph, KVM, MPTCP и др.). В контейнере пакет содержит только userspace kernel headers, а не код ядра; тем не менее обновление базового образа обновляет пакет до 7.0.0-56.56. Оставшиеся в advisory DB записи без `FixedVersion` отфильтровываются `--ignore-unfixed` как неисправимые на стороне Ubuntu.
- **CVE-2022-36944 (`scala-library` 2.13.1)** — gadget chain в Scala, эксплуатируется только приложением, которое десериализует недоверенные Java-объекты. Пакет входит в `mc-image-helper` 1.84.0 (последний upstream release); helper вызывается только build/startup-скриптами с закреплёнными входами и не обрабатывает трафик игроков.
- **CVE-2025-68121 (`gosu`, Go 1.24.6)** — некорректная проверка TLS при session resumption. `gosu` 1.20 (последний upstream release) только меняет UID/GID и делает `exec`, TLS/сеть не использует.
- **CVE-2026-8763 (`bcprov-jdk18on` 1.84)** — Name Constraints bypass в Bouncy Castle. Входит в `mc-image-helper` 1.84.0; не player-facing инструмент.
- **BlueMap / `lz4-java` 1.10.1 (CVE-2026-106451)** — найдено Trivy в итоговом classic-образе. Требует локального атакующего с доступом к общему временному каталогу; в изолированном контейнере `/tmp` не достижимо из игрового трафика; BlueMap 5.30 (последняя для 26.3) пока также содержит lz4-java 1.10.1.

### Обновления

- `landing/Dockerfile`: `nginx:1.29-alpine` → `nginx:1.30-alpine@sha256:83cc137b...` (Alpine 3.24.4, nginx 1.30.9) и `apk upgrade --no-cache` перед установкой `dpkg python3 zstd`. Итоговый образ не содержит найденных уязвимостей (0 CRITICAL/HIGH/MEDIUM/LOW/UNKNOWN).
- `Dockerfile` (classic server): `itzg/minecraft-server:2026.12.2-java25@sha256:1c0beee3...`, добавлен `apt-get update && apt-get upgrade -y` для установки доступных security-обновлений Ubuntu 24.04. OpenJDK 25.0.5.1.
- `engineering/Dockerfile`: `itzg/minecraft-server:2026.12.2-java21@sha256:67c931d5...` (Ubuntu 26.04.1, OpenJDK 21.0.13.1, `linux-libc-dev` 7.0.0-56.56) и тот же `apt-get upgrade`.
- Версии модов и launcher не менялись: обновлений, устраняющих оставшиеся находки без смены совместимости, нет.

### Trivy до/после (Trivy 0.77.0, одна и та же БД)

Сравнение с `--ignore-unfixed` (политика CI) по числу исправимых находок:

| Образ | CRITICAL до → после | HIGH до → после | После `--ignore-unfixed` + `.trivyignore.yaml` |
|---|---|---|---|
| landing | 1 → 0 | 70 → 0 | 0 |
| classic | 4 → 3 | 132 → 48 | 0 |
| engineering | 24 → 3 | 335 → 52 | 0 |

Сырые счётчики без `--ignore-unfixed`: landing `1/70 → 0/0`, classic `4/133 → 21/431`, engineering `53/865 → 32/582` (CRITICAL/HIGH). Рост сырых чисел у classic/engineering — это неисправимые записи kernel CVE для `linux-libc-dev` без `FixedVersion`: новый базовый образ содержит пакет заголовков ядра, а сам контейнер ядро не поставляет. В CI они отфильтрованы `--ignore-unfixed`; оставшиеся 3 CRITICAL и 47 уникальных HIGH-записей в upstream-инструментах перечислены в `.trivyignore.yaml`.

### CI

`build` job в `.github/workflows/ci.yml` теперь собирает образ с `load: true` и проверяет его Trivy 0.77.0 (digest закреплён), `--severity CRITICAL,HIGH --ignore-unfixed --exit-code 1`. Исключения для неисправимых в актуальных upstream-образах находок лежат в `.trivyignore.yaml`: для каждого указаны package PURL, причина недостижимости и `expired_at` (повторный пересмотр не позднее 2027-06-30). Истёкшее исключение снова валит CI.

### Проверки

- `docker build --pull` для classic, engineering и landing;
- Trivy 0.77.0 для всех трёх итоговых образов (0 находок при политике CI);
- `docker compose config` для classic/engineering и Portainer stack;
- unit-тесты landing и `engineering/validate.py`;
- smoke-тесты classic и engineering серверов.
