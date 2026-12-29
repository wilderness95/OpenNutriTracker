# Kalórianapló – az OpenNutriTracker magyar forkja

Ez a [simonoppowa/OpenNutriTracker](https://github.com/simonoppowa/OpenNutriTracker) **módosított változata**, 2026. december 29. óta
önállóan fejlesztve. Nem hivatalos kiadás, az eredeti projekt nem támogatja. Licence változatlanul [GPLv3](LICENSE).

## Mi más itt

| | Eredeti | Fork |
|---|---|---|
| Név | OpenNutriTracker | Kalórianapló |
| Android-azonosító | `com.opennutritracker.ont.opennutritracker` | `io.github.wilderness95.kalorianaplo` |
| Platform | Android, iOS | csak Android |
| Alapétel-adatbázis | a projekt saját Supabase szervere | alapból kikapcsolva, mert a kulcsa nem nyilvános |
| Lépésszám | nincs | napi lépések a Health Connectből (kezdőképernyő, napló, trendek) |
| Termékkeresés | az eszköz országát részesíti előnyben | választható ország, „Csak magyar termékek” szűrő |
| Hibajelentés, forráskód link | eredeti projekt | ez a repó |
| CI | áruházi kiadás, Weblate | `Fork CI`: elemzés, tesztek, APK |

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

## Mit küld el az app

Mint az eredeti, plusz egy dolog: bekapcsolt „Csak magyar termékek” szűrőnél a keresés mellé a kiválasztott ország is
elmegy az Open Food Factsnek. Kikapcsolva az ország nem hagyja el a telefont. A lépésszám soha.

## Kiadás

1. Egyszer: *Settings → Secrets and variables → Actions* alatt négy secret: `ANDROID_KEYSTORE_BASE64`,
   `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`.
   A kulcsot őrizd meg: más kulccsal aláírt APK nem telepíthető a régi fölé, újratelepítéskor pedig a napló elvész.
2. `git tag hu-v1.0.0 && git push origin hu-v1.0.0` → aláírt `kalorianaplo.apk` a GitHub Releases alatt.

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

A rögzített Flutter-verzió a `.fvmrc` fájlban van. Ha a `.env` a mintaértékeket tartalmazza, az app alapétel-szerver nélkül indul.
