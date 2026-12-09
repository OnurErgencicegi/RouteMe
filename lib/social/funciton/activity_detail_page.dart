// lib/social/funciton/activity_detail_page.dart

import 'package:flutter/material.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/social/funciton/activity_card_optimized.dart';
import 'package:routeappyeni/social/funciton/visit_user_profile.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _bgColor = Color(0xFFF4F6F8);
const _cardColor = Color(0xFFFFFFFF);
const _textPrimary = Color(0xFF1C1C1C);

// ─────────────────────────────────────────────────────────────────────────────

class ActivityDetailPage extends StatefulWidget {
  final int activityId;

  const ActivityDetailPage({Key? key, required this.activityId})
      : super(key: key);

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
      // FIX: Tüm feed çekilip client-side arama yerine tek aktivite endpoint'i.
      // ApiProvider.fetchActivityById() backend'de GET /activity/<id> çağırır.
      // Eğer bu endpoint henüz yoksa backend'e eklenmeli; geçici olarak
      // offset=0 limit=1 + id filtresi de kullanılabilir.
      final activity = await _apiProvider.fetchActivityById(widget.activityId);

      if (activity == null) {
        setState(() {
          _errorMessage = 'Gönderi bulunamadı.';
          _isLoading = false;
        });
        return;
      }

      setState(() {
        _activity = activity;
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
    if (nickName.isEmpty || nickName == 'Unknown') return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => VisitProfileScreen(nickName: nickName),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgColor,
      appBar: AppBar(
        title: const Text(
          'Gönderi Detayı',
          style: TextStyle(
            color: _textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 16,
          ),
        ),
        backgroundColor: _cardColor,
        foregroundColor: _textPrimary,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: const Color(0xFFEDEBE6)),
        ),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: _teal));
    }

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: Colors.red.shade300),
            const SizedBox(height: 16),
            Text(
              _errorMessage!,
              style: const TextStyle(fontSize: 16),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _loadActivity,
              icon: const Icon(Icons.refresh),
              label: const Text('Tekrar Dene'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _teal,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
      );
    }

    if (_activity == null) {
      return const Center(child: Text('Gönderi bulunamadı.'));
    }

    return RefreshIndicator(
      onRefresh: _loadActivity,
      color: _teal,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Padding(
          padding: const EdgeInsets.all(8.0),
          child: ActivityCardOptimized(
            activity: _activity!,
            onUserTap: () => _navigateToUserProfile(_activity!.nickName),
            onDeleted: () {
              // ← YENİ
              if (!mounted) return;
              Navigator.of(context).pop(); // detail sayfasını kapat
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Gönderi silindi'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
