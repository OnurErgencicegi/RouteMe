class RouteModel {
  final int routeId;
  final String routeName;

  // Rota özeti — sunucu göndermiyorsa (eski sürüm) null / boş kalır.
  final int? stopCount;
  final int? visitedCount;
  final List<bool> stopsVisited;
  final List<String> stopPhotos;
  final String nextStop;

  RouteModel({
    required this.routeId,
    required this.routeName,
    this.stopCount,
    this.visitedCount,
    this.stopsVisited = const [],
    this.stopPhotos = const [],
    this.nextStop = '',
  });

  factory RouteModel.fromJson(Map<String, dynamic> json) {
    int? asInt(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
    return RouteModel(
      routeId: json['route_id'] is int
          ? json['route_id']
          : int.parse(json['route_id'].toString()),
      routeName: json['route_name'] ?? 'Adsız rota',
      stopCount: asInt(json['stop_count']),
      visitedCount: asInt(json['visited_count']),
      stopsVisited: (json['stops_visited'] as List? ?? const [])
          .map((e) => e == true)
          .toList(),
      stopPhotos: (json['stop_photos'] as List? ?? const [])
          .map((e) => '${e ?? ''}')
          .toList(),
      nextStop: '${json['next_stop'] ?? ''}',
    );
  }

  /// Rota sekmesinin beklediği sözlük. Alan adları sunucudakiyle aynıdır;
  /// başkasının profili aynı sözlüğü doğrudan sunucu yanıtından alır.
  Map<String, dynamic> toMap() => {
        'route_id': routeId,
        'route_name': routeName,
        if (stopCount != null) 'stop_count': stopCount,
        if (visitedCount != null) 'visited_count': visitedCount,
        'stops_visited': stopsVisited,
        'stop_photos': stopPhotos,
        'next_stop': nextStop,
      };
}
