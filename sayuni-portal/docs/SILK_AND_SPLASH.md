# Silk, grain, na splash — mwonekano wa kuingia

Nyaraka hii inaeleza sehemu mpya za mwonekano zilizoongezwa kwenye portal na
kwenye app, kwa nini zipo, na jinsi ya kuzibadilisha au kuzizima.

---

## 1. Silk — nini na wapi

Nguo ya hariri inayotiririka, inayochorwa kwenye GPU kwa fragment shader.
Chanzo: React Bits `<Silk />` (JavaScript + CSS variant), imebadilishwa kwa
TypeScript na kuhamishiwa pia kwenye Dart.

| Mahali | Faili | Lini inaonekana |
|---|---|---|
| Portal (browser) | `src/components/ui/Silk.tsx` + `silkShaders.ts` + `Silk.css` | Skrini ya kuingia na boot splash pekee |
| App (Flutter) | `lib/core/widgets/silk/silk_backdrop.dart` + `shaders/silk.frag` | Splash na onboarding pekee |

**Haijawekwa kwenye portal ya mtu aliyekwisha ingia.** Sababu: ni canvas ya
skrini nzima inayochora kila frame; kuiweka nyuma ya jedwali la waumini
kungepunguza maisha ya betri ya simu ya kiongozi bila faida yoyote ya
mwonekano.

### Tofauti na toleo la awali la React Bits

| Kitu | Kwenye toleo la awali | Hapa | Kwa nini |
|---|---|---|---|
| Lugha | `.jsx` | `.tsx` | `tsconfig` ina `noEmit`, `allowJs` haipo — `.jsx` haingekaguliwa na `tsc` |
| Kufuata kipanya | `mouseInteraction`, `clickRipple`, ripples 4 | Portal: ipo. App: **haipo** | Hakuna kipanya kwenye simu, na array uniforms haziungwi mkono kwa uhakika na shader compiler ya Flutter |
| Reduced motion | `intro`, mtiririko, ripple | `uTime = 0`, `uFold = 1` | Mtumiaji aliyeomba kutokuwa na mwendo hapaswi kupata nguo inayotiririka |
| WebGL2 haipo | canvas tupu | gradient ya rangi sawa | Skrini ya kuingia isiyojaa ni hasara ya urembo; tupu ni hitilafu |
| Ref wakati wa render | `settingsRef.current = {...}` mwendo wa render | `useEffect` | React 19 inakataza; linter ya mradi ilikamata |

### Njia ya haraka ya kuizima

Portal:

```tsx
// AuthModal.tsx
const onSilk = !onClose;          // weka `false` kuondoa silk kabisa
```

App:

```dart
SilkBackdrop(enabled: false, ...)  // gradient pekee, hakuna shader
```

### Kipimo cha usalama

`npm run test:silk` inalinganisha `shaders/silk.frag` na
`silk_backdrop.dart` na kuhakikisha kila uniform ina mwandishi mmoja, **kwa
mpangilio sawa**, jumla ya floats ikilingana, hakuna array uniforms, na
reduced-motion inafanya kazi.

Hii ni muhimu kwa sababu Impeller inaunganisha uniforms **kwa nafasi (index)**,
sio kwa jina. Ukiongeza uniform katikati ya shader, app bado inajengwa, bado
inaendesha, na inachora rangi zisizo sahihi kimya kimya. Kipimo hicho
kimejaribiwa: kuongeza `uniform float uSneaky;` katikati kunaleta
`float count mismatch: shader declares 24, painter writes 23`.

---

## 2. Grain — nafaka ya filamu

Nafaka nyembamba juu ya uso wa rangi moja, ili sehemu kubwa zisizo na kitu
zisionekane kama gradient tupu.

| Mahali | Faili | Teknolojia |
|---|---|---|
| Portal | `.silk-grain` kwenye `Silk.css` | SVG `feTurbulence` ya ndani, inajirudia kila 180px, inasogea kwa hatua 4 |
| App | `lib/core/widgets/silk/grain_overlay.dart` | `CustomPainter` inayochora dots 1px kutoka seed isiyobadilika |

**Seed ni ya kudumu** kwa makusudi: nafaka inayotetemeka tofauti kila launch
inaonekana kama hitilafu ya uchoraji, sio kama filamu. Kwenye app, dots
zinasogea pamoja (si kuzaliwa upya kila frame), ndiyo sababu haionekani kama
"TV static" nyuma ya maandishi.

Udhibiti: `GrainOverlay(opacity: 0.09, density: 7)`. Zaidi ya `0.18`
inaanza kuonekana kama vumbi kwenye skrini.

---

## 3. Splash — kuwasili

### Portal

| Hatua | Kilichokuwa | Kilicho sasa |
|---|---|---|
| Kabla ya auth | Mstari mmoja wa maandishi ya kijivu: "Zion Jerusalem Portal..." | `BootSplash`: alama ya kanisa, jina, mstari unaopita — juu ya silk |
| Skrini ya kuingia | Paneli nyeupe katikati ya giza | Kadi ya kioo (`auth-on-silk`) juu ya silk, ikiingia kwa blur+slide, mashamba yakifuata kwa 160/230/300ms |
| Mabadiliko | Kushuka ghafla | Fade — silk ile ile inabaki nyuma |

Splash inaondoka baada ya **1.4s** bila kujali auth imejibu au la. Mtandao wa
pole hauwezi kumfunga mtumiaji nyuma ya splash.

### App (Flutter)

| Tabaka | Faili | Lini |
|---|---|---|
| Dirisha la Android (kabla ya Flutter) | `android/app/src/main/res/drawable*/launch_background.xml` + `values/colors.xml` | Mara ya kubonyeza icon |
| Web boot (kabla ya engine) | `sayuni/web/index.html` `#sayuni-boot` | Kwenye browser pekee |
| Splash ya Flutter | `lib/core/widgets/silk/sayuni_splash.dart` | Sekunde 1.5 baada ya `runApp` |

Awali dirisha la Android lilikuwa **nyeupe** (light) au **nyeusi** (dark), kisha
Flutter ikaanza kuchora — kwa hivyo kila kuanzisha kulikuwa na "flash" mbili.
Sasa rangi ya dirisha (`#F8FAFC` / `#04070F`) inafanana na splash, na
`ic_launcher` inaonekana katikati, kwa hivyo mpito ni mmoja.

**Muda wa splash ni 1.5s kwa makusudi.** `main()` bado inaita `runApp` mara
moja na kuendelea kuanzisha Firebase/audio/sync nyuma. Splash haicheleweshi
kuanzisha — inajaza pengo. Kila huduma inashughulikia kushindwa yenyewe
(`_initBackgroundServices`), kwa hivyo hakuna kinachosubiriwa.

Badilisha muda: `_SayuniAppState._splashHold` ndani ya `lib/main.dart`.

---

## 4. Uthibitisho

| Amri | Matokeo |
|---|---|
| `npm run test:silk` | 5/5 (uniform order, hakuna arrays, reduced motion, fallback, pubspec) |
| `npm test` | 16 + 16 + 16 + 5 = 53 checks |
| `tsc -b` | safi |
| `npm run lint` | 0 errors, 14 warnings (zilizopo awali) |
| `npm run build` | safi |
| Kujaribu Silk kwenye browser halisi | **haijafanyika** — sanduku hili halina browser. Iliyothibitishwa: modules zote zina-serve (200), na bundle ina-mount kwenye jsdom bila hitilafu (njia ya fallback, kwa kuwa jsdom haina WebGL) |

**Haijathibitishwa:** uchoraji halisi wa GPU (WebGL2 kwenye browser, Impeller
kwenye APK) haukuweza kuonekana hapa. Kabla ya ku-release, fungua portal na
uangalie skrini ya kuingia; jenga APK na uangalie splash.
