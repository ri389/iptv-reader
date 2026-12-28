/// Enums shared by every layer. Stored in the database by index: never
/// reorder them, only append.
library;

enum ContentKind { live, movie, series, episode }

enum AccountKind { xtream, m3u }
