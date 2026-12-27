enum PackType {
  node({'id'}),
  field({'extends', 'type', 'label'}),
  source({'url'}),
  generator({'from'}),
  prefab({'id'}),
  screen({'id'});

  const PackType(this.ownKeys);

  final Set<String> ownKeys;
}
