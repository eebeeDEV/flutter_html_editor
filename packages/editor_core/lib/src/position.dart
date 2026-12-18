/// A caret position: an offset (in UTF-16 code units) inside a block.
final class DocPosition {
  const DocPosition(this.blockId, this.offset);

  final String blockId;
  final int offset;

  DocPosition copyWith({String? blockId, int? offset}) =>
      DocPosition(blockId ?? this.blockId, offset ?? this.offset);

  @override
  bool operator ==(Object other) =>
      other is DocPosition &&
      other.blockId == blockId &&
      other.offset == offset;

  @override
  int get hashCode => Object.hash(blockId, offset);

  @override
  String toString() => '$blockId:$offset';
}

/// A selection between [base] (where it started) and [extent] (where the
/// caret is). The two may be in either order; use `Document.ordered` to get
/// start and end.
final class DocSelection {
  const DocSelection({required this.base, required this.extent});

  const DocSelection.collapsed(DocPosition position)
    : base = position,
      extent = position;

  final DocPosition base;
  final DocPosition extent;

  bool get isCollapsed => base == extent;

  @override
  bool operator ==(Object other) =>
      other is DocSelection && other.base == base && other.extent == extent;

  @override
  int get hashCode => Object.hash(base, extent);

  @override
  String toString() =>
      isCollapsed ? 'DocSelection($extent)' : 'DocSelection($base → $extent)';
}
