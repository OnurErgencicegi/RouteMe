// lib/widgets/account_gate.dart
import 'package:flutter/material.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/auth/logout.dart';

class AccountGate extends StatelessWidget {
  final Widget child;
  const AccountGate({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AccountStatus>(
      valueListenable: accountStatusNotifier,
      builder: (context, status, _) {
        if (status == AccountStatus.ok) return child;
        return _AccountBlockedScreen(status: status);
      },
    );
  }
}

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
        // 876000h → kalıcı ban demek
        final isPermanent = dt.year > DateTime.now().year + 50;
        formattedUntil = isPermanent
            ? 'Kalıcı olarak'
            : '${dt.day}.${dt.month}.${dt.year} tarihine kadar';
      } catch (_) {}
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF7F5F2),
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
                      if (context.mounted) await globalLogout(context);
                      // Manuel navigation yok — auth listener devralır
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
