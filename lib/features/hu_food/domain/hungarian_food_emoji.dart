import 'package:opennutritracker/features/hu_food/domain/fold_accents.dart';

/// The picture of a food with a Hungarian name, or null when none fits.
///
/// Hungarian puts what a food is at the end of the word: "zöldségleves" and
/// "húsleves zöldséggel" are both soups. So the words of the title are matched
/// by their endings, in the order below; one of up to three letters only as a
/// whole word.
String? hungarianFoodEmoji(String name) {
  final words = foldAccents(name.split(',').first).split(RegExp('[^a-z0-9]+'));
  for (final MapEntry(key: ending, value: emoji) in _byEnding.entries) {
    final matches = ending.length > 3
        ? words.any((word) => word.endsWith(ending))
        : words.contains(ending);
    if (matches) return emoji;
  }
  return null;
}

final _byEnding = {
  for (final MapEntry(key: emoji, value: endings) in _endings.entries)
    for (final ending in endings.split(' ')) ending: emoji,
};

const _endings = {
  // Dishes first: "gombaleves" is a soup, "almás pite" a pie.
  '🍲':
      'leves halaszle porkolt paprikas tokany ragu gulyas fozelek '
      'apropecsenye slambuc szekelykaposzta lecso kocsonya vadas pacal',
  '🍿': 'popcorn pattogatott kukoricasnack',
  '🥘': 'paella ratatouille',
  '🌱': 'szojacsira',
  '🌶️': 'paprikakrem',
  '🌻': 'napraforgomag',
  '🍙': 'nori',
  '🧇': 'gofri',
  '🦀': 'surimi',
  '🦪': 'kagylo',
  '🦑': 'tintahalkarika',
  '🫚': 'gyomber',
  '🍸': 'gin',
  '🍹': 'spritz',
  '🥞': 'palacsinta',
  '🥧': 'pite retes',
  '🍩': 'fank csorogefank',
  '🍰':
      'torta kremes galuskas somloi zserbo piskotatekercs bejgli jancsi '
      'maglyarakas vargabeles madartej sutemeny aranygaluska kurtoskalacs kuglof piskota babapiskota habcsok',
  '🥟': 'gomboc derelye tortellini ravioli gnocchi tortelloni',
  '🍝': 'teszta spagetti csusza makaroni nokedli galuska tarhonya',
  '🫓': 'langos tortilla pita',
  '🍕': 'pizza',
  '🥪': 'szendvics',
  '🌯': 'gyros tekercs',
  '🍔': 'hamburger',
  '🥗': 'salata coleslaw csalamade zoldseg savanyusag',
  '🍟': 'hasabburgonya krokett',
  '🍠': 'edesburgonya batata',
  '🥔': 'burgonya krumpli burgonyapure tocsni burgonyachips',
  '🍚': 'rizs rizibizi rizotto rizsfelfujt',
  '🍳': 'rantotta omlett tukortojas',
  '🥚': 'tojas tojasfeherje tojassargaja tojaskrem',
  // Meat and fish.
  '🍗':
      'csirkemell csirkecomb csirkeszarny csirke pulykamell pulykacomb '
      'pulyka csirkehus tyuk csirkenugget',
  '🦆': 'kacsa kacsacomb kacsamell liba libacomb libamell kacsahus libahus',
  '🥓': 'szalonna bacon teperto',
  '🌭': 'virsli kolbasz hurka krinolin szafalade szalami parizsi debreceni',
  '🍖':
      'fasirt vagdalt sonka maj csirkemaj sertesmaj libamaj majkrem '
      'pastetom birkahus baranyhus marhamaj felvagott disznosajt mortadella kenomajas bleu',
  '🥩':
      'karaj comb tarja lapocka szuzpecsenye oldalas csulok marhahus borjuhus '
      'serteshus sertesborda hatszin belszin labszar szarvashus nyulhus hus dagado hasaalja marhanyak marhaszegy baranyborda hamburgerhus',
  '🐟':
      'hal lazac tonhal ponty harcsa hekk pisztrang makrela tokehal '
      'szardinia hering fogas pangasius sullo sprotni szardella laposhal halrudacska tokehalmaj',
  '🦐': 'rak garnelarak garnela',
  // Milk, bread, grain.
  '🥥': 'kokusz kokuszreszelek kokusztej kokuszviz',
  '🥛':
      'tej tehentej kecsketej kefir iro tejszin tejfol szojaital zabital '
      'mandulaital rizsital juhtej aludttej ayran joghurtital tejpor',
  '🍦': 'joghurt fagylalt jegkrem puding skyr szorbet pudingpor tejszinhab',
  '🧀':
      'sajt turo trappista mozzarella parmezan feta camembert edami gouda '
      'korozott ricotta mascarpone cheddar cheese halloumi vajkrem',
  '🥜': 'foldimogyoro mogyorovaj',
  '🧈': 'vaj margarin zsir',
  '🥐': 'kifli croissant csiga bukta',
  '🥖': 'bagett',
  '🥨': 'perec pogacsa ropi',
  '🍞':
      'kenyer zsemle kalacs guba zsemlemorzsa ketszersult pumpernickel brios rizsszelet kukoricaszelet',
  '🥣': 'pehely muzli granola zabkasa tejbegriz puliszka',
  '🌾':
      'liszt dara griz bulgur kuszkusz koles hajdina quinoa korpa buzacsira amarant arpagyongy kemenyito reteslap',
  // Vegetables and pulses.
  '🧄': 'fokhagyma',
  '🧅': 'hagyma',
  '🍅': 'paradicsom paradicsompure paradicsompasszata',
  '🥕': 'repa petrezselyemgyoker paszternak',
  '🥦': 'brokkoli karfiol',
  '🥬':
      'kaposzta kelbimbo zeller karalabe zellergumo zellerszar kel choi endivia cikoria jegsalata',
  '🍃': 'spenot soska rukkola mangold',
  '🥒': 'uborka cukkini tzatziki',
  '🌿':
      'paprikapor bors fahej petrezselyem kapor bazsalikom oregano edeskomeny kapribogyo sparga articsoka',
  '🫑': 'paprika ajvar',
  '🍄': 'gomba csiperke varganya',
  '🍆': 'padlizsan padlizsankrem',
  '🎃': 'tok sutotok fozotok',
  '🥑': 'avokado',
  '🫘':
      'bab szarazbab lencse csicseriborso sargaborso szojabab hummusz tofu szojagranulatum szejtan',
  '🟢': 'zoldborso zoldbab cukorborso vajbab okra',
  '🌽': 'kukorica',
  // Fruit, nuts, sweets.
  '🍎': 'alma almapure',
  '🍐': 'korte',
  '🍌': 'banan bananchips',
  '🍊': 'narancs mandarin grapefruit pomelo',
  '🍋': 'citrom lime citromle',
  '🍇': 'szolo mazsola',
  '🍓': 'eper szamoca malna gyumolcs gyumolcskoktel',
  '🫐': 'afonya szeder ribizli',
  '🍒': 'cseresznye meggy',
  '🍈': 'sargadinnye papaya',
  '🍉': 'dinnye',
  '🍍': 'ananasz',
  '🥭': 'mango',
  '🍑': 'barack nektarin',
  '🥝': 'kivi',
  '🌰':
      'dio mandula mogyoro gesztenye kesudio pisztacia gesztenyepure diakcsemege mandulavaj pekandio makadamdio paradio tokmag szezammag lenmag chiamag fenyomag mak tahini',
  '🍯': 'mez juharszirup lekvar',
  '🍬': 'cukor porcukor cukorka eritrit xilit karamella marcipan nugat',
  '🍫': 'csokolade kakaopor mogyorokrem csokoladeszelet bonbon',
  '🍪': 'keksz kokuszgolyo muzliszelet gyumolcsszelet feherjeszelet napolyi',
  '🫒': 'olaj olivaolaj napraforgoolaj olajbogyo',
  '🥫': 'ketchup majonez mustar martas szosz pesto gulyaskrem ecet besamel',
  '🧂': 'so leveskocka sutopor zselatin',
  // Drinks.
  '🧃':
      'gyumolcsle narancsle almale paradicsomle szorp szolole ananaszle grapefruitle repale ceklale nektar',
  '🥤': 'kola udito limonade tonik energiaital smoothie feherjepor',
  '☕': 'kave cappuccino eszpresszo kakao latte',
  '🍵': 'tea',
  '💧': 'viz asvanyviz',
  '🍺': 'sor',
  '🍷': 'bor vorosbor feherbor rozebor pezsgo froccs vermut',
  '🥃': 'palinka vodka whisky rum likor',
};
