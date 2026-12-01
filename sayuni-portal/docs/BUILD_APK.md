# Kujenga APK — hali halisi na hatua zinazofuata

Nyaraka hii inaeleza kwa nini APK **haikujengwa** kwenye kikao hiki, kilichojaribiwa,
na nini cha kufanya ili ijengwe. Imeandikwa ili mtu anayefuata asianze kutoka mwanzo.

---

## Jibu la muda mfupi

| Swali | Jibu |
|---|---|
| Kuna APK ya kupakua sasa? | **Ndio** — `v1.0.1-demo` (10 Nov 2026) na `v1.0.0-release` (5 Nov 2026), kwenye GitHub Releases |
| Ina Silk/splash mpya? | **Hapana.** Ni za kabla ya kazi ya leo |
| Kwa nini haikujengwa leo? | Flutter stable imepandisha toolchain; repo iko kwenye Gradle/AGP za zamani, na kusasisha kunavunja plugins |
| Unaweza kuipakua hapa? | Hapana — sanduku hili linazuiwa kufikia `blob.core.windows.net`, ambako binaries za GitHub ziko |

---

## Kilichojaribiwa (runs 11, ~35 dakika CI)

| # | Badiliko | Matokeo |
|---|---|---|
| 1 | Hakuna — build ya kawaida | `Gradle 8.14 < Flutter's minimum 9.3.1` |
| 2 | Gradle 8.14 → 9.3.1 | `AGP 8.11.1 < Flutter's minimum 9.1.1` |
| 3 | AGP 8.11.1 → 9.1.1, Kotlin 2.2.20 → 2.3.0 | `audio_service` (compileSdk 33) inakataliwa na AGP 9 |
| 4 | Kuongeza compileSdk kwa plugins kwa reflection | `ApplicationExtension.getDefaultConfig()` |
| 5 | Kurudi kwenye baseline (`0402b84`) | `getDefaultConfig()` **bado** |
| 6 | Kuondoa `shaders:` kwenye pubspec | bado |
| 7 | Kuondoa `android.newDsl=false` | bado |
| 8 | Stacktrace / verbose logs | bado |

**Hitimisho:** hoja ya 4 (reflection hack) na 5–8 zote zilishindwa kwa sababu moja
inayofanana — `com.android.build.api.dsl.ApplicationDefaultConfig
com.android.build.api.dsl.ApplicationExtension.getDefaultConfig()` — hitilafu ya
signature ya DSL wakati wa kutathmini root project. Hii ndiyo dalili ya kitabu ya
**Flutter SDK na AGP ya mradi visivyolingana**, sio ya code ya app.

Ushahidi kwamba sio code yetu: runs zilizofanikiwa zote zilikuwa **10 Nov 2026**
(`350a91c`, `6ac3413`, `561f293`), na workflow ilikuwa `channel: 'stable'`. Flutter
stable imepanda mara kadhaa tangu wakati huo. Faili za Android kwenye repo ni
**byte-identical** na zile zilizojenga APK iliyopo.

---

## Kwa nini sikuendelea kubahatisha

Kila jaribio linagharimu ~5 dakika CI, na njia ya kutatua hii ni:

1. **Kufunga toleo la Flutter** (`.flutter-version` au `flutter-version:` kwenye
   `subosito/flutter-action`) kwenye toleo lililojenga `350a91c`. Hilo linahitaji
   kujua toleo lake — na metadata ya matoleo ya Flutter
   (`storage.googleapis.com/flutter_infra_release/...`) haipatikani kutoka sanduku hili.
2. **Au kusasisha plugins** (`audio_service`, `just_audio`) kwenda matoleo yenye
   AGP 9 — vinahitaji `pub.dev`, ambayo pia haipatikani hapa.

Zote mbili zinahitaji mtandao ambao sanduku hili hana au host ambazo hazipo
kwenye ruhusa yake. Kubahatisha zaidi ni kupoteza muda wa CI bila uhakika.

---

## Hatua sahihi (kwenye mashine yenye mtandao)

```bash
# 1. Chagua moja: funga Flutter, au sasisha plugins.

# (a) Funga Flutter kwenye toleo lililojenga APK ya 10 Nov.
#     Angalia kwenye run 42818465816 → "Verify Flutter Version".
cd sayuni && flutter --version

# (b) Au sasisha toolchain yote:
cd sayuni
flutter pub upgrade --major-versions   # audio_service, just_audio → AGP 9 releases
# kisha: android/gradle/wrapper → 9.3.1+, settings.gradle.kts → AGP 9.1.1+

# 2. Jenga
flutter build apk --debug      # au --release ukiwa na keystore

# 3. Thibitisha kwa macho (sanduku hili halikuweza)
#    - splash: dirisha la launch linafanana na splash, hakuna flash nyeupe
#    - silk: inaonekana nyuma ya onboarding
#    - sauti: redio na mahubiri bado vinasikika (audio_service!)
```

**Muhimu:** ukibadilisha `audio_service`/`just_audio`, jaribu **kusikiliza redio na
mahubiri** kabla ya ku-release. Hicho ndicho kilichozuia AGP 9, na ndicho
kitakachovunjika kimya kimya ikiwa hakijajaribiwa.

---

## Kilichoboreshwa kwenye CI (kinabaki)

Workflow sasa inatoa hitilafu kama **annotation** inayosomeka kupitia API, PR na
`gh`, badala ya `Process completed with exit code 1`:

```bash
gh api repos/{owner}/{repo}/check-runs/{id}/annotations
```

Hii ndiyo iliyofanya uchunguzi huu uwezekane kabisa — log za job ziko kwenye blob
storage ambayo haipatikani. Pia kuna hatua ya `Analyze (Dart, advisory)`:
inatoa taarifa, **haiwezi kuzuia build** (repo ina issues 497, karibu zote
`withOpacity is deprecated`).

`--android-skip-build-dependency-validation` imewekwa kwenye amri ya build, ikiwa
na maelezo ya kwa nini na lini kuiondoa.

---

## Ukweli kuhusu GitHub Releases

APK zilizopo **hazina** Silk, Grain wala splash mpya. Zinajumuisha kazi ya awali
(arifa, Firebase, PDF) tu ikiwa zilijengwa kutoka `main` baada ya PR #9 kuunganishwa
— ambayo **haijaunganishwa**. Hivyo:

- `v1.0.1-demo` (10 Nov) = kabla ya PR #9 → **haina** marekebisho ya Firebase/arifa.
- APK yenye kazi ya leo = **haipo bado**.

Ili kuipata, PR #9 iunganishwe kwanza, kisha workflow ijenge kutoka `main` — au
ijengwe kwa mkono kwa hatua zilizo hapo juu.
