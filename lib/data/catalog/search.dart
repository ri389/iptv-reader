import '../sources/content_rules.dart';

/// Normalises a typed query the same way catalog names are stored (RCH-02).
String normalizeQuery(String text) => normalizeForSearch(text);
