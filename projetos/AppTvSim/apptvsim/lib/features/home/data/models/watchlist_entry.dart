import 'content_card.dart';

class WatchlistEntry {
  const WatchlistEntry({
    required this.id,
    required this.contentId,
    required this.addedAt,
    required this.content,
  });

  final String id;
  final String contentId;
  final DateTime? addedAt;
  final ContentCard content;

  factory WatchlistEntry.fromJson(Map<String, dynamic> json) => WatchlistEntry(
    id: json['id'] as String,
    contentId: json['content_id'] as String,
    addedAt: json['added_at'] == null
        ? null
        : DateTime.tryParse(json['added_at'] as String),
    content: ContentCard.fromJson(json['content'] as Map<String, dynamic>),
  );
}
