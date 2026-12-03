class ContentTag {
  const ContentTag({
    required this.id,
    required this.label,
    required this.slug,
    this.typeFilter,
    this.sortOrder = 0,
  });

  final String id;
  final String label;
  final String slug;
  final String? typeFilter;
  final int sortOrder;

  bool get isAll => typeFilter == null;

  factory ContentTag.fromJson(Map<String, dynamic> json) => ContentTag(
    id: json['id'] as String,
    label: json['label'] as String,
    slug: json['slug'] as String,
    typeFilter: json['type_filter'] as String?,
    sortOrder: json['sort_order'] as int? ?? 0,
  );
}
