import 'package:flutter/material.dart';

import '../../../../app/services/account_switcher.dart';
import '../../../../app/services/saved_accounts.dart';
import 'profile_widgets.dart';

/// Contas guardadas neste aparelho, na tela de login: um toque volta para a
/// conta sem digitar a senha (enquanto a sessão dela for válida).
class SavedAccountsStrip extends StatefulWidget {
  const SavedAccountsStrip({
    super.key,
    required this.onNeedsLogin,
    this.enabled = true,
  });

  /// Conta sem sessão guardada: o login preenche o e-mail dela.
  final ValueChanged<SavedAccount> onNeedsLogin;
  final bool enabled;

  @override
  State<SavedAccountsStrip> createState() => _SavedAccountsStripState();
}

class _SavedAccountsStripState extends State<SavedAccountsStrip> {
  @override
  void initState() {
    super.initState();
    SavedAccounts.instance.load();
  }

  Future<void> _open(SavedAccount account) async {
    final result = await AccountSwitcher.switchTo(account);
    if (result == AccountSwitchResult.needsLogin && mounted) {
      widget.onNeedsLogin(account);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: SavedAccounts.instance,
      builder: (context, _) {
        final accounts = SavedAccounts.instance.accounts;
        if (accounts.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            key: const ValueKey('login-saved-accounts'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Contas neste aparelho',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.7),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final account in accounts)
                      Padding(
                        padding: const EdgeInsets.only(right: 14),
                        child: InkWell(
                          key: ValueKey('login-saved-account-${account.key}'),
                          borderRadius: BorderRadius.circular(12),
                          onTap: widget.enabled ? () => _open(account) : null,
                          child: SizedBox(
                            width: 64,
                            child: Column(
                              children: [
                                ProfileAvatar(
                                  name: account.displayName,
                                  avatarUrl: account.avatarUrl,
                                  size: 52,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  account.displayName.split(' ').first,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
