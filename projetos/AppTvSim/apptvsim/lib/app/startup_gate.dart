import 'dart:async';
import 'package:flutter/material.dart';

/// Monta uma tela imediatamente, antes de acessar armazenamento/plugins.
class StartupGate extends StatefulWidget {
  const StartupGate({
    required this.initialize,
    required this.appBuilder,
    super.key,
  });
  final Future<void> Function() initialize;
  final Widget Function() appBuilder;
  @override
  State<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<StartupGate> {
  bool _running = false;
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    // Permite desenhar a primeira tela antes de iniciar os serviços.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_initialize());
    });
  }

  Future<void> _initialize() async {
    if (_running) return;
    setState(() {
      _running = true;
      _failed = false;
    });
    try {
      await widget.initialize();
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) return widget.appBuilder();
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(),
      home: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: _failed
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.refresh_rounded,
                          color: Colors.white,
                          size: 44,
                        ),
                        const SizedBox(height: 20),
                        const Text(
                          'Não foi possível abrir o aplicativo.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Tente novamente. Seus dados não serão apagados.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: _running ? null : _initialize,
                          child: const Text('Tentar novamente'),
                        ),
                      ],
                    )
                  : const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: Color(0xFF18C98B)),
                        SizedBox(height: 20),
                        Text('Abrindo TV Sim…'),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
