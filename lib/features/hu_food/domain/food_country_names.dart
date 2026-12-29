/// Names for the countries `OffCountry` can search, in Hungarian and English.
/// Flutter carries no country names, and thirty-odd ARB keys used by one
/// dialog would only add merge conflicts.
const _names = <String, (String hu, String en)>{
  'AT': ('Ausztria', 'Austria'),
  'AU': ('Ausztrália', 'Australia'),
  'BE': ('Belgium', 'Belgium'),
  'BR': ('Brazília', 'Brazil'),
  'CA': ('Kanada', 'Canada'),
  'CH': ('Svájc', 'Switzerland'),
  'CN': ('Kína', 'China'),
  'CZ': ('Csehország', 'Czechia'),
  'DE': ('Németország', 'Germany'),
  'DK': ('Dánia', 'Denmark'),
  'ES': ('Spanyolország', 'Spain'),
  'FI': ('Finnország', 'Finland'),
  'FR': ('Franciaország', 'France'),
  'GB': ('Egyesült Királyság', 'United Kingdom'),
  'HR': ('Horvátország', 'Croatia'),
  'HU': ('Magyarország', 'Hungary'),
  'IE': ('Írország', 'Ireland'),
  'IN': ('India', 'India'),
  'IT': ('Olaszország', 'Italy'),
  'JP': ('Japán', 'Japan'),
  'MX': ('Mexikó', 'Mexico'),
  'NL': ('Hollandia', 'Netherlands'),
  'NO': ('Norvégia', 'Norway'),
  'NZ': ('Új-Zéland', 'New Zealand'),
  'PL': ('Lengyelország', 'Poland'),
  'PT': ('Portugália', 'Portugal'),
  'RO': ('Románia', 'Romania'),
  'RS': ('Szerbia', 'Serbia'),
  'SE': ('Svédország', 'Sweden'),
  'SI': ('Szlovénia', 'Slovenia'),
  'SK': ('Szlovákia', 'Slovakia'),
  'TR': ('Törökország', 'Turkey'),
  'UA': ('Ukrajna', 'Ukraine'),
  'US': ('Egyesült Államok', 'United States'),
  'ZA': ('Dél-Afrika', 'South Africa'),
};

String foodCountryName(String code, {required bool hungarian}) {
  final name = _names[code];
  if (name == null) return code;
  return hungarian ? name.$1 : name.$2;
}
