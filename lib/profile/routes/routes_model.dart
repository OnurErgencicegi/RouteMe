class RouteModel {
  final int routeId;
  final String routeName;

  RouteModel({
    required this.routeId,
    required this.routeName,
  });

  factory RouteModel.fromJson(Map<String, dynamic> json) {
    return RouteModel(
      routeId: json['route_id'] is int
          ? json['route_id']
          : int.parse(json['route_id'].toString()),
      routeName: json['route_name'] ?? 'Unnamed Route',
    );
  }
}
