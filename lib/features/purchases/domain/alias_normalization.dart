/// Normalization used for learned supplier product aliases. Kept in one place
/// so alias writes and matching (a later phase) use the same keys.
String normalizeAliasKey(String value) {
  return value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ');
}
