/// Languages offered for sound and subtitles, under their own name.
const trackLanguages = {
  'fr': 'Français',
  'en': 'English',
  'ar': 'العربية',
  'es': 'Español',
  'pt': 'Português',
  'de': 'Deutsch',
  'it': 'Italiano',
  'nl': 'Nederlands',
  'tr': 'Türkçe',
  'pl': 'Polski',
  'ru': 'Русский',
};

const _codes = {
  'fr': ['fre', 'fra', 'french', 'francais', 'français', 'vf', 'vff'],
  'en': ['eng', 'english', 'anglais'],
  'ar': ['ara', 'arabic', 'arabe'],
  'es': ['spa', 'esp', 'spanish', 'espagnol', 'español'],
  'pt': ['por', 'portuguese', 'portugais', 'português'],
  'de': ['ger', 'deu', 'german', 'allemand', 'deutsch'],
  'it': ['ita', 'italian', 'italien', 'italiano'],
  'nl': ['dut', 'nld', 'dutch', 'nederlands'],
  'tr': ['tur', 'turkish', 'turc', 'türkçe'],
  'pl': ['pol', 'polish', 'polonais', 'polski'],
  'ru': ['rus', 'russian', 'russe'],
};

/// One spelling for "fr", "fre", "fra", "fr-CA"… Files and channels each use
/// their own; an unknown one is returned as it is.
String? normalizeLanguage(String? value) {
  final v = value?.trim().toLowerCase();
  if (v == null || v.isEmpty || v == 'und') return null;
  final base = v.split(RegExp('[-_]')).first;
  for (final e in _codes.entries) {
    if (e.key == base || e.value.contains(base) || e.value.contains(v)) return e.key;
  }
  return base;
}
