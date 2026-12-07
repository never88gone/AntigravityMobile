enum ReasoningEffort {
  auto('', '默认'),
  low('low', 'Low'),
  medium('medium', 'Medium'),
  high('high', 'High'),
  xhigh('xhigh', 'XHigh'),
  max('max', 'Max');

  const ReasoningEffort(this.cliValue, this.label);
  final String cliValue;
  final String label;

  static ReasoningEffort fromCliValue(String? val) {
    for (final e in values) {
      if (e.cliValue == (val ?? '')) return e;
    }
    return ReasoningEffort.auto;
  }
}
