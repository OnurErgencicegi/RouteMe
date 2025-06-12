import 'package:flutter/material.dart';
import '../map+directions/map/map.dart';

Widget buildRoutesTab(
  BuildContext context,
  List<Map<String, dynamic>> routes,
) {
  final screenWidth = MediaQuery.of(context).size.width;

  return Scaffold(
    backgroundColor: Colors.white,
    body: SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Başlık
            const Text(
              "Routes:",
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: Colors.deepPurple,
              ),
            ),
            const SizedBox(height: 20),
            // Liste
            Container(
              width: screenWidth * 0.85,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.85),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.deepPurple, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.deepPurple.withOpacity(0.2),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  )
                ],
              ),
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                separatorBuilder: (_, __) => const Divider(),
                itemCount: routes.length,
                itemBuilder: (context, index) {
                  final route = routes[index];
                  return GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => MapScreen(
                            routeId: route['route_id'],
                          ),
                        ),
                      );
                    },
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: Colors.deepPurple.withOpacity(0.1),
                      ),
                      child: ListTile(
                        leading:
                            const Icon(Icons.route, color: Colors.deepPurple),
                        title: Text(
                          route['route_name'] ?? 'Unnamed Route',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        trailing:
                            const Icon(Icons.play_arrow, color: Colors.green),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    ),
  );
}

Widget buildActivitiesTab(
  BuildContext context,
  List<Map<String, dynamic>> activities,
) {
  if (activities.isEmpty) {
    return const Center(child: Text("No recent activities."));
  }

  final screenWidth = MediaQuery.of(context).size.width;

  return ListView.builder(
    padding: const EdgeInsets.all(8),
    itemCount: activities.length,
    itemBuilder: (context, index) {
      final activity = activities[index];

      return Card(
        margin: const EdgeInsets.symmetric(vertical: 8),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      activity['name'] ?? 'Unknown Location',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: (activity['imageUrl'] != null &&
                            activity['imageUrl'].toString().isNotEmpty)
                        ? Image.network(
                            activity['imageUrl'],
                            width: 60,
                            height: 60,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) =>
                                const Icon(Icons.broken_image, size: 60),
                          )
                        : const Icon(Icons.image_not_supported, size: 60),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (activity['postCaption'] != null &&
                  activity['postCaption'].toString().isNotEmpty)
                Text(
                  activity['postCaption'],
                  style: const TextStyle(
                    fontStyle: FontStyle.italic,
                    color: Colors.grey,
                    fontSize: 14,
                  ),
                ),
              if (activity['postImage'] != null &&
                  activity['postImage'].toString().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      activity['postImage'],
                      width: screenWidth,
                      height: 200,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) =>
                          const Icon(Icons.broken_image, size: 200),
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              Text(
                'Visited at: ${activity['created_at']}',
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ],
          ),
        ),
      );
    },
  );
}
