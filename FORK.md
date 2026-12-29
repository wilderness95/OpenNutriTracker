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
| Hibajelentés, forráskód link | eredeti projekt | ez a repó |
| CI | áruházi kiadás, Weblate | `Fork CI`: elemzés, tesztek, APK |

A Kotlin-csomagnevek (`namespace`) szándékosan az eredetiek, hogy a frissítések ütközés nélkül behúzhatók legyenek.
Ugyanezért a fork saját kódja külön mappákba kerül: `lib/features/hu_*`, `assets/fork_icon`.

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

## Fejlesztői indítás

```bash
cp .env.example .env
flutter pub get && flutter gen-l10n && dart run build_runner build
flutter run --flavor develop
```

A rögzített Flutter-verzió a `.fvmrc` fájlban van. Ha a `.env` a mintaértékeket tartalmazza, az app alapétel-szerver nélkül indul.
