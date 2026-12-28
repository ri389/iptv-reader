import '../sources/xtream_client.dart';

/// Xtream credentials found inside an M3U link (CPT-04), exposed without
/// leaking the source layer to the interface (MAI-01).
class XtreamLink {
  const XtreamLink(this.server, this.username, this.password);

  final String server;
  final String username;
  final String password;

  static XtreamLink? parse(String url) {
    final c = XtreamCredentials.fromM3uUrl(url);
    return c == null ? null : XtreamLink(c.server, c.username, c.password);
  }
}
