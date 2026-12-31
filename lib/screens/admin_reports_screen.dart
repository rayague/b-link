import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/moderation_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ui/components.dart';
import '../widgets/ui/glass.dart';

/// Écran admin : profils signalés, avec masquage / rétablissement.
class AdminReportsScreen extends StatefulWidget {
  const AdminReportsScreen({super.key});

  @override
  State<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<AdminReportsScreen> {
  final _service = ModerationService();
  late Future<List<ReportGroup>> _groups = _service.reportGroups();

  static const _reasons = {'spam', 'inappropriate', 'fake', 'minor', 'other'};

  void _reload() => setState(() => _groups = _service.reportGroups());

  Future<void> _run(Future<void> Function() action, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    final failed = AppLocalizations.of(context).translate('actionFailed');
    try {
      await action();
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      debugPrint('❌ Modération: $e');
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final padding = AppScaffold.pagePadding(context);
    return AppScaffold(
      title: Text(l10n.translate('reports')),
      body: RefreshIndicator(
        edgeOffset: padding.top,
        onRefresh: () async {
          _reload();
          await _groups;
        },
        child: FutureBuilder<List<ReportGroup>>(
          future: _groups,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final groups = snap.data ?? const <ReportGroup>[];
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: padding,
              children: [
                if (snap.hasError)
                  NoticeCard(
                      icon: Icons.error_outline_rounded,
                      text: l10n.translate('actionFailed'),
                      tone: Tone.danger)
                else if (groups.isEmpty)
                  GlassCard(
                    child: EmptyState(
                        icon: Icons.verified_outlined,
                        title: l10n.translate('noPendingReports')),
                  ),
                for (final g in groups) ...[
                  _card(g),
                  const SizedBox(height: Space.s),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _card(ReportGroup g) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final (label, tone) = switch (g.hidden) {
      true => (l10n.translate('reportStatusHidden'), Tone.danger),
      false => (l10n.translate('reportStatusRestored'), Tone.primary),
      null => (l10n.translate('reportStatusVisible'), Tone.accent),
    };
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(g.displayName ?? g.reportedUid,
                    style: t.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ),
              Pill(label, tone: tone),
            ],
          ),
          const SizedBox(height: Space.xs),
          Text(
            '${l10n.plural('reportedBy', g.reporterCount)} · '
            '${g.reasons.entries.map((e) => '${_reasons.contains(e.key) ? l10n.translate('reason_${e.key}') : e.key} ×${e.value}').join(', ')}',
            style: t.bodyMedium,
          ),
          SelectableText(g.reportedUid,
              style: t.bodySmall?.copyWith(fontFamily: 'monospace')),
          const SizedBox(height: Space.s),
          Wrap(
            spacing: Space.s,
            children: [
              if (g.hidden != true)
                FilledButton.tonal(
                  onPressed: () => _run(() => _service.hide(g.reportedUid),
                      l10n.translate('profileHiddenDone')),
                  child: Text(l10n.translate('hideProfile')),
                ),
              if (g.hidden == true)
                FilledButton.tonal(
                  onPressed: () => _run(
                      () => _service.restore(g.reportedUid),
                      l10n.translate('profileRestoredDone')),
                  child: Text(l10n.translate('restoreProfile')),
                ),
              TextButton(
                onPressed: () => _run(
                    () => _service.dismissReports(g.reportedUid),
                    l10n.translate('reportsDismissedDone')),
                child: Text(l10n.translate('dismissReports')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
