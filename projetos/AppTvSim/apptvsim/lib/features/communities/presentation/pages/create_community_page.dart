import 'package:flutter/material.dart';

import 'package:apptvsim/app/theme/app_theme.dart';

import '../../data/community_repository.dart';
import '../../data/models/community.dart';
import '../../../auth/data/auth_repository.dart';
import 'community_detail_page.dart';

/// Formulário de criação de comunidade (Issue 107). Ao criar com sucesso,
/// substitui a própria rota pelo detalhe da comunidade recém-criada.
class CreateCommunityPage extends StatefulWidget {
  const CreateCommunityPage({super.key});

  @override
  State<CreateCommunityPage> createState() => _CreateCommunityPageState();
}

class _CreateCommunityPageState extends State<CreateCommunityPage> {
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  CommunityVisibility _visibility = CommunityVisibility.public;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Dê um nome pra sua comunidade.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final description = _descriptionController.text.trim();
      final community = await CommunityRepository.instance.create(
        name: name,
        description: description.isEmpty ? null : description,
        visibility: _visibility,
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => CommunityDetailPage(communityId: community.id),
        ),
        result: true,
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = 'Não foi possível criar a comunidade.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  icon: const Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                Text(
                  'Criar comunidade',
                  style: theme.textTheme.headlineMedium?.copyWith(fontSize: 22),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const Text(
              'Nome',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                hintText: 'Ex.: Fãs de Jerusa Defende',
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Descrição (opcional)',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _descriptionController,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: 'Do que essa comunidade fala?',
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Visibilidade',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            _VisibilityOption(
              icon: Icons.public_rounded,
              title: 'Pública',
              subtitle: 'Qualquer pessoa pode encontrar e entrar direto.',
              selected: _visibility == CommunityVisibility.public,
              onTap: () =>
                  setState(() => _visibility = CommunityVisibility.public),
            ),
            const SizedBox(height: 10),
            _VisibilityOption(
              icon: Icons.lock_rounded,
              title: 'Privada',
              subtitle:
                  'Pedidos de entrada precisam ser aprovados por um admin.',
              selected: _visibility == CommunityVisibility.private,
              onTap: () =>
                  setState(() => _visibility = CommunityVisibility.private),
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Text(
                _error!,
                style: TextStyle(
                  color: theme.colorScheme.error,
                  fontSize: 13.5,
                ),
              ),
            ],
            const SizedBox(height: 28),
            ElevatedButton(
              onPressed: _submitting ? null : _submit,
              child: _submitting
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: AppTheme.onPrimaryAccent,
                      ),
                    )
                  : const Text('Criar comunidade'),
            ),
          ],
        ),
      ),
    );
  }
}

class _VisibilityOption extends StatelessWidget {
  const _VisibilityOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected
          ? theme.colorScheme.primary.withValues(alpha: 0.12)
          : theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? theme.colorScheme.primary.withValues(alpha: 0.6)
                  : Colors.transparent,
              width: 1.4,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                color: selected ? theme.colorScheme.primary : Colors.white70,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.6),
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected ? theme.colorScheme.primary : Colors.white38,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
