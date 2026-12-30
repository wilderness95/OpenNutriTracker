# Kalórianapló – az OpenNutriTracker magyar forkja

Ez a [simonoppowa/OpenNutriTracker](https://github.com/simonoppowa/OpenNutriTracker) **módosított változata**, 2026. december 29. óta
önállóan fejlesztve. Nem hivatalos kiadás, az eredeti projekt nem támogatja. Licence változatlanul [GPLv3](LICENSE).

## Mi más itt

| | Eredeti | Fork |
|---|---|---|
| Név | OpenNutriTracker | Kalórianapló |
| Android-azonosító | `com.opennutritracker.ont.opennutritracker` | `io.github.wilderness95.kalorianaplo` |
| Platform | Android, iOS | csak Android |
| Alapétel-adatbázis | a projekt saját Supabase szervere | 717 alapétel és 221 magyar fogás a telefonon, szerver nélkül |
| Lépésszám | nincs | napi lépések a Health Connectből (kezdőképernyő, napló, trendek) |
| Termékkeresés | az eszköz országát részesíti előnyben | magyar terméktár a telefonon, választható ország, „Csak magyar termékek” szűrő |
| Kezdőlap | gyűrű, gombok és négy külön lista egymás alatt | egy képernyőn a nap, lásd [Kezdőlap](#kezdőlap) |
| Testméretek | nincs | 12 testrész centiben, céllal és grafikonnal |
| Export | JSON és CSV, a profil, a víz és a böjt nélkül | teljes mentés, Excel és CSV |
| Kezelés | menü nyílik a + gombra, törlés hosszú nyomásra, újratöltéskor töltőkarika | lásd [Gyorsabb kezelés](#gyorsabb-kezelés) |
| Hibajelentés, forráskód link | eredeti projekt | ez a repó |
| CI | áruházi kiadás, Weblate | `Fork CI`: elemzés, tesztek, APK, kiadás |

A Kotlin-csomagnevek (`namespace`) szándékosan az eredetiek, hogy a frissítések ütközés nélkül behúzhatók legyenek.
Ugyanezért a fork saját kódja külön mappákba kerül: `lib/features/hu_*`, `assets/fork_icon`.

## Lépésszám

Beállítások → Health Connect → *Lépésszám szinkronizálása*. Alapból ki van kapcsolva, és a `READ_STEPS` engedélyt csak
bekapcsoláskor kéri. Az eredeti app a Google Play szabályai miatt vette ki ezt az engedélyt; ez a fork nem kerül fel oda.

- Alapból a Health Connect napi összesítését olvassa az app, ez a telefon és az óra lépéseit időpont szerint egyesíti.
- *Lépések forrása*: kiválasztható egyetlen app, például az OHealth. Az OHealth a beszámolók szerint a napi lépéseket egy
  00:00–23:59 közötti bejegyzésként írja be, és ezt az egyesítés nem tudja kezelni: a telefon lépései részben
  hozzáadódnának. Ha van órás app, a választó a szinkronizálás bekapcsolásakor magától megjelenik.
- Az egész napot kitöltő edzéseket (az OHealth automatikusan felismert sétái) az edzésimport kihagyja, mert a teljes nap
  kalóriáját kapnák meg.
- Első alkalommal az utolsó 30 nap jön át, utána az app minden megnyitásakor az új lépések.
- A lépések alapból **nem** növelik a kalóriakeretet, mert az aktivitási szint már számol velük. Külön kapcsolóval a szint
  feletti lépések beszámíthatók (5000 / 7500 / 10 000 / 12 500 lépés felett, a négy szint sorrendjében). Az importált
  edzések közben megtett lépések ilyenkor kimaradnak.
- A JSON-export a `hu_steps.json` fájlban viszi a lépéseket és a napi célt. Az eredeti app ezt a fájlt figyelmen kívül hagyja.

## Magyar terméktár

A Magyarországon árult, hihető tápértékű termékek az appban vannak (`assets/hu_food/products.tsv.gz`), így internet nélkül
is kereshetők és beolvashatók. A találatok elejére kerülnek, utánuk jönnek az élő Open Food Facts találatok; egy termék
megnyitásakor az app a friss adatot kéri le. Csak akkor használja, ha a keresés országa Magyarország.

- Készítése: `tool/hu_food/build_products.py`. A *Hungarian products* workflow havonta újraépíti, és a `hu-food-data`
  kiadásba tölti. Forkban az időzített futást egyszer kézzel kell engedélyezni: *Actions → Hungarian products → Enable
  workflow*, majd *Run workflow*.
- Az app egy hónapnál régebbi listánál, legfeljebb hetente, keresés közben nézi meg az újat (kb. 0,5 MB). Kézzel:
  *Beállítások → Élelmiszer-adatbázisok → Magyar termékek a telefonon*.
- Az adat az Open Food Factsből származik, a licence [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/).

## Alapételek és magyar fogások

Márka nélküli ételek és receptből számolt fogások, magyar névvel, szokásos adagokkal (`assets/hu_food/basics.tsv.gz`).
Internet nélkül kereshetők, más nevükön is („krumpli” → „Krumpli (burgonya), főtt”). Az eredeti alapétel-szerver helyére
kerültek: ugyanott jelennek meg, és a szöveges bevitel is ezekből dolgozik.

- Tartalma a `tool/hu_food/` mappában szerkeszthető: `basics.txt` (alapételek), `dishes.txt` (fogások receptje) és
  `ingredients.txt` (a hozzávalók). A sorok felépítését a fájlok eleje írja le. Egy étel azonosítója ne változzon, mert a
  napló erre hivatkozik.
- Újraépítés: a BLS 4.0 zipje a <https://blsdb.de/download> oldalról, majd
  `python3 tool/hu_food/build_basics.py <zip> assets/hu_food/basics.tsv.gz` (kell hozzá: `pip install openpyxl`).
- A tápértékek forrása, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) licenccel, átdolgozva: Max Rubner-Institut
  (2025): Bundeslebensmittelschlüssel (BLS), Version 4.0 – Deutsche Nährstoffdatenbank. Karlsruhe.
  DOI: [10.25826/Data20251217-134202-0](https://doi.org/10.25826/Data20251217-134202-0).
- Ami abban a táblában nincs meg (például Túró Rudi, párizsi), ott a magyar termékek címkéinek jellemző értéke áll, az
  Open Food Facts alapján.
- A fogások értéke a recepttől függ, a saját konyhában készülté ettől eltérhet.

## Pultos áruk vonalkódja

A mérleg címkéjén minden csomag kódja más. Az app a 23, 25, 27, 28 és 29 kezdetű kódokból kiolvassa a termék számát, így a
listában vagy a saját ételek között egy másik csomag alapján is megtalálja. Ha a kódban a tömeg van, azt írja be mennyiségnek.
Kódja: `lib/features/hu_food/domain/weighed_barcode.dart`.

A felépítés nem hivatalos leírásból származik, hanem a listában lévő kb. 90 ilyen termékből: két számjegy a fajta, öt a
termék, öt a tömeg grammban, egy az ellenőrző számjegy. A 25 kezdetűeknél (a SPAR pékáruja) a szám nem tömeg, feltehetően ár,
ezért ott a mennyiség a szokásos. A 20, 21 és 22 kezdetű kódokat boltonként másra használják, ezeket nem bontja szét.

## Gyorsabb kezelés

Kódja: `lib/features/hu_flow/`. A meglévő fájlokban csak bekötések vannak.

- A **+** gomb egyből a keresőt nyitja, a napszakhoz illő étkezéssel. Az étkezés a kereső címére koppintva váltható, itt van a
  tevékenység és a recept is. Az eredeti menü a + hosszú nyomásával jön elő.
- A kereső minden leütésre azonnal mutatja a telefonon lévő termékeket. Az internetes találatok ezek alá érkeznek, így nem
  ugrik el a sor az ujj alól. Az internetes keresés továbbra is csak a gépelés szünetében indul.
- Balra húzásra törlődik a bejegyzés az étkezés oldalán és a naplóban, 5 másodpercig visszavonható.
- A kezdőképernyő, a napló, a profil és a trendek újratöltés közben a képernyőn maradnak, a gyűrű és a sávok a régi értéktől
  mozdulnak az újig.
- Finom rezgés naplózáskor, beolvasáskor és a napi cél (kalória, víz, lépés) elérésekor.

## Kezdőlap

Kódja: `lib/features/hu_home/`. A `main_screen.dart` az eredeti `HomePage` helyett ezt mutatja, ugyanarra a `HomeBloc`-ra építve.
Az eredeti `lib/features/home/home_page.dart` és `dashboard_widget.dart` érintetlenül a helyén maradt, így a frissítések nem
ütköznek benne. Ha az eredeti kezdőlap új funkciót kap, azt ide külön kell átvenni.

- Felül az utolsó hét nap, napi gyűrűkkel; koppintásra a napló az adott napot nyitja. Mellette a sorozat: hány napja sikerül
  egyhuzamban a cél közelében maradni (ugyanaz a szabály, mint a napló színeinél). A mai nap csak növelheti.
- Egy sor egy étkezés. A sorra koppintva az étkezés oldala nyílik, az eredeti listával (szerkesztés, törlés, megosztás). Nyomva
  tartott étel ott másik étkezésbe húzható.

## Testméretek

*Profil → Testméretek*, kódja: `lib/features/hu_body/`. Derék, has, csípő, mellkas, váll, nyak, felkar, comb és vádli, centiben,
testrészenként saját céllal. A trendeknél külön kártyán is látszik. A Health Connecttel nem szinkronizál, csak az appban
és az exportban van meg.

## Export

*Beállítások → Alkalmazásadatok exportálása/importálása*, kódja: `lib/features/hu_export/`.

- **Mentés**: minden adat egy zipben, képekkel, visszatölthető. A beállítások (téma, nyelv, mértékegység, emlékeztetők) nincsenek
  benne. A fájlok leírása: [docs/export-format.md](docs/export-format.md#fork-files).
- **Excel**: egy munkafüzet, adatfajtánként egy lappal. Nem tölthető vissza.
- **CSV**: az eredeti app formátuma, változatlanul.

## Mit küld el az app

Mint az eredeti, plusz két dolog:

- Bekapcsolt „Csak magyar termékek” szűrőnél a keresés mellé a kiválasztott ország is elmegy az Open Food Factsnek.
  Kikapcsolva az ország nem hagyja el a telefont. A lépésszám soha.
- A terméktár frissítésekor az app letölt egy fájlt a GitHubról. Ebben nincs adat a felhasználóról.

## Kiadás

Egyszer kell beállítani:

1. Aláírókulcs (Java vagy Android Studio kell hozzá):
   `keytool -genkeypair -v -keystore kalorianaplo.jks -alias kalorianaplo -keyalg RSA -keysize 4096 -validity 10000`.
   A fájlt és a jelszót őrizd meg: más kulccsal aláírt APK nem telepíthető a régi fölé, újratelepítéskor pedig a napló
   elvész.
2. *Settings → Secrets and variables → Actions* alatt négy secret: `ANDROID_KEYSTORE_BASE64` (`base64 -w0
   kalorianaplo.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` (ugyanaz a jelszó).

Minden kiadásnál: *Actions → Fork CI → Run workflow*, ág: `main`, verzió: például `1.0.0`. Ha minden ellenőrzés zöld,
az aláírt `kalorianaplo.apk` megjelenik a *Releases* alatt, `hu-v1.0.0` taggel. A `hu-v…` tag feltöltése ugyanezt indítja.

Az APK 64 bites ARM telefonokra készül (gyakorlatilag minden mai készülék), Android 8.0-tól.

## Frissítés az eredetiből

```bash
git remote add upstream https://github.com/simonoppowa/OpenNutriTracker.git   # egyszer
git fetch upstream main
git merge FETCH_HEAD
```

- Ha egy törölt workflow ütközik: `git rm .github/workflows/<fájl>`.
- Ha egy `.arb` fájl ütközik az `appTitle` vagy a `notificationsDailyReminderTitle` sornál: a „Kalórianapló” marad.
- A magyar szövegek közvetlenül a `lib/l10n/intl_hu.arb` fájlban készülnek, itt nincs Weblate. Ütközésnél a magyar szövegből
  általában ez a változat a jó. Új kulcsok jöhetnek az eredetiből: ezek angolul jelennek meg, amíg nincs fordításuk.

## Fejlesztői indítás

```bash
cp .env.example .env
flutter pub get && flutter gen-l10n && dart run build_runner build
flutter run --flavor develop
```

A rögzített Flutter-verzió a `.fvmrc` fájlban van. Ha a `.env` a mintaértékeket tartalmazza, az app alapétel-szerver nélkül indul,
a telefonon lévő alapételekkel.
