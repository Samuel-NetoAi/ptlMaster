import 'package:flutter/material.dart';

import 'app_bottom_sheet.dart';

Future<void> showAddChannelModal(BuildContext context) async {
  final channel = await showAppBottomSheet<String>(
    context,
    (_) => const AppBottomSheetShell(
      header: _AddChannelHeader(),
      body: _AddChannelBody(),
    ),
  );

  if (channel != null && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('“$channel” foi adicionado à sua solicitação.')),
    );
  }
}

class _AddChannelHeader extends StatelessWidget {
  const _AddChannelHeader();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Adicionar canal',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          'Digite o nome ou o número do canal que você procura.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    );
  }
}

class _AddChannelBody extends StatefulWidget {
  const _AddChannelBody();

  @override
  State<_AddChannelBody> createState() => _AddChannelBodyState();
}

class _AddChannelBodyState extends State<_AddChannelBody> {
  final _channelController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _channelController.dispose();
    super.dispose();
  }

  void _submit() {
    final channel = _channelController.text.trim();
    if (channel.isEmpty) {
      setState(() => _error = 'Informe o nome ou o número do canal.');
      return;
    }
    Navigator.of(context).pop(channel);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('add-channel-field'),
            controller: _channelController,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            decoration: InputDecoration(
              labelText: 'Nome ou número do canal',
              hintText: 'Ex.: Canal Cultura ou 32',
              prefixIcon: const Icon(Icons.search_rounded),
              errorText: _error,
            ),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            key: const ValueKey('add-channel-submit'),
            onPressed: _submit,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Adicionar'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
