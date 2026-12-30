# Безопасность Docker-образов

## Аудит 2026-12-30

Повод: отчёт Arcane на tomas от 30.12.2026 (Trivy 0.77.0): landing — Brotli и libxslt, серверный образ — 24 критические находки. Production-контейнеры и стек при аудите не менялись. Сборки и проверки выполнялись локально и в CI.

## Политика сканирования образов

- **Никакого глобального `--ignore-unfixed`.** Каждый итоговый образ сканируется полностью, со всеми severity и без файла исключений; полный JSON-отчёт сохраняется как artifact CI/release вместе с метаданными (image ID, Trivy version, время, commit SHA).
- **Блокирующий gate:** отдельный скан `CRITICAL,HIGH` (включая unfixed) с явным `.trivyignore.yaml` и `--exit-code 1`. Любая новая критическая/высокая находка, не перечисленная явно, валит CI/release. Все текущие исключения — конкретные CVE с component/PURL, путём (где применимо), обоснованием недостижимости и статусом upstream; срок пересмотра — **30 дней** (`expired_at: 2027-01-29`). Истёкшая запись снова валит gate.
- **CI:** build job собирает образ с `load: true`, запускает `scripts/trivy-scan.sh` и загружает полный scan artifact (`actions/upload-artifact`, даже если gate упал).
- **Release:** jobs `server`, `engineering-server`, `landing` только собирают образ (`load: true`, `push: false`), сканируют именно его тем же `scripts/trivy-scan.sh` и сохраняют два artifact: полный Trivy-отчёт и проверенный образ (`image.tar`, `tags.txt`, `image-id.txt`). Единый job `publish-images` с `needs: [server, engineering-server, landing]` загружает все три образа без пересборки, проверяет, что каждый записанный тег разрешается в записанный image ID, проверяет отсутствие дублей тегов и только после этого логинится в GHCR и пушит все теги, включая `latest`/`classic-latest`/`engineering-latest`. При отказе любого gate job `publish-images` пропускается — не выполняется ни одного `docker push`; `release-assets` зависит от `publish-images` и также пропускается.

## Исходные находки Arcane (2026-12-27)

| Образ | CRITICAL | HIGH | Основные причины |
|---|---:|---:|---|
| `mymine:engineering-latest` | 24 | 334 | 21 CVE в `linux-libc-dev` (7.0.0-43.43), `scala-library` 2.13.1 (CVE-2022-36944), `gosu` со stdlib Go 1.24.6 (CVE-2025-68121), `bcprov-jdk18on` 1.84 (CVE-2026-8763) |
| `mymine-landing:latest` | 1 | 70 | `brotli-libs` 1.2.0 (CVE-2026-111497), `libxslt` 1.1.43-r3 (CVE-2026-125350, CVE-2026-87636, CVE-2026-9947), устаревшие пакеты Alpine |

## Сверка с официальными источниками

- **Brotli CVE-2026-111497** — buffer overflow в декодере Brotli 1.0.3–1.2.0 (NVD); Alpine secdb v3.23 фиксит `brotli-libs` в 1.2.1-r0. Закрыто обновлением базового nginx.
- **libxslt CVE-2026-125350 / CVE-2026-87636 / CVE-2026-9947** — Alpine secdb v3.23 фиксит `libxslt` в 1.1.43-r4 (в NVD это Chrome XML-уязвимости, пакетный фикс подтверждён secdb Alpine); заодно обновлены `libxml2` 2.13.9-r5, OpenSSL 3.5.10, curl 8.23 и др.
- **linux-libc-dev (21 CVE, `7.0.0-43.43 → 7.0.0-48.48/56.56`)** — kernel CVE из Ubuntu CVE tracker/USN. Пакет содержит только userspace kernel headers; в runtime-образах сервера он больше не устанавливается (`apt-get purge linux-libc-dev`, удаляются только dev-заголовки `libc6-dev`/`libpcap0.8-dev`). Это не скрывает CVE: пакет физически отсутствует и в полном scan artifact его находок нет.
- **CVE-2022-36944 (`scala-library` 2.13.1)** — gadget chain только при десериализации недоверенных Java-объектов. Входит в `mc-image-helper` 1.84.0 (последний upstream release, 2026-12-23); helper работает только на build/startup с закреплёнными входами и не доступен из игрового трафика.
- **CVE-2025-68121 (`gosu`, Go 1.24.6)** — некорректная проверка TLS при session resumption. `gosu` 1.20 (последний upstream release, 2026-10-25) только меняет UID/GID и делает `exec`, TLS/сеть не использует.
- **CVE-2026-8763 (`bcprov-jdk18on` 1.84)** — Name Constraints bypass; входит в `mc-image-helper` 1.84.0, не player-facing.
- **CVE-2026-111497 в Ubuntu 26.04 Ghostscript 10.06.0** — Ubuntu CVE tracker: `resolute_ghostscript: needed`, upstream Ghostscript 10.07.1 содержит фикс, но фиксированного пакета Ubuntu 26.04 пока нет. MyMine entrypoint не запускает Ghostscript/ImageMagick/Netpbm и не принимает PostScript/PDF от игроков; находка явно исключена по CVE/пакетам/путям `/usr/bin/gs` и `/usr/lib/x86_64-linux-gnu/libgs.so.10.06`.
- **BlueMap `lz4-java` 1.10.1 (CVE-2026-106451)** — shaded внутри `bluemap-5.29-fabric.jar`; BlueMap 5.30 для 26.3 также содержит 1.10.1. Нужен локальный атакующий с доступом к общему temp-каталогу; `/tmp` контейнера изолирован, игровой трафик не задействован; upstream lz4-java 1.11.4 ещё не включён в BlueMap.

## Обновления

- `landing/Dockerfile`: `nginx:1.30-alpine@sha256:83cc137b…` (Alpine 3.24.4, nginx 1.30.9) + `apk upgrade --no-cache` перед `apk add --no-cache dpkg python3 zstd`.
- `Dockerfile` (classic): `itzg/minecraft-server:2026.12.2-java25@sha256:1c0beee3…` (Ubuntu 24.04.5, OpenJDK 25.0.5.1) + `apt-get upgrade -y` и purge `linux-libc-dev`.
- `engineering/Dockerfile`: `itzg/minecraft-server:2026.12.2-java21@sha256:67c931d5…` (Ubuntu 26.04.1, OpenJDK 21.0.13.1) + `apt-get upgrade -y` и purge `linux-libc-dev`.
- Версии модов и launcher не менялись: обновлений, устраняющих оставшиеся находки без смены совместимости, нет.

## Trivy до/после (Trivy 0.77.0, одна и та же БД)

До — образы `ghcr.io/mirivlad/mymine:{classic,engineering}-latest` и `mymine-landing:latest` (0.4.14); после — локальные сборки с `--pull`. Полный скан, все severity, без `--ignore-unfixed`:

| Образ | CRITICAL до → после | HIGH до → после | MEDIUM до → после | LOW до → после | UNKNOWN до → после |
|---|---:|---:|---:|---:|---:|
| landing | 1 → 0 | 70 → 0 | 96 → 0 | 112 → 0 | 2 → 0 |
| classic | 4 → 3 | 132 → 48 | 2572 → 1441 | 104 → 20 | 1 → 0 |
| engineering | 53 → 3 | 865 → 56 | 2988 → 1282 | 1677 → 23 | 0 → 0 |

В after-образах:
- landing — 0 находок всех severity;
- classic — 48 HIGH + 3 CRITICAL, все покрыты явными исключениями `.trivyignore.yaml` (upstream jars/Go/BlueMap), unfixed CRITICAL/HIGH нет;
- engineering — 52 HIGH + 3 CRITICAL в upstream-инструментах + 4 HIGH Ghostscript CVE-2026-111497 (unfixed в Ubuntu 26.04); все 59 находок покрыты явными исключениями. Новые/другие CRITICAL/HIGH не подавляются и валят gate (проверено на старом образе engineering-latest: gate завершился с exit 1).

## Исключения `.trivyignore.yaml`

60 записей (по CVE + компоненту/пути), срок пересмотра **2027-01-29** (30 дней), у каждой — `purls`, `paths` где применимо, `statement` с компонентом, путём, достижимостью и upstream, `expired_at`:

- **mc-image-helper 1.84.0 jars** (14 CVE): `scala-library` 2.13.1, `bcprov-jdk18on` 1.84, `jackson-core/databind` 3.1.3, `micrometer-core` 1.16.5 — последний upstream release, build/startup-only tooling.
- **gosu 1.20 / Go 1.24.6** (30 CVE) — последний upstream release, только смена UID/GID и exec.
- **rcon-cli / Go 1.27.4 + x/text** (6 CVE) — operator-only локальный RCON-клиент из последнего itzg base.
- **pebble / Go 1.27.3** (5 CVE, engineering) — неиспользуемый ACME test binary из itzg base.
- **BlueMap 5.29 shaded lz4-java 1.10.1** (1 CVE, classic) — локальный race в temp, не достижим из игрового трафика; BlueMap 5.30 ещё с 1.10.1.
- **Ubuntu 26.04 Ghostscript/libgs10 10.06.0** (CVE-2026-111497, 4 пакета, engineering) — Ubuntu fix ещё не выпущен, upstream Ghostscript 10.07.1 исправлен; компонент не вызывается entrypoint’ом и не принимает недоверенный ввод.

## Проверки

- `docker build --pull` classic, engineering и landing после изменений;
- полные Trivy-сканы до/после, gate с `.trivyignore.yaml` без `--ignore-unfixed` (exit 0 на итоговых образах, exit 1 на старом образе с новыми находками);
- `docker compose config` classic/engineering и Portainer stack; unit-тесты landing; `engineering/validate.py`;
- smoke/проверки classic, engineering и landing в CI (server-smoke, engineering smoke workflow, landing container/launcher tests) и локальные lightweight-проверки образов.
