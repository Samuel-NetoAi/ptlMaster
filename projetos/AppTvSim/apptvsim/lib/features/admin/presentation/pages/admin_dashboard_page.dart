import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/network/api_client.dart';
import '../../../../app/widgets/error_state_view.dart';

class AdminDashboardPage extends StatefulWidget {
  const AdminDashboardPage({super.key});

  static const routeName = '/admin/dashboard';

  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends State<AdminDashboardPage> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await ApiClient.instance.dio.get('/admin/dashboard');
      setState(() {
        _data = response.data['data'] as Map<String, dynamic>;
        _loading = false;
      });
    } on DioException catch (e) {
      setState(() {
        _error = e.response?.statusCode == 403
            ? 'Acesso negado. Somente administradores.'
            : 'Erro ao carregar métricas. Tente novamente.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ───────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 8, 20, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => context.pop(),
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      'Painel Admin',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 22,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _load,
                    icon: const Icon(
                      Icons.refresh_rounded,
                      color: Color(0xFF17C984),
                      size: 22,
                    ),
                    tooltip: 'Atualizar',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),

            // ── Body ─────────────────────────────────────────────────
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFF17C984),
                        strokeWidth: 2.5,
                      ),
                    )
                  : _error != null
                  ? ErrorStateView(
                      message: _error!,
                      icon: Icons.error_outline_rounded,
                      iconColor: theme.colorScheme.error,
                      messageStyle: TextStyle(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 15,
                      ),
                      spacingMessageButton: 20,
                      onRetry: _load,
                    )
                  : _DashboardBody(data: _data!),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Body with metrics ──────────────────────────────────────────────────────

class _DashboardBody extends StatelessWidget {
  const _DashboardBody({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final users = data['users'] as Map<String, dynamic>? ?? {};
    final content = data['content'] as Map<String, dynamic>? ?? {};
    final topContent = (data['top_content'] as List<dynamic>?) ?? [];
    final regChart = (data['registrations_chart'] as List<dynamic>?) ?? [];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      children: [
        // ── Usuários ──────────────────────────────────────────────
        _SectionLabel('Usuários'),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _MetricCard(
                label: 'DAU',
                value: '${users['dau'] ?? 0}',
                icon: Icons.person_outline_rounded,
                accent: const Color(0xFF17C984),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MetricCard(
                label: 'MAU',
                value: '${users['mau'] ?? 0}',
                icon: Icons.people_outline_rounded,
                accent: const Color(0xFF3FA9F5),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _MetricCard(
                label: 'Total de usuários',
                value: '${users['total'] ?? 0}',
                icon: Icons.group_outlined,
                accent: const Color(0xFFC264E8),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MetricCard(
                label: 'Novos (7d)',
                value: '${users['new_last_7d'] ?? 0}',
                icon: Icons.person_add_outlined,
                accent: const Color(0xFFFFB020),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _MetricCard(
          label: 'Novos cadastros (30 dias)',
          value: '${users['new_last_30d'] ?? 0}',
          icon: Icons.calendar_month_outlined,
          accent: const Color(0xFF17C984),
          wide: true,
        ),

        const SizedBox(height: 24),

        // ── Conteúdo ──────────────────────────────────────────────
        _SectionLabel('Conteúdo'),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _MetricCard(
                label: 'Minutos assistidos',
                value: _formatMinutes(
                  content['total_minutes_watched'] as int? ?? 0,
                ),
                icon: Icons.play_circle_outline_rounded,
                accent: const Color(0xFF17C984),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MetricCard(
                label: 'Visualizações',
                value: '${content['total_views'] ?? 0}',
                icon: Icons.visibility_outlined,
                accent: const Color(0xFF3FA9F5),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _MetricCard(
          label: 'Conteúdos publicados',
          value: '${content['total_published'] ?? 0}',
          icon: Icons.movie_outlined,
          accent: const Color(0xFFC264E8),
          wide: true,
        ),

        // ── Cadastros (últimos 30d) ────────────────────────────────
        if (regChart.isNotEmpty) ...[
          const SizedBox(height: 24),
          _SectionLabel('Cadastros — últimos 30 dias'),
          const SizedBox(height: 10),
          _MiniBarChart(points: regChart),
        ],

        // ── Top 10 conteúdos ──────────────────────────────────────
        if (topContent.isNotEmpty) ...[
          const SizedBox(height: 24),
          _SectionLabel('Top 10 — mais visualizados'),
          const SizedBox(height: 10),
          for (var i = 0; i < topContent.length; i++)
            _TopContentTile(
              rank: i + 1,
              item: topContent[i] as Map<String, dynamic>,
            ),
        ],
      ],
    );
  }

  String _formatMinutes(int minutes) {
    if (minutes < 60) return '$minutes min';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}min';
  }
}

// ─── Widgets ────────────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: const TextStyle(
        color: Color(0xFF8A8A8A),
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.1,
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
    this.wide = false,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color accent;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF14171C),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x12FFFFFF)),
      ),
      child: wide
          ? Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: accent, size: 20),
                ),
                const SizedBox(width: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      value,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      label,
                      style: const TextStyle(
                        color: Color(0xFF8A8A8A),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon, color: accent, size: 18),
                ),
                const SizedBox(height: 12),
                Text(
                  value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFF8A8A8A),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
    );
  }
}

class _TopContentTile extends StatelessWidget {
  const _TopContentTile({required this.rank, required this.item});

  final int rank;
  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF14171C),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x0EFFFFFF)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(
              '$rank',
              style: TextStyle(
                color: rank <= 3
                    ? const Color(0xFF17C984)
                    : const Color(0xFF555555),
                fontWeight: FontWeight.w900,
                fontSize: 16,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item['title'] as String? ?? '—',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
                Text(
                  (item['type'] as String? ?? '').toUpperCase(),
                  style: const TextStyle(
                    color: Color(0xFF555555),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '${item['views'] ?? 0} views',
            style: const TextStyle(
              color: Color(0xFF8A8A8A),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniBarChart extends StatelessWidget {
  const _MiniBarChart({required this.points});

  final List<dynamic> points;

  @override
  Widget build(BuildContext context) {
    final counts = points
        .map((p) => ((p as Map)['count'] as int?) ?? 0)
        .toList();
    final max = counts.fold(0, (a, b) => a > b ? a : b);

    return Container(
      height: 80,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF14171C),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x12FFFFFF)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final count in counts)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1),
                child: FractionallySizedBox(
                  heightFactor: max == 0
                      ? 0.05
                      : (count / max).clamp(0.05, 1.0),
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    decoration: BoxDecoration(
                      color: count > 0
                          ? const Color(0xFF17C984)
                          : const Color(0xFF1F2428),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
