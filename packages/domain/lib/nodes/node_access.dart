enum NodeAccess {
  private('Private'),

  protected('Protected'),

  public('Public');

  const NodeAccess(this.label);

  final String label;

  static NodeAccess named(Object? name, NodeAccess otherwise) =>
      NodeAccess.values.asNameMap()[name] ?? otherwise;
}
