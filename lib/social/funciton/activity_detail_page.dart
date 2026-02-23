// lib/social/funciton/activity_detail_page.dart

import 'package:flutter/material.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/social/funciton/activity_card_optimized.dart';
import 'package:routeappyeni/social/funciton/visit_user_profile.dart';

/// 🎯 Tek bir activity'yi detaylı gösteren sayfa
/// Bildirimlerden veya paylaşımlardan erişilebilir
class ActivityDetailPage extends StatefulWidget {
  final int activityId;

  const ActivityDetailPage({
    Key? key,
    required this.activityId,
  }) : super(key: key);

  @override
  State<ActivityDetailPage> createState() => _ActivityDetailPageState();
}

class _ActivityDetailPageState extends State<ActivityDetailPage> {
  final ApiProvider _apiProvider = ApiProvider();

  bool _isLoading = true;
  ActivityModel? _activity;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadActivity();
  }

  Future<void> _loadActivity() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // Explore feed'den tüm aktiviteleri çek ve bu ID'ye sahip olanı bul
      final activities = await _apiProvider.fetchExploreFeed();

      final foundActivity = activities.firstWhere(
        (a) => a.id == widget.activityId,
        orElse: () => ActivityModel(
          id: 0,
          nickName: '',
          pfpImageUrl: '',
          placeName: '',
          postImage: '',
          postCaption: '',
          createdAt: '',
          likesCount: 0,
          isLikedByMe: false,
          comments: [],
          placeImageUrl: '',
        ),
      );

      if (foundActivity.id == 0) {
        setState(() {
          _errorMessage = 'Activity bulunamadı';
          _isLoading = false;
        });
        return;
      }

      setState(() {
        _activity = foundActivity;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('❌ [ACTIVITY DETAIL] Load error: $e');
      setState(() {
        _errorMessage = 'Yükleme hatası: $e';
        _isLoading = false;
      });
    }
  }

  void _navigateToUserProfile(String nickName) {
    if (nickName.isEmpty || nickName == 'Unknown') {
      debugPrint('⚠️ [ACTIVITY DETAIL] Invalid nickname');
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => VisitProfileScreen(nickName: nickName),
      ),
    );
  }

  Future<void> _handleRefresh() async {
    await _loadActivity();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gönderi Detayı'),
        backgroundColor: Colors.blue.shade600,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: 64,
              color: Colors.red.shade300,
            ),
            const SizedBox(height: 16),
            Text(
              _errorMessage!,
              style: const TextStyle(fontSize: 16),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _handleRefresh,
              icon: const Icon(Icons.refresh),
              label: const Text('Tekrar Dene'),
            ),
          ],
        ),
      );
    }

    if (_activity == null) {
      return const Center(
        child: Text('Activity bulunamadı'),
      );
    }

    return RefreshIndicator(
      onRefresh: _handleRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Padding(
          padding: const EdgeInsets.all(8.0),
          child: ActivityCardOptimized(
            activity: _activity!,
            onUserTap: () {
              _navigateToUserProfile(_activity!.nickName);
            },
          ),
        ),
      ),
    );
  }
}
