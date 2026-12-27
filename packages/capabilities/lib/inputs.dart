enum TvInputType { hdmi, tuner, analog, other }

class TvInput {
  const TvInput({required this.id, required this.label, required this.type});

  final String id, label;
  final TvInputType type;
}

abstract interface class Inputs {
  Future<List<TvInput>> listInputs();
  Stream<void> get inputsChanged;
  Future<void> switchToInput(String inputId);
}
