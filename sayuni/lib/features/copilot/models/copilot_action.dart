enum CopilotActionType {
  none,
  changeTheme,
  orderProduct,
  searchProduct,
  openHymn,
  openScripture,
  submitPrayer,
  openRadio,
  openAppointments,
  openGiving,
}

class CopilotProductItem {
  final String id;
  final String title;
  final String priceFormatted;
  final int priceTzs;
  final String description;
  final String category;
  final String? coverAsset;
  final bool isAvailable;

  const CopilotProductItem({
    required this.id,
    required this.title,
    required this.priceFormatted,
    required this.priceTzs,
    required this.description,
    required this.category,
    this.coverAsset,
    this.isAvailable = true,
  });

  static const List<CopilotProductItem> churchCatalog = [
    CopilotProductItem(
      id: 'tenzi_hardcover',
      title: 'Tenzi za Rohoni (Toleo Rasmi la Sayuni)',
      priceFormatted: 'TZS 10,000',
      priceTzs: 10000,
      description: 'Tenzi 46 + Nyimbo 78 zenye maneno kamili bila mtandao.',
      category: 'Vitabu vya Nyimbo',
      coverAsset: 'assets/images/church_front.jpg',
    ),
    CopilotProductItem(
      id: 'biblia_suv',
      title: 'Biblia Takatifu (SUV - Kiswahili)',
      priceFormatted: 'TZS 25,000',
      priceTzs: 25000,
      description: 'Agano la Kale na Jipya toleo la Kiswahili cha Umoja (Swahili Union Version), maandishi ya wastani yenye fahirisi.',
      category: 'Biblia',
      coverAsset: 'assets/images/church_front.jpg',
    ),
    CopilotProductItem(
      id: 'ushindi_askofu',
      title: 'Ushindi Kupitia Neno & Maombi',
      priceFormatted: 'TZS 15,000',
      priceTzs: 15000,
      description: 'Kitabu cha kiroho na miongozo ya vita vya kiroho kilichoandikwa na Askofu Mercy James.',
      category: 'Mafundisho ya Kiroho',
      coverAsset: 'assets/images/church_front.jpg',
    ),
    CopilotProductItem(
      id: 'mwongozo_sunday_school',
      title: 'Mwongozo wa Masomo ya Sunday School na Watoto',
      priceFormatted: 'TZS 8,000',
      priceTzs: 8000,
      description: 'Mtaala na hadithi za watoto wa miaka 3-12 kwa ajili ya walimu wa Sunday School na wazazi.',
      category: 'Sunday School',
      coverAsset: 'assets/images/church_front.jpg',
    ),
    CopilotProductItem(
      id: 'kwaya_sayuni_album',
      title: 'Kitabu cha Nyimbo na Masifu ya Kwaya ya Sayuni',
      priceFormatted: 'TZS 12,000',
      priceTzs: 12000,
      description: 'Mashairi na noti za nyimbo za uamsho za Kwaya Kuu ya Sayuni Jerusalem.',
      category: 'Kwaya',
      coverAsset: 'assets/images/church_front.jpg',
    ),
  ];
}

class CopilotMessage {
  final String id;
  final String text;
  final bool isUser;
  final DateTime timestamp;
  final CopilotActionType actionType;
  final Map<String, dynamic> actionData;
  final bool isOffline;
  bool isActionExecuted;

  /// Where an answer came from, when it came from the web.
  ///
  /// Empty for everything else. The copilot used to answer questions about
  /// current events from model memory, which meant it stated a name with total
  /// confidence long after that person had left office. Any answer that rests on
  /// an external fact now arrives with the links it rests on, and the UI shows
  /// them — an answer the member cannot check is how the wrong one survived.
  final List<CopilotSource> sources;

  /// True when the server actually looked this up rather than answering from
  /// what the model already knew.
  final bool isGrounded;

  CopilotMessage({
    required this.id,
    required this.text,
    required this.isUser,
    required this.timestamp,
    this.actionType = CopilotActionType.none,
    this.actionData = const {},
    this.isOffline = false,
    this.isActionExecuted = false,
    this.sources = const [],
    this.isGrounded = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'isUser': isUser,
        'timestamp': timestamp.toIso8601String(),
        'actionType': actionType.name,
        'actionData': actionData,
        'isOffline': isOffline,
        'isActionExecuted': isActionExecuted,
        'sources': sources.map((s) => s.toJson()).toList(),
        'isGrounded': isGrounded,
      };

  factory CopilotMessage.fromJson(Map<String, dynamic> json) {
    CopilotActionType type = CopilotActionType.none;
    try {
      type = CopilotActionType.values.byName(json['actionType'] ?? 'none');
    } catch (_) {}

    return CopilotMessage(
      id: json['id'] ?? '',
      text: json['text'] ?? '',
      isUser: json['isUser'] ?? false,
      timestamp: DateTime.tryParse(json['timestamp'] ?? '') ?? DateTime.now(),
      actionType: type,
      actionData: Map<String, dynamic>.from(json['actionData'] ?? {}),
      isOffline: json['isOffline'] ?? false,
      isActionExecuted: json['isActionExecuted'] ?? false,
      sources: (json['sources'] as List?)
              ?.whereType<Map>()
              .map((m) => CopilotSource.fromJson(Map<String, dynamic>.from(m)))
              .toList() ??
          const [],
      isGrounded: json['isGrounded'] ?? false,
    );
  }
}

/// A page the copilot's answer was drawn from.
class CopilotSource {
  final String title;
  final String url;

  const CopilotSource({required this.title, required this.url});

  /// Hostname shown to the user. A long URL is unreadable in a chat bubble, and
  /// the host is what tells them whether to trust it.
  String get host {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return url;
    return uri.host.replaceFirst(RegExp(r'^www\.'), '');
  }

  factory CopilotSource.fromJson(Map<String, dynamic> json) => CopilotSource(
        title: (json['title'] ?? '').toString(),
        url: (json['url'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {'title': title, 'url': url};
}
