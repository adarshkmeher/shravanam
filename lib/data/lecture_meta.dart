/// Derives lecture metadata from ISKCON Desire Tree filenames.
///
/// The source has no metadata API. Filenames follow two broad conventions:
///   Topic-wise:  SP_SB_3-25-37_Bombay_1974-12-06_The_Devotional_Position.mp3
///   Month-wise:  SB-03-26-23-24_1975-01-01-BOMBAY.MP3, RC_TOK_1975-01-27_Title.mp3,
///                Conv_1977-01-28_R2-BHUBANESWAR.MP3
/// Only what can be reliably read from the name is extracted; anything
/// uncertain is left null rather than guessed.
library;

class Kinds {
  static const bg = 'Bhagavad-gītā';
  static const bgRecitation = 'Bhagavad-gītā Recitation';
  static const sb = 'Śrīmad-Bhāgavatam';
  static const cc = 'Caitanya-caritāmṛta';
  static const nod = 'Nectar of Devotion';
  static const iso = 'Śrī Īśopaniṣad';
  static const kb = 'Kṛṣṇa Book';
  static const walk = 'Morning Walk';
  static const eveningWalk = 'Evening Walk';
  static const conversation = 'Conversation';
  static const arrival = 'Arrival Address';
  static const departure = 'Departure Address';
  static const festival = 'Festival Lecture';
  static const interview = 'Interview';
  static const story = 'Story';
  static const darshan = 'Darśana';
  static const initiation = 'Initiation';
  static const lecture = 'Lecture';
  static const meeting = 'Meeting';
  static const happening = 'Happening (1966 album)';

  /// Extra words added to the search index so ASCII queries match.
  static const aliases = <String, String>{
    bg: 'bhagavad gita bhagavadgita gita bg',
    bgRecitation: 'bhagavad gita recitation sanskrit chanting',
    sb: 'srimad bhagavatam bhagavatam sb',
    cc: 'chaitanya charitamrita caitanya caritamrta cc',
    nod: 'nectar of devotion bhakti rasamrta sindhu nod',
    iso: 'sri isopanishad isopanisad iso',
    kb: 'krishna book krsna book dictation',
    walk: 'morning walk walks',
    eveningWalk: 'evening walk walks',
    conversation: 'room conversation conversations talk',
    arrival: 'arrival address',
    departure: 'departure address lecture',
    festival: 'festival festivals',
    interview: 'interview press radio',
    story: 'story stories',
    darshan: 'darshan darsana',
    initiation: 'initiation diksa',
    lecture: 'lecture',
    meeting: 'meeting',
    happening: 'happening album 1966 chant',
  };
}

/// City codes used in month-wise filenames (only unambiguous ones).
const placeCodes = <String, String>{
  'ALL': 'Allahabad', 'AHM': 'Ahmedabad', 'ATL': 'Atlanta', 'AUC': 'Auckland',
  'BER': 'Berkeley', 'BHU': 'Bhubaneswar', 'BOM': 'Bombay', 'BOS': 'Boston',
  'BUF': 'Buffalo', 'CAL': 'Calcutta', 'CAR': 'Caracas', 'CHA': 'Chandigarh',
  'CHI': 'Chicago', 'DAL': 'Dallas', 'DEL': 'Delhi', 'DEN': 'Denver',
  'DET': 'Detroit', 'FIJ': 'Fiji', 'GEN': 'Geneva', 'GOR': 'Gorakhpur',
  'HAW': 'Hawaii', 'HK': 'Hong Kong', 'HON': 'Honolulu', 'HRI': 'Hrishikesh',
  'HYD': 'Hyderabad', 'JOH': 'Johannesburg', 'KUR': 'Kurukshetra',
  'LA': 'Los Angeles', 'LON': 'London', 'MAD': 'Madras', 'MAU': 'Mauritius',
  'MAY': 'Mayapur', 'MEL': 'Melbourne', 'MEX': 'Mexico City', 'MIA': 'Miami',
  'MON': 'Montreal', 'NAI': 'Nairobi', 'NEL': 'Nellore', 'NM': 'New Mayapur',
  'NV': 'New Vrindaban', 'NY': 'New York', 'PAR': 'Paris', 'PER': 'Perth',
  'PHI': 'Philadelphia', 'PIT': 'Pittsburgh', 'ROM': 'Rome', 'SD': 'San Diego',
  'SEA': 'Seattle', 'SF': 'San Francisco', 'STO': 'Stockholm', 'SYD': 'Sydney',
  'TEH': 'Tehran', 'TIR': 'Tirupati', 'TOK': 'Tokyo', 'TOR': 'Toronto',
  'VRN': 'Vrindavan', 'WAS': 'Washington',
};

/// Spelling normalisation for places written in capitals.
const _placeFixes = <String, String>{
  'Vrndavan': 'Vrindavan',
  'Vrndavana': 'Vrindavan',
  'Vrindavana': 'Vrindavan',
  'Rishikesh': 'Hrishikesh',
  'La': 'Los Angeles',
  'Ny': 'New York',
  'Sf': 'San Francisco',
};

/// Sub-codes that sometimes precede the city in month-wise names.
const _subCodes = <String, String>{
  'MW': 'Morning walk',
  'EW': 'Evening walk',
  'R1': 'Conversation 1',
  'R2': 'Conversation 2',
  'R3': 'Conversation 3',
  'R4': 'Conversation 4',
  'SB': 'Bhāgavatam class',
  'BG': 'Gītā class',
  'CC': 'Caitanya-caritāmṛta class',
  'LE': 'Lecture',
  'IN': 'Initiation',
  'AR': 'Arrival',
  'DA': 'Darśana',
};

class LectureMeta {
  const LectureMeta({
    required this.kind,
    this.ref,
    this.place,
    this.date,
    this.title,
    this.language,
    this.note,
  });

  final String kind;
  final String? ref;
  final String? place;

  /// yyyy-MM-dd when present in the filename.
  final String? date;

  /// Descriptive title when present in the filename.
  final String? title;
  final String? language;

  /// Minor qualifier such as "Conversation 2" or "Part 2".
  final String? note;

  int? get year => date == null ? null : int.tryParse(date!.substring(0, 4));

  @override
  String toString() =>
      'LectureMeta(kind: $kind, ref: $ref, place: $place, date: $date, title: $title, lang: $language, note: $note)';
}

final _dateRe = RegExp(r'(19[4-7]\d)-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])');
final _extRe = RegExp(r'\.(mp3|m4a|ogg|wav)$', caseSensitive: false);

String stripExtension(String filename) => filename.replaceFirst(_extRe, '');

/// Parses a filename (with or without extension). [topicHint] is the
/// top-level topic folder name, used only as a fallback for the kind.
LectureMeta parseLectureFilename(String filename, {String? topicHint}) {
  var base = stripExtension(filename)
      .replaceAll('\u2013', '-')
      .replaceAll('\u2014', '-')
      .trim();
  String? language;
  if (RegExp(r'(^|[-_ ])(Hindi|Hi)($|[-_ ])', caseSensitive: false).hasMatch(base)) {
    language = 'Hindi';
  } else if (RegExp(r'Bengali', caseSensitive: false).hasMatch(base)) {
    language = 'Bengali';
  }

  final dm = _dateRe.firstMatch(base);
  final date = dm?.group(0);
  var before = dm == null ? base : base.substring(0, dm.start);
  var after = dm == null ? '' : base.substring(dm.end);

  // Strip leading "SP_" marker.
  before = before.replaceFirst(RegExp(r'^SP[_ ]', caseSensitive: false), '');
  final rule = _matchKind(before, topicHint);
  var kind = rule.kind;
  String? ref = rule.ref;
  var rest = rule.rest; // text between the kind/ref prefix and the date

  String? place;
  String? title;
  String? note;

  // Place from text before the date.
  rest = rest.replaceAll(RegExp(r'^[-_ ]+|[-_ ]+$'), '');
  // Remove page markers like "Pg-12" and bare numbers.
  rest = rest.replaceAll(RegExp(r'(^|_)Pg-?\d+(?=_|$)', caseSensitive: false), '');
  rest = rest.replaceAll(RegExp(r'^\d+(_|$)'), '');
  rest = rest.replaceAll(RegExp(r'^[-_ ]+|[-_ ]+$'), '');
  if (rest.isNotEmpty) {
    final code = rest.toUpperCase();
    if (RegExp(r'^[A-Z]{2,3}$').hasMatch(rest) && placeCodes.containsKey(code)) {
      place = placeCodes[code];
    } else if (dm != null) {
      place = _cleanPlace(rest);
    } else {
      // No date: the remainder is a title (e.g. stories, recitations).
      title = _cleanTitle(rest);
    }
  }

  // Text after the date.
  if (after.isNotEmpty) {
    var a = after.replaceFirst(RegExp(r'^[-_ ]+'), '');
    // Month-wise style: optional sub-code then a city in capitals.
    final caps = RegExp(r'^(?:([A-Z]{1,2}\d?)-)?([A-Z][A-Z .]+?)(?:[-_ ]?(\d))?$').firstMatch(a);
    if (caps != null && a == a.toUpperCase() && a.length > 2) {
      final sub = caps.group(1);
      if (sub != null) note = _subCodes[sub];
      place ??= _cleanPlace(caps.group(2)!);
      if (sub == 'EW') kind = Kinds.eveningWalk;
      if (sub == 'MW' && kind == Kinds.lecture) kind = Kinds.walk;
      if (sub != null && sub.startsWith('R') && kind == Kinds.lecture) {
        kind = Kinds.conversation;
      }
    } else if (a.isNotEmpty) {
      a = a.replaceFirst(RegExp(r'^-_|^_-_'), '');
      if (place == null && _looksLikeKnownPlace(a)) {
        place = _cleanPlace(a);
      } else {
        final t = _cleanTitle(a);
        if (t.isNotEmpty) title = t;
      }
    }
  }

  if (title != null && title.isEmpty) title = null;
  if (title != null && place != null && title.toLowerCase() == place.toLowerCase()) {
    title = null;
  }
  return LectureMeta(
    kind: kind,
    ref: ref,
    place: place,
    date: date,
    title: title ?? rule.title,
    language: language,
    note: note,
  );
}

class _KindMatch {
  _KindMatch(this.kind, this.rest, {this.ref, this.title});
  final String kind;
  final String rest;
  final String? ref;
  final String? title;
}

String _num(String s) => int.parse(s).toString();

_KindMatch _matchKind(String before, String? topicHint) {
  final s = before;
  RegExpMatch? m;

  // Bhagavad-gita recitation: "BG_Recitation_Chapter-08_-_Sanskrit"
  m = RegExp(r'^BG_Recitation[_-]*(?:Chapter-?(\d+))?(.*)$', caseSensitive: false).firstMatch(s);
  if (m != null) {
    final ch = m.group(1);
    final rest = (m.group(2) ?? '').replaceAll(RegExp(r'^[-_ ]+'), '');
    return _KindMatch(Kinds.bgRecitation, '',
        ref: ch == null ? null : 'Chapter ${_num(ch)}',
        title: rest.isEmpty ? null : _cleanTitle(rest));
  }

  // Bhagavad-gita: "BG_02-25_London_", "Bg-04-12_", "Bg_06-06_LA_"
  m = RegExp(r'^(?:BG|Bg|Gita)[-_ ]+(?:Lecture[-_ ]*)?(\d{1,2})[-.](\d{1,3})(?:[-.](\d{1,3}))?(.*)$',
          caseSensitive: false)
      .firstMatch(s);
  if (m != null) {
    final to = m.group(3);
    final ref = '${_num(m.group(1)!)}.${_num(m.group(2)!)}${to == null ? '' : '-${_num(to)}'}';
    return _KindMatch(Kinds.bg, m.group(4)!, ref: ref);
  }
  m = RegExp(r'^(?:BG|Bg)(?:[-_ ]|$)(.*)$').firstMatch(s);
  if (m != null) return _KindMatch(Kinds.bg, m.group(1)!);

  // Srimad-Bhagavatam: "SB_3-25-37_Bombay_", "SB-03-26-23-24_", "SB_1-16-11_LA_"
  m = RegExp(r'^SB[-_ ]+(?:Lecture[-_ ]*)?(\d{1,2})[-.](\d{1,2})[-.](\d{1,3})(?:[-.](\d{1,3}))?(.*)$',
          caseSensitive: false)
      .firstMatch(s);
  if (m != null) {
    final to = m.group(4);
    final ref =
        '${_num(m.group(1)!)}.${_num(m.group(2)!)}.${_num(m.group(3)!)}${to == null ? '' : '-${_num(to)}'}';
    return _KindMatch(Kinds.sb, m.group(5)!, ref: ref);
  }
  m = RegExp(r'^SB(?:[-_ ]|$)(?:Lecture)?(.*)$', caseSensitive: false).firstMatch(s);
  if (m != null) return _KindMatch(Kinds.sb, m.group(1)!);

  // Caitanya-caritamrta: "CC_M_20-154_", "CcAdi-07-119_", "CcMadhya-20-100_"
  m = RegExp(r'^CC[-_ ]*(A|M|L|Adi|Madhya|Antya)[-_ ]*(\d{1,2})[-.](\d{1,3})(?:[-.](\d{1,3}))?(.*)$',
          caseSensitive: false)
      .firstMatch(s);
  if (m != null) {
    final lila = switch (m.group(1)!.toLowerCase()) {
      'a' || 'adi' => 'Ādi',
      'm' || 'madhya' => 'Madhya',
      _ => 'Antya',
    };
    final to = m.group(4);
    final ref = '$lila ${_num(m.group(2)!)}.${_num(m.group(3)!)}${to == null ? '' : '-${_num(to)}'}';
    return _KindMatch(Kinds.cc, m.group(5)!, ref: ref);
  }
  m = RegExp(r'^CC(?:[-_ ]|$)(.*)$', caseSensitive: false).firstMatch(s);
  if (m != null) return _KindMatch(Kinds.cc, m.group(1)!);

  // Nectar of Devotion
  m = RegExp(r'^NOD(?:[-_ ]|$)(.*)$', caseSensitive: false).firstMatch(s);
  if (m != null) return _KindMatch(Kinds.nod, m.group(1)!);

  // Sri Isopanisad: "Isopanisad_15_Los_Angeles_"
  m = RegExp(r'^Iso(?:panis(?:h)?ad)?[-_ ]*(\d{1,2})?(.*)$', caseSensitive: false).firstMatch(s);
  if (m != null) {
    final n = m.group(1);
    return _KindMatch(Kinds.iso, m.group(2)!,
        ref: n == null ? null : (int.parse(n) == 0 ? 'Introduction' : 'Mantra ${_num(n)}'));
  }

  // Krsna Book dictation: "Krsna_Book_Dict_84_-_Title"
  m = RegExp(r'^Kr(?:i)?s(?:h)?na[-_ ]Book[-_ ]*(?:Dict[-_ ]*)?(\d{1,3})?[-_ ]*(.*)$',
          caseSensitive: false)
      .firstMatch(s);
  if (m != null) {
    final n = m.group(1);
    final t = m.group(2)!.replaceFirst(RegExp(r'^-_'), '');
    return _KindMatch(Kinds.kb, '',
        ref: n == null ? null : 'Chapter ${_num(n)}',
        title: t.isEmpty ? null : _cleanTitle(t));
  }

  // Walks
  m = RegExp(r'^(?:Morning_Walk|Walk|MW)(?:[-_ ]|$)(.*)$', caseSensitive: false).firstMatch(s);
  if (m != null) return _KindMatch(Kinds.walk, m.group(1)!);

  // Conversations
  m = RegExp(r'^(?:Room_Conversation|Conversation|Conv|RC)(?:[-_ ]|$)(.*)$', caseSensitive: false)
      .firstMatch(s);
  if (m != null) return _KindMatch(Kinds.conversation, m.group(1)!);

  m = RegExp(r'^Departure(?:_Address|_Lecture)?(?:[-_ ]|$)(.*)$', caseSensitive: false).firstMatch(s);
  if (m != null) return _KindMatch(Kinds.departure, m.group(1)!);

  m = RegExp(r'^(?:Arrival|Arr|Address|Addr)(?:_Address|_Lecture)?(?:[-_ ]|$)(.*)$',
          caseSensitive: false)
      .firstMatch(s);
  if (m != null) return _KindMatch(Kinds.arrival, m.group(1)!);

  m = RegExp(r'^(?:Festivals?|Fest)(?:[-_ ]|$)(.*)$', caseSensitive: false).firstMatch(s);
  if (m != null) return _KindMatch(Kinds.festival, m.group(1)!);

  m = RegExp(r'^(?:Interview|Interv)(?:[-_ ]|$)(.*)$', caseSensitive: false).firstMatch(s);
  if (m != null) return _KindMatch(Kinds.interview, m.group(1)!);

  m = RegExp(r'^Story[-_ ]*(\d{1,3})?[-_ ]*(.*)$', caseSensitive: false).firstMatch(s);
  if (m != null) {
    final n = m.group(1);
    return _KindMatch(Kinds.story, m.group(2)!, ref: n == null ? null : 'Story ${_num(n)}');
  }

  m = RegExp(r'^Darshan(?:[-_ ]|$)(.*)$', caseSensitive: false).firstMatch(s);
  if (m != null) return _KindMatch(Kinds.darshan, m.group(1)!);

  m = RegExp(r'^Initiations?(?:[-_ ]|$)(.*)$', caseSensitive: false).firstMatch(s);
  if (m != null) return _KindMatch(Kinds.initiation, m.group(1)!);

  m = RegExp(r'^Meeting(?:[-_ ]|$)(.*)$', caseSensitive: false).firstMatch(s);
  if (m != null) return _KindMatch(Kinds.meeting, m.group(1)!);

  m = RegExp(r'^(?:Lecture|Lect|Speech)(?:[-_ ]|$)(.*)$', caseSensitive: false).firstMatch(s);
  if (m != null) return _KindMatch(Kinds.lecture, m.group(1)!);

  // "01-AC_Bhaktivedanta_Swami_-_Hare_Krishna_Mantra_Chant" (1966 LP)
  m = RegExp(r'^\d{2}-AC_Bhaktivedanta_Swami[-_ ]*(.*)$', caseSensitive: false).firstMatch(s);
  if (m != null) {
    return _KindMatch(Kinds.happening, '', title: _cleanTitle(m.group(1)!));
  }

  return _KindMatch(_kindFromTopic(topicHint), s);
}

String _kindFromTopic(String? topic) {
  final t = (topic ?? '').toLowerCase().replaceAll('_', ' ');
  if (t.contains('recitation')) return Kinds.bgRecitation;
  if (t.contains('bhagavad')) return Kinds.bg;
  if (t.contains('bhagavatam')) return Kinds.sb;
  if (t.contains('chaitanya') || t.contains('caitanya')) return Kinds.cc;
  if (t.contains('nectar')) return Kinds.nod;
  if (t.contains('isopan')) return Kinds.iso;
  if (t.contains('krishna book') || t.contains('krsna')) return Kinds.kb;
  if (t.contains('walk')) return Kinds.walk;
  if (t.contains('conversation')) return Kinds.conversation;
  if (t.contains('arrival')) return Kinds.arrival;
  if (t.contains('departure')) return Kinds.departure;
  if (t.contains('festival')) return Kinds.festival;
  if (t.contains('interview')) return Kinds.interview;
  if (t.contains('stor')) return Kinds.story;
  if (t.contains('happening')) return Kinds.happening;
  return Kinds.lecture;
}

const _knownPlaces = {
  'los angeles', 'new york', 'london', 'bombay', 'mayapur', 'vrindavan',
  'honolulu', 'hawaii', 'calcutta', 'delhi', 'new delhi', 'hyderabad', 'melbourne',
  'sydney', 'paris', 'geneva', 'tokyo', 'mexico city', 'caracas', 'san francisco',
  'boston', 'montreal', 'toronto', 'seattle', 'chicago', 'detroit', 'dallas',
  'atlanta', 'miami', 'philadelphia', 'washington', 'nairobi', 'johannesburg',
  'durban', 'mauritius', 'tehran', 'rome', 'stockholm', 'germany', 'hamburg',
  'frankfurt', 'amsterdam', 'auckland', 'perth', 'fiji', 'bhubaneswar', 'madras',
  'allahabad', 'gorakhpur', 'nellore', 'tirupati', 'ahmedabad', 'chandigarh',
  'kurukshetra', 'hrishikesh', 'puri', 'new vrindaban', 'new mayapur', 'columbus',
  'buffalo', 'denver', 'berkeley', 'laguna beach', 'st louis', 'hong kong',
  'manila', 'jakarta', 'aligarh', 'surat', 'indore', 'jaipur', 'gainesville',
};

bool _looksLikeKnownPlace(String s) {
  final p = s.replaceAll(RegExp(r'[_-]+'), ' ').trim().toLowerCase();
  if (_knownPlaces.contains(p)) return true;
  // "Mexico_City_Spanish_Translator" style: place followed by a qualifier.
  return false;
}

String _titleCaseWord(String w) {
  if (w.isEmpty) return w;
  return w[0].toUpperCase() + w.substring(1).toLowerCase();
}

String _cleanPlace(String raw) {
  var s = raw.replaceAll(RegExp(r'[_]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  s = s.replaceAll(RegExp(r'^[-\s]+|[-\s]+$'), '');
  if (s.isEmpty) return s;
  final allCaps = s == s.toUpperCase();
  if (allCaps) {
    s = s.split(' ').map(_titleCaseWord).join(' ');
  }
  final code = raw.trim().toUpperCase();
  if (placeCodes.containsKey(code)) return placeCodes[code]!;
  return _placeFixes[s] ?? s;
}

String _cleanTitle(String raw) {
  var s = raw.trim();
  s = s.replaceAll(RegExp(r'^[-_ ]+'), '');
  s = s.replaceAll(RegExp(r'[-_ .]*-+etc\.?$', caseSensitive: false), '…');
  s = s.replaceAll(RegExp(r'\.{3}etc\.?$', caseSensitive: false), '…');
  s = s.replaceAll('_-_', ' — ');
  s = s.replaceAll('--', ' — ');
  s = s.replaceAll('_', ' ');
  s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  s = s.replaceAll(RegExp(r'^[—\- ]+|[—\- ]+$'), '').trim();
  if (s.isNotEmpty && s[0].toLowerCase() == s[0] && s[0].toUpperCase() != s[0]) {
    s = s[0].toUpperCase() + s.substring(1);
  }
  return s;
}

// ---------------------------------------------------------------------------
// Search normalisation
// ---------------------------------------------------------------------------

const _diacritics = {
  'ā': 'a', 'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'ī': 'i', 'í': 'i', 'ì': 'i',
  'î': 'i', 'ï': 'i', 'ū': 'u', 'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ṛ': 'r',
  'ṝ': 'r', 'ḷ': 'l', 'ṅ': 'n', 'ñ': 'n', 'ṭ': 't', 'ḍ': 'd', 'ṇ': 'n', 'ś': 's',
  'ṣ': 's', 'ḥ': 'h', 'ṁ': 'm', 'ṃ': 'm', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
  'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o', 'ç': 'c',
};

/// Lowercase, strip diacritics, and turn punctuation into single spaces.
String normalizeForSearch(String input) {
  final lower = input.toLowerCase();
  final b = StringBuffer();
  for (final rune in lower.runes) {
    final ch = String.fromCharCode(rune);
    final mapped = _diacritics[ch];
    if (mapped != null) {
      b.write(mapped);
    } else if (RegExp(r'[a-z0-9]').hasMatch(ch)) {
      b.write(ch);
    } else if (ch == "'" || ch == '’') {
      // "Krishna's" -> "krishnas"
    } else {
      b.write(' ');
    }
  }
  return b.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Prettifies a folder path segment: "01_-_Topic_wise" -> "Topic wise".
String prettifySegment(String segment) {
  var s = segment.replaceFirst(RegExp(r'^\d+_-_'), '');
  s = s.replaceAll('_', ' ').trim();
  s = s.replaceAll('Feburary', 'February');
  final ch = RegExp(r'^(Chapter|Canto)-?0*(\d+)$', caseSensitive: false).firstMatch(s);
  if (ch != null) return '${_titleCaseWord(ch.group(1)!)} ${ch.group(2)}';
  final day = RegExp(r'^0*(\d{1,2})$').firstMatch(s);
  if (day != null) return day.group(1)!;
  return s;
}

/// Friendly names for top-level topic folders.
const topicDisplayNames = <String, String>{
  'Arrival Address': 'Arrival Addresses',
  'Bhagavad Gita': Kinds.bg,
  'Bhagavad Gita Recitation': Kinds.bgRecitation,
  'Chaitanya Charitamrita': Kinds.cc,
  'Departure Address': 'Departure Addresses',
  'Festivals': 'Festivals',
  'Happening': 'Happening (1966 album)',
  'Interview': 'Interviews',
  'Isopanishad': Kinds.iso,
  'Krishna Book': Kinds.kb,
  'Morning Walk': 'Morning Walks',
  'Nectar Of Devotion': Kinds.nod,
  'Room Conversation': 'Conversations',
  'Srimad Bhagavatam': Kinds.sb,
  'Stories': 'Stories',
  'Various': 'Various Lectures',
  'Topic wise': 'By topic',
  'Month wise': 'By calendar day',
};

String folderDisplayName(String segment) {
  final p = prettifySegment(segment);
  return topicDisplayNames[p] ?? p;
}
