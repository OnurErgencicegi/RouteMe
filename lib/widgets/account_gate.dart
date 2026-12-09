// lib/widgets/account_gate.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:routeappyeni/startup_splash.dart';
import 'package:routeappyeni/auth/login.dart';
import 'package:routeappyeni/auth/guest.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/auth/logout.dart';
import 'package:routeappyeni/auth/exceptions.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:routeappyeni/main.dart';

class AccountGate extends StatefulWidget {
  final Widget child;
  const AccountGate({super.key, required this.child});

  @override
  State<AccountGate> createState() => _AccountGateState();
}

class _AccountGateState extends State<AccountGate> {
  bool _deactivated = false;
  bool _deletionPending = false;
  DateTime? _deletionDate;
  bool _checking = true;
  bool _isReactivating = false;
  StreamSubscription<AuthState>? _authSub;

  @override
  void initState() {
    super.initState();
    _checkStatus();

    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      if (data.event == AuthChangeEvent.signedIn) {
        accountStatusNotifier.reset();
        if (mounted) {
          setState(() {
            _deactivated = false;
            _deletionPending = false;
            _deletionDate = null;
            _checking = true;
          });
        }
        _checkStatus();
      }
    });
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  Future<void> _checkStatus() async {
    try {
      if (isGuest) return; // misafirin hesap durumu yok
      final profile = await ApiProvider().getUserProfile();

      // deleted_at kontrolü — silme bekleniyor mu?
      final deletedAtRaw = profile?['deleted_at'];
      if (deletedAtRaw != null) {
        final deletedAt = DateTime.tryParse(deletedAtRaw.toString())?.toLocal();
        if (deletedAt != null && mounted) {
          setState(() {
            _deletionPending = true;
            _deletionDate = deletedAt;
            _checking = false;
          });
          return;
        }
      }
    } on DeactivatedAccountException {
      if (mounted) {
        setState(() => _deactivated = true);
      }
    } catch (_) {
      // Network vb. hatalar uygulama içinde handle edilir
    } finally {
      if (mounted) {
        setState(() => _checking = false);
      }
    }
  }

  Future<void> _reactivate() async {
    setState(() => _isReactivating = true);
    try {
      final ok = await ApiProvider().reactivateAccount();
      if (!ok || !mounted) return;

      accountStatusNotifier.reset();

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => const AccountGate(child: HomeScreen()),
        ),
        (route) => false,
      );
    } finally {
      if (mounted) setState(() => _isReactivating = false);
    }
  }

  Future<void> _logout() async {
    accountStatusNotifier.reset();
    if (mounted) {
      setState(() {
        _deactivated = false;
        _deletionPending = false;
        _deletionDate = null;
      });
      await globalLogout(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      // Açılış ekranının son hâli: geçişte boş ekran görünmez.
      return const StartupSplash(settled: true);
    }

    if (_deletionPending && _deletionDate != null) {
      return _DeletionPendingScreen(
        deletionDate: _deletionDate!,
        onCancel: _reactivate,
        onLogout: _logout,
        isLoading: _isReactivating,
      );
    }

    if (_deactivated) {
      return _DeactivatedScreen(
        onReactivate: _reactivate,
        onLogout: _logout,
        isLoading: _isReactivating,
      );
    }

    return ValueListenableBuilder<AccountStatus>(
      valueListenable: accountStatusNotifier,
      builder: (context, status, _) {
        if (status == AccountStatus.ok) return widget.child;

        if (status == AccountStatus.deactivated) {
          return _DeactivatedScreen(
            onReactivate: _reactivate,
            onLogout: _logout,
            isLoading: _isReactivating,
          );
        }

        if (status == AccountStatus.deletionPending) {
          final date = accountStatusNotifier.deletionDate;
          if (date != null) {
            return _DeletionPendingScreen(
              deletionDate: date,
              onCancel: _reactivate,
              onLogout: _logout,
              isLoading: _isReactivating,
            );
          }
        }

        return _AccountBlockedScreen(status: status);
      },
    );
  }
}

// ── Silme Bekleniyor Ekranı ───────────────────────────────────────────────────

class _DeletionPendingScreen extends StatefulWidget {
  final DateTime deletionDate;
  final Future<void> Function() onCancel;
  final Future<void> Function() onLogout;
  final bool isLoading;

  const _DeletionPendingScreen({
    required this.deletionDate,
    required this.onCancel,
    required this.onLogout,
    this.isLoading = false,
  });

  @override
  State<_DeletionPendingScreen> createState() => _DeletionPendingScreenState();
}

class _DeletionPendingScreenState extends State<_DeletionPendingScreen> {
  late Timer _timer;
  Duration _remaining = Duration.zero;

  @override
  void initState() {
    super.initState();
    _updateRemaining();
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _updateRemaining(),
    );
  }

  void _updateRemaining() {
    final diff = widget.deletionDate.difference(DateTime.now());
    if (mounted)
      setState(() => _remaining = diff.isNegative ? Duration.zero : diff);
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final days = _remaining.inDays;
    final hours = _remaining.inHours % 24;
    final minutes = _remaining.inMinutes % 60;
    final seconds = _remaining.inSeconds % 60;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('🗑️', style: TextStyle(fontSize: 64)),
              const SizedBox(height: 24),
              const Text(
                'Hesabın Silinmek Üzere',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFD93B3B),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              const Text(
                'Hesap silme talebinde bulundun.\n'
                'Aşağıdaki süre sonunda tüm verilerinden kalıcı olarak silinecek.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: Color(0xFF9B9B9B),
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 32),

              // Countdown
              Container(
                padding:
                    const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
                decoration: BoxDecoration(
                  color: const Color(0xFFD93B3B).withOpacity(0.08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFFD93B3B).withOpacity(0.2),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _CountdownUnit(value: days, label: 'GÜN'),
                    const _CountdownSep(),
                    _CountdownUnit(value: hours, label: 'SAAT'),
                    const _CountdownSep(),
                    _CountdownUnit(value: minutes, label: 'DAK'),
                    const _CountdownSep(),
                    _CountdownUnit(value: seconds, label: 'SN'),
                  ],
                ),
              ),

              const SizedBox(height: 32),
              const Text(
                'Hesabını geri almak istiyorsan aşağıdaki butona bas.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Color(0xFF9B9B9B)),
              ),
              const SizedBox(height: 20),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: widget.isLoading ? null : widget.onCancel,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2BAE9A),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: widget.isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text(
                          'Silme İşlemini İptal Et',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: widget.isLoading ? null : widget.onLogout,
                  child: const Text(
                    'Çıkış Yap',
                    style: TextStyle(fontSize: 14, color: Color(0xFF9B9B9B)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CountdownUnit extends StatelessWidget {
  final int value;
  final String label;

  const _CountdownUnit({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value.toString().padLeft(2, '0'),
          style: const TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w800,
            color: Color(0xFFD93B3B),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 9,
            color: Color(0xFF9B9B9B),
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
          ),
        ),
      ],
    );
  }
}

class _CountdownSep extends StatelessWidget {
  const _CountdownSep();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(bottom: 16, left: 6, right: 6),
      child: Text(
        ':',
        style: TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w800,
          color: Color(0xFFD93B3B),
        ),
      ),
    );
  }
}

// ── Dondurulmuş Hesap Ekranı ──────────────────────────────────────────────────

class _DeactivatedScreen extends StatelessWidget {
  final Future<void> Function() onReactivate;
  final Future<void> Function() onLogout;
  final bool isLoading;

  const _DeactivatedScreen({
    required this.onReactivate,
    required this.onLogout,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('❄️', style: TextStyle(fontSize: 64)),
              const SizedBox(height: 24),
              const Text(
                'Hesabın Donduruldu',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1C1C1C),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Hesabın ve içeriklerin geçici olarak gizlendi.\n'
                'İstediğin zaman tekrar aktif edebilirsin.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: Color(0xFF9B9B9B),
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 40),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: isLoading ? null : onReactivate,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2BAE9A),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text(
                          'Hesabı Aktif Et',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: isLoading ? null : onLogout,
                  child: const Text(
                    'Çıkış Yap',
                    style: TextStyle(fontSize: 14, color: Color(0xFF9B9B9B)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Banned / Deleted Ekranı ───────────────────────────────────────────────────

class _AccountBlockedScreen extends StatelessWidget {
  final AccountStatus status;
  const _AccountBlockedScreen({required this.status});

  @override
  Widget build(BuildContext context) {
    final isBanned = status == AccountStatus.banned;
    final until = accountStatusNotifier.bannedUntil;

    String formattedUntil = '';
    if (until != null) {
      try {
        final dt = DateTime.parse(until).toLocal();
        final isPermanent = dt.year > DateTime.now().year + 50;
        formattedUntil = isPermanent
            ? 'Kalıcı olarak'
            : '${dt.day}.${dt.month}.${dt.year} tarihine kadar';
      } catch (_) {}
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: isBanned
                        ? const Color(0xFFFFEBEE)
                        : const Color(0xFFF3E5F5),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isBanned ? Icons.gavel_rounded : Icons.no_accounts_rounded,
                    size: 44,
                    color: isBanned
                        ? const Color(0xFFE53935)
                        : const Color(0xFF7C3AED),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  isBanned ? 'Hesabın Askıya Alındı' : 'Hesap Bulunamadı',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1C1C1C),
                    letterSpacing: -0.4,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  isBanned
                      ? formattedUntil.isNotEmpty
                          ? '$formattedUntil hesabın askıya alınmış durumda. Topluluk kurallarına aykırı bir davranış tespit edildi.'
                          : 'Hesabın askıya alınmış durumda. Topluluk kurallarına aykırı bir davranış tespit edildi.'
                      : 'Bu hesap kaldırılmış. Daha fazla bilgi için destek ekibimize ulaşabilirsin.',
                  style: const TextStyle(
                    fontSize: 15,
                    color: Color(0xFF9B9B9B),
                    height: 1.55,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 36),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () async {
                      accountStatusNotifier.reset();
                      if (context.mounted) {
                        await globalLogout(context);
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1C1C1C),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Çıkış Yap',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
