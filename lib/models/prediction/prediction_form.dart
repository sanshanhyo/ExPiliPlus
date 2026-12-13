class PredictionForm {
  const PredictionForm({
    required this.token,
    required this.question,
    required this.options,
    required this.canSubmit,
    this.minAmount,
    this.maxAmount,
    this.stepAmount,
    this.availableCoins,
    this.availableCoinsText = '',
    this.myPredictions = const [],
    this.rules = '',
    this.blockReason,
    this.officialRestriction,
  });

  final String token;
  final String question;
  final List<PredictionFormOption> options;
  final int? minAmount;
  final int? maxAmount;
  final int? stepAmount;
  final int? availableCoins;
  final String availableCoinsText;
  final List<PredictionRecord> myPredictions;
  final String rules;
  final bool canSubmit;
  final String? blockReason;
  final String? officialRestriction;
}

class PredictionFormOption {
  const PredictionFormOption({
    required this.key,
    required this.label,
    this.percent,
  });
  final String key;
  final String label;
  final double? percent;
}

class PredictionRecord {
  const PredictionRecord({
    required this.option,
    required this.cumulativeAmount,
  });
  final String option;
  final double cumulativeAmount;
}

class PredictionSubmission {
  const PredictionSubmission({
    required this.formToken,
    required this.optionKey,
    required this.amount,
  });
  final String formToken;
  final String optionKey;
  final int amount;
}

enum PredictionSubmissionStatus { success, error, unknown }

class PredictionSubmissionResult {
  const PredictionSubmissionResult({
    required this.status,
    required this.message,
    this.updatedForm,
  });
  final PredictionSubmissionStatus status;
  final String message;
  final PredictionForm? updatedForm;
}
