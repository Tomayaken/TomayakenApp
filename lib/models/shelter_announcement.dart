class ShelterAnnouncement {
  const ShelterAnnouncement({
    required this.id,
    required this.title,
    required this.body,
    required this.publishedAt,
    this.expiresAt,
    this.isImportant = false,
  });

  final String id;
  final String title;
  final String body;
  final DateTime publishedAt;
  final DateTime? expiresAt;
  final bool isImportant;

  factory ShelterAnnouncement.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final title = json['title'];
    final body = json['body'];
    final publishedAtValue = json['publishedAt'];
    final expiresAtValue = json['expiresAt'];
    final priority = json['priority'];
    if (id is! String ||
        id.trim().isEmpty ||
        title is! String ||
        title.trim().isEmpty ||
        body is! String ||
        body.trim().isEmpty ||
        publishedAtValue is! String) {
      throw const FormatException('Invalid shelter announcement');
    }
    final publishedAt = DateTime.tryParse(publishedAtValue);
    final expiresAt = switch (expiresAtValue) {
      null => null,
      String value => DateTime.tryParse(value),
      _ => throw const FormatException('Invalid announcement expiry'),
    };
    if (publishedAt == null ||
        (expiresAtValue != null && expiresAt == null) ||
        (json['isImportant'] != null && json['isImportant'] is! bool) ||
        (priority != null && priority is! String)) {
      throw const FormatException('Invalid shelter announcement');
    }
    return ShelterAnnouncement(
      id: id,
      title: title,
      body: body,
      publishedAt: publishedAt,
      expiresAt: expiresAt,
      isImportant:
          json['isImportant'] == true ||
          priority == 'important' ||
          priority == 'urgent',
    );
  }
}
