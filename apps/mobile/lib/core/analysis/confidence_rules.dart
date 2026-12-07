/// Confidence bands — the same thresholds as the web client (the contract
/// defines none). The only place they are defined.
enum ConfidenceLevel { high, medium, low }

abstract final class ConfidenceRules {
  static const high = 0.70;
  static const medium = 0.40;

  static ConfidenceLevel levelOf(num confidence) => confidence >= high
      ? ConfidenceLevel.high
      : confidence >= medium
      ? ConfidenceLevel.medium
      : ConfidenceLevel.low;
}
