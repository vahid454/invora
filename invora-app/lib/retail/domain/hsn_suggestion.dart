/// Item classification assistance, not a brand-to-tax lookup. Known broad
/// headings are deliberately used where material/specification affects subcodes.
/// Reference: DPIIT HSN mapping guide (2025), Chapter 85; confirm invoice HSN
/// against the supplier bill. Never changes an existing model's classification.
class HsnSuggestion {
  final String code, reason;
  const HsnSuggestion(this.code, this.reason);
}

HsnSuggestion? suggestHsn({
  required String name,
  required String category,
  String group = '',
  String type = '',
}) {
  final n = (type.isEmpty ? name : type).toLowerCase();
  bool has(String pattern) => RegExp(pattern, caseSensitive: false).hasMatch(n);
  if (has(r'\b(keypad|feature phone|basic phone)\b')) {
    return const HsnSuggestion('85171400', 'Feature / keypad phone');
  }
  if (has(r'\b(power ?bank|lithium battery)\b')) {
    return const HsnSuggestion(
      '8507',
      'Rechargeable battery / power bank; confirm subcode',
    );
  }
  if (has(r'\b(earbuds?|airpods?|tws)\b')) {
    return const HsnSuggestion('85183011', 'True wireless stereo earphones');
  }
  if (has(r'\b(wired (earphones?|headphones?))\b')) {
    return const HsnSuggestion('85183020', 'Wired earphones / headphones');
  }
  if (has(r'\b(headphones?|earphones?|neckband|speaker)\b')) {
    return const HsnSuggestion('8518', 'Audio equipment; confirm exact type');
  }
  if (has(r'\b(charger|adapter|adaptor)\b')) {
    return const HsnSuggestion(
      '8504',
      'Power converter / charger; confirm subcode',
    );
  }
  if (has(r'\b(cable|usb lead)\b')) {
    return const HsnSuggestion(
      '8544',
      'Insulated cable; confirm connector/specification',
    );
  }
  if (has(r'\b(memory card|micro ?sd|pen ?drive|usb drive)\b')) {
    return const HsnSuggestion('8523', 'Storage media; confirm specification');
  }
  if (has(r'\b(tempered glass)\b')) {
    return const HsnSuggestion('7007', 'Safety glass; confirm material');
  }
  if (has(r'\b(plastic|silicone)\b') && has(r'\b(case|cover)\b')) {
    return const HsnSuggestion(
      '3926',
      'Plastic / silicone article; confirm material',
    );
  }
  if (group == 'Mobile' || category == 'Mobile' || has(r'\b(smartphone)\b')) {
    return const HsnSuggestion(
      '85171300',
      'Smartphone; choose feature phone if applicable',
    );
  }
  return null;
}
