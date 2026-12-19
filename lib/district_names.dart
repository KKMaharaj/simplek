/// R5 (20 Dec 2026): India Post's PIN code service gives old or alternative
/// district names ("Shimoga", "Gulbarga", "Trivandrum"), while Simplek's
/// district list uses the official LGD names ("Shivamogga", "Kalaburagi",
/// "Thiruvananthapuram"). These tables turn a name from India Post into the
/// LGD name, so the district fills by itself.
///
/// Keys are lower-case with everything but letters and digits removed (see
/// [districtKey]). Each map is for one state, by GST state code, so a name
/// used in two states (Aurangabad, Bijapur, Bilaspur…) maps correctly.
library;

/// "Shimoga " → "shimoga", "S.A.S. Nagar" → "sasnagar", "24 Parganas (N)"
/// → "24parganasn".
String districtKey(String value) => value
    .toLowerCase()
    .replaceAll('&', 'and')
    .replaceAll(RegExp(r'[^a-z0-9]'), '')
    .replaceFirst(RegExp(r'^the'), '')
    .replaceFirst(RegExp(r'district$'), '');

/// Old and alternative state names India Post still uses.
const stateAliases = {
  'orissa': 'Odisha',
  'chattisgarh': 'Chhattisgarh',
  'chhatisgarh': 'Chhattisgarh',
  'pondicherry': 'Puducherry',
  'uttaranchal': 'Uttarakhand',
  'dadraandnagarhaveli': 'Dadra and Nagar Haveli and Daman and Diu',
  'damananddiu': 'Dadra and Nagar Haveli and Daman and Diu',
  'andamanandnicobar': 'Andaman and Nicobar Islands',
  'nctofdelhi': 'Delhi',
  'newdelhi': 'Delhi',
};

/// GST state code → old or alternative district key → LGD district name.
const districtAliases = <String, Map<String, String>>{
  // Karnataka
  '29': {
    'bangalore': 'Bengaluru Urban',
    'bangaloreurban': 'Bengaluru Urban',
    'bengaluru': 'Bengaluru Urban',
    'bangalorerural': 'Bengaluru Rural',
    'ramanagar': 'Bengaluru South',
    'ramanagara': 'Bengaluru South',
    'belgaum': 'Belagavi',
    'belgavi': 'Belagavi',
    'bellary': 'Ballari',
    'bijapur': 'Vijayapura',
    'bijapurkar': 'Vijayapura',
    'gulbarga': 'Kalaburagi',
    'mysore': 'Mysuru',
    'shimoga': 'Shivamogga',
    'shivmogga': 'Shivamogga',
    'tumkur': 'Tumakuru',
    'tumakur': 'Tumakuru',
    'chikmagalur': 'Chikkamagaluru',
    'chickmagalur': 'Chikkamagaluru',
    'chikkamagalur': 'Chikkamagaluru',
    'chamrajnagar': 'Chamarajanagar',
    'chamarajanagara': 'Chamarajanagar',
    'chamrajanagar': 'Chamarajanagar',
    'chickballapur': 'Chikkaballapura',
    'chikballapur': 'Chikkaballapura',
    'chikkaballapur': 'Chikkaballapura',
    'davangere': 'Davanagere',
    'bagalkot': 'Bagalkote',
    'yadgiri': 'Yadgir',
    'southkanara': 'Dakshina Kannada',
    'dakshinkannada': 'Dakshina Kannada',
    'northkanara': 'Uttara Kannada',
    'uttarkannada': 'Uttara Kannada',
    'karwar': 'Uttara Kannada',
    'coorg': 'Kodagu',
    'hospet': 'Vijayanagara',
    'hosapete': 'Vijayanagara',
  },
  // Kerala
  '32': {
    'trivandrum': 'Thiruvananthapuram',
    'alleppey': 'Alappuzha',
    'quilon': 'Kollam',
    'calicut': 'Kozhikode',
    'cannanore': 'Kannur',
    'palghat': 'Palakkad',
    'trichur': 'Thrissur',
    'kasargod': 'Kasaragod',
    'wynad': 'Wayanad',
    'cochin': 'Ernakulam',
  },
  // Tamil Nadu
  '33': {
    'tuticorin': 'Thoothukkudi',
    'thoothukudi': 'Thoothukkudi',
    'trichy': 'Tiruchirappalli',
    'tiruchirapalli': 'Tiruchirappalli',
    'tiruchchirappalli': 'Tiruchirappalli',
    'kanyakumari': 'Kanniyakumari',
    'nilgiris': 'The Nilgiris',
    'tiruvallur': 'Thiruvallur',
    'tiruvarur': 'Thiruvarur',
    'villupuram': 'Viluppuram',
    'kanchipuram': 'Kancheepuram',
    'sivagangai': 'Sivaganga',
    'tirupattur': 'Tirupathur',
    'chengalpet': 'Chengalpattu',
    'madras': 'Chennai',
  },
  // Maharashtra
  '27': {
    'ahmednagar': 'Ahilyanagar',
    'ahmadnagar': 'Ahilyanagar',
    'aurangabad': 'Chhatrapati Sambhajinagar',
    'aurangabadmh': 'Chhatrapati Sambhajinagar',
    'osmanabad': 'Dharashiv',
    'bid': 'Beed',
    'gondiya': 'Gondia',
    'raigarh': 'Raigad',
    'raigarhmh': 'Raigad',
    'mumbaicity': 'Mumbai',
    'buldana': 'Buldhana',
    'bombay': 'Mumbai',
  },
  // Andhra Pradesh
  '37': {
    'anantapur': 'Ananthapuramu',
    'anantapuramu': 'Ananthapuramu',
    'nellore': 'Sri Potti Sriramulu Nellore',
    'spsrnellore': 'Sri Potti Sriramulu Nellore',
    'cuddapah': 'Y.s.r. Kadapa',
    'kadapa': 'Y.s.r. Kadapa',
    'ysr': 'Y.s.r. Kadapa',
    'ysrkadapa': 'Y.s.r. Kadapa',
    'visakhapatanam': 'Visakhapatnam',
    'vizag': 'Visakhapatnam',
    'krishnadist': 'Krishna',
  },
  // Telangana
  '36': {
    'rangareddy': 'Ranga Reddy',
    'kvrangareddy': 'Ranga Reddy',
    'rangareddi': 'Ranga Reddy',
    'warangalurban': 'Hanumakonda',
    'warangalrural': 'Warangal',
    'medchal': 'Medchal Malkajgiri',
    'medchalmalkajgiri': 'Medchal Malkajgiri',
    'jangaon': 'Jangoan',
    'bhadradri': 'Bhadradri Kothagudem',
    'komarambheem': 'Kumuram Bheem Asifabad',
    'komarambheemasifabad': 'Kumuram Bheem Asifabad',
    'jagtial': 'Jagitial',
    'jayashankar': 'Jayashankar Bhupalapally',
    'jogulamba': 'Jogulamba Gadwal',
    'yadadri': 'Yadadri Bhuvanagiri',
    'rajanna': 'Rajanna Sircilla',
    'mahbubnagar': 'Mahabubnagar',
  },
  // Odisha
  '21': {
    'angul': 'Anugola',
    'bolangir': 'Balangir',
    'balasore': 'Baleshwar',
    'baleswar': 'Baleshwar',
    'bargarh': 'Baragada',
    'deogarh': 'Debagada',
    'kandhamal': 'Kandhamala',
    'cuttack': 'Kataka',
    'keonjhar': 'Kendujhar',
    'khurda': 'Khordha',
    'nabarangapur': 'Nabarangpur',
    'nayagarh': 'Nayagada',
    'sonepur': 'Subarnapur',
    'sundargarh': 'Sundaragada',
    'jagatsinghpur': 'Jagatsinghapur',
    'jajapur': 'Jajpur',
    'boudhgarh': 'Boudh',
  },
  // Gujarat
  '24': {
    'ahmadabad': 'Ahmedabad',
    'banaskantha': 'Banas Kantha',
    'sabarkantha': 'Sabar Kantha',
    'panchmahal': 'Panch Mahals',
    'panchmahals': 'Panch Mahals',
    'kutch': 'Kachchh',
    'kachh': 'Kachchh',
    'mehsana': 'Mahesana',
    'chhotaudaipur': 'Chhotaudepur',
    'dang': 'Dangs',
    'aravalli': 'Arvalli',
    'devbhoomidwarka': 'Devbhumi Dwarka',
  },
  // Haryana
  '06': {
    'gurgaon': 'Gurugram',
    'mewat': 'Nuh',
    'sonepat': 'Sonipat',
    'hissar': 'Hisar',
  },
  // Punjab
  '03': {
    'mohali': 'S.a.s Nagar',
    'sasnagar': 'S.a.s Nagar',
    'sahibzadaajitsinghnagar': 'S.a.s Nagar',
    'nawanshahr': 'Shahid Bhagat Singh Nagar',
    'sbsnagar': 'Shahid Bhagat Singh Nagar',
    'ropar': 'Rupnagar',
    'firozpur': 'Ferozepur',
    'muktsar': 'Sri Muktsar Sahib',
    'bhatinda': 'Bathinda',
  },
  // Uttar Pradesh
  '09': {
    'allahabad': 'Prayagraj',
    'faizabad': 'Ayodhya',
    'santravidasnagar': 'Bhadohi',
    'santravidasnagarbhadohi': 'Bhadohi',
    'jyotibaphulenagar': 'Amroha',
    'mahamayanagar': 'Hathras',
    'kanshiramnagar': 'Kasganj',
    'barabanki': 'Bara Banki',
    'raebareli': 'Rae Bareli',
    'lakhimpurkheri': 'Kheri',
    'shravasti': 'Shrawasti',
    'siddharthanagar': 'Siddharthnagar',
    'siddharthnagar': 'Siddharthnagar',
    'maharajganj': 'Mahrajganj',
    'gautambuddhnagar': 'Gautam Buddha Nagar',
    'gautambudhnagar': 'Gautam Buddha Nagar',
    'noida': 'Gautam Buddha Nagar',
    'kushinagarpadrauna': 'Kushinagar',
    'panchsheelnagar': 'Hapur',
    'prabuddhnagar': 'Shamli',
    'bhimnagar': 'Sambhal',
  },
  // Madhya Pradesh
  '23': {
    'hoshangabad': 'Narmadapuram',
    'khandwa': 'Khandwa (east Nimar)',
    'eastnimar': 'Khandwa (east Nimar)',
    'khargone': 'Khargone (west Nimar)',
    'westnimar': 'Khargone (west Nimar)',
    'narsinghpur': 'Narsimhapur',
    'agarmalwa': 'Agar-Malwa',
  },
  // Bihar
  '10': {
    'kaimur': 'Kaimur (bhabua)',
    'bhabua': 'Kaimur (bhabua)',
    'westchamparan': 'Pashchim Champaran',
    'eastchamparan': 'Purbi Champaran',
    'purnea': 'Purnia',
  },
  // Jharkhand
  '20': {
    'eastsinghbhum': 'East Singhbum',
    'purbisinghbhum': 'East Singhbum',
    'sahibganj': 'Sahebganj',
    'seraikela': 'Saraikela Kharsawan',
    'seraikelakharsawan': 'Saraikela Kharsawan',
    'saraikela': 'Saraikela Kharsawan',
    'palamau': 'Palamu',
    'kodarma': 'Koderma',
    'paschimisinghbhum': 'West Singhbhum',
  },
  // West Bengal
  '19': {
    'coochbehar': 'Cooch Behar',
    'kochbihar': 'Cooch Behar',
    '24parganasnorth': 'North 24 Parganas',
    'north24parganas': 'North 24 Parganas',
    '24parganassouth': 'South 24 Parganas',
    'south24parganas': 'South 24 Parganas',
    'eastmidnapore': 'Purba Medinipur',
    'purbamidnapore': 'Purba Medinipur',
    'westmidnapore': 'Paschim Medinipur',
    'paschimmidnapore': 'Paschim Medinipur',
    'maldah': 'Malda',
    'hugli': 'Hooghly',
    'darjiling': 'Darjeeling',
    'southdinajpur': 'Dakshin Dinajpur',
    'dinajpurdakshin': 'Dakshin Dinajpur',
    'northdinajpur': 'Uttar Dinajpur',
    'dinajpuruttar': 'Uttar Dinajpur',
    'calcutta': 'Kolkata',
    'haora': 'Howrah',
    'puruliya': 'Purulia',
  },
  // Rajasthan
  '08': {
    'chittaurgarh': 'Chittorgarh',
    'sriganganagar': 'Ganganagar',
    'jalor': 'Jalore',
    'dhaulpur': 'Dholpur',
    'jhunjhunun': 'Jhunjhunu',
  },
  // Chhattisgarh
  '22': {
    'kawardha': 'Kabeerdham',
    'kabirdham': 'Kabeerdham',
    'dantewada': 'Dakshin Bastar Dantewada',
    'southbastardantewada': 'Dakshin Bastar Dantewada',
    'kanker': 'Uttar Bastar Kanker',
    'northbastarkanker': 'Uttar Bastar Kanker',
    'koriya': 'Korea',
    'balodabazar': 'Balodabazar-Bhatapara',
    'gariaband': 'Gariyaband',
    'janjgir': 'Janjgir-Champa',
  },
  // Uttarakhand
  '05': {
    'hardwar': 'Haridwar',
    'dehradun': 'Dehradun',
    'garhwal': 'Pauri Garhwal',
    'pauri': 'Pauri Garhwal',
    'tehri': 'Tehri Garhwal',
  },
  // Himachal Pradesh
  '02': {
    'lahulandspiti': 'Lahaul and Spiti',
    'lahulspiti': 'Lahaul and Spiti',
    'sirmour': 'Sirmaur',
  },
  // Jammu and Kashmir
  '01': {
    'badgam': 'Budgam',
    'bandipur': 'Bandipora',
    'baramula': 'Baramulla',
    'punch': 'Poonch',
    'shupiyan': 'Shopian',
    'shopiyan': 'Shopian',
  },
  // Ladakh
  '38': {'leh': 'Leh Ladakh'},
  // Assam
  '18': {
    'kamrupmetropolitan': 'Kamrup Metro',
    'morigaon': 'Marigaon',
    'sibsagar': 'Sivasagar',
    'karimganj': 'Sribhumi',
    'northcacharhills': 'Dima Hasao',
  },
  // Meghalaya
  '17': {
    'ribhoi': 'Ri Bhoi',
    'jaintiahills': 'West Jaintia Hills',
  },
  // Mizoram
  '15': {'saiha': 'Siaha'},
  // Arunachal Pradesh
  '12': {'papumpare': 'Papum Pare'},
  // Puducherry
  '34': {'pondicherry': 'Puducherry'},
  // Andaman and Nicobar Islands
  '35': {
    'southandaman': 'South Andamans',
    'nicobar': 'Nicobars',
  },
  // Lakshadweep
  '31': {'lakshadweep': 'Lakshadweep District'},
  // Sikkim
  '11': {
    'eastsikkim': 'Gangtok',
    'westsikkim': 'Gyalshing',
    'northsikkim': 'Mangan',
    'southsikkim': 'Namchi',
  },
  // Dadra and Nagar Haveli and Daman and Diu
  '26': {'dadraandnagarhaveli': 'Dadra and Nagar Haveli'},
  // Delhi: India Post says "South Delhi", LGD "South".
  '07': {'shahdara': 'East'},
};

/// A looser key for near spellings: doubled letters once, "h" after a
/// consonant dropped, long vowels shortened, "w" as "v", last vowel dropped.
/// "Shivamogga" → "sivamog", "Davangere" → "davanger".
String looseDistrictKey(String value) {
  var key = districtKey(value)
      .replaceAll(RegExp(r'([bcdfgjklmnpqrstvwxyz])h'), r'$1')
      .replaceAll('w', 'v')
      .replaceAll('ee', 'i')
      .replaceAll('oo', 'u')
      .replaceAll('aa', 'a')
      .replaceAll(RegExp(r'(.)\1+'), r'$1');
  key = key.replaceFirst(RegExp(r'[aeiou]$'), '');
  return key;
}

/// The Levenshtein distance of [a] and [b], stopping early above [limit].
int _distance(String a, String b, int limit) {
  if ((a.length - b.length).abs() > limit) return limit + 1;
  var previous = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final current = List<int>.filled(b.length + 1, 0)..[0] = i;
    var best = current[0];
    for (var j = 1; j <= b.length; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      current[j] = [
        previous[j] + 1,
        current[j - 1] + 1,
        previous[j - 1] + cost,
      ].reduce((x, y) => x < y ? x : y);
      if (current[j] < best) best = current[j];
    }
    if (best > limit) return limit + 1;
    previous = current;
  }
  return previous[b.length];
}

/// The LGD name in [districts] (one state's list) for [name] from India
/// Post, or null. In order: the same name; a known old or alternative name
/// ([aliases]); the name without the state's own suffix ("South Delhi");
/// the same loose spelling; a single nearest loose spelling at most 2
/// letters away (for names of 6 letters or more).
String? matchDistrictName(
  List<String> districts,
  String name, {
  Map<String, String> aliases = const {},
  String stateName = '',
}) {
  final key = districtKey(name);
  if (key.isEmpty || districts.isEmpty) return null;
  String? exact(String wanted) {
    for (final district in districts) {
      if (districtKey(district) == wanted) return district;
    }
    return null;
  }

  final direct = exact(key);
  if (direct != null) return direct;
  final alias = aliases[key];
  if (alias != null && districts.contains(alias)) return alias;
  final stateKey = districtKey(stateName);
  if (stateKey.isNotEmpty && key.endsWith(stateKey) && key != stateKey) {
    final trimmed = key.substring(0, key.length - stateKey.length);
    final found = exact(trimmed) ?? aliases[trimmed];
    if (found != null && districts.contains(found)) return found;
  }
  final loose = looseDistrictKey(name);
  final same = [
    for (final district in districts)
      if (looseDistrictKey(district) == loose) district,
  ];
  if (same.length == 1) return same.single;
  if (loose.length < 6) return null;
  String? best;
  var bestDistance = 3;
  var tie = false;
  for (final district in districts) {
    final distance = _distance(loose, looseDistrictKey(district), 2);
    if (distance < bestDistance) {
      best = district;
      bestDistance = distance;
      tie = false;
    } else if (distance == bestDistance) {
      tie = true;
    }
  }
  return bestDistance <= 2 && !tie ? best : null;
}
