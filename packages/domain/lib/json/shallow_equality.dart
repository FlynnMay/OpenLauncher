import 'package:collection/collection.dart';

bool mapsEqual(Map<Object?, Object?>? a, Map<Object?, Object?>? b) =>
    const MapEquality<Object?, Object?>().equals(a, b);

bool listsEqual(List<Object?>? a, List<Object?>? b) =>
    const ListEquality<Object?>().equals(a, b);
