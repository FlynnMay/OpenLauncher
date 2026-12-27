class WidgetProvider {
  const WidgetProvider({
    required this.id,
    required this.label,
    required this.appLabel,
  });

  final String id, label, appLabel;
}

abstract interface class AppWidgets {
  Future<List<WidgetProvider>> listWidgetProviders();
  Future<int?> bindWidget(String itemId, String provider);
  Future<void> pruneWidgets(List<String> itemIds);
}
