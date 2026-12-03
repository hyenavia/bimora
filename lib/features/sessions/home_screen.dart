import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/session_utils.dart';
import '../../core/strings.dart';
import '../../data/models/guidance_session.dart';
import '../../data/repositories/session_repository.dart';
import '../../shared/widgets/bimora_components.dart';
import 'pending_revisions_screen.dart';
import 'session_detail_screen.dart';
import 'settings_screen.dart';
import 'widgets/guidance_session_card.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({
    super.key,
    required this.isWebReader,
    this.mobileSettingsContent,
  });

  final bool isWebReader;
  final Widget? mobileSettingsContent;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _searchCtrl = TextEditingController();
  int _mobileNavIndex = 0;
  String _searchQuery = '';
  String _dosenFilter = BimoraStrings.allFilter;
  String _babFilter = BimoraStrings.allFilter;
  String? _selectedWebSessionId;
  bool _webShowRevisions = false;
  bool _webShowSettings = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _openNewSessionMenu(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: BimoraColors.ivory,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        side: BorderSide(color: BimoraColors.ink, width: 2),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                BimoraStrings.newSessionButton,
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                'Pilih cara memulai catatan:',
                style: Theme.of(sheetContext).textTheme.bodyMedium?.copyWith(
                      color: BimoraColors.textSecondary,
                    ),
              ),
              const SizedBox(height: 16),
              BimoraButton(
                label: 'Rekam Audio',
                icon: Icons.mic_none_outlined,
                expand: true,
                onPressed: () {
                  Navigator.pop(sheetContext);
                  context.push('/session/record');
                },
              ),
              const SizedBox(height: 10),
              BimoraButton(
                label: 'Impor File Audio',
                icon: Icons.audio_file_outlined,
                color: BimoraColors.lemon,
                foregroundColor: BimoraColors.ink,
                expand: true,
                onPressed: () {
                  Navigator.pop(sheetContext);
                  context.push('/session/import');
                },
              ),
              const SizedBox(height: 10),
              BimoraButton(
                label: 'Catat Teks Saja',
                icon: Icons.edit_note_outlined,
                color: BimoraColors.white,
                foregroundColor: BimoraColors.ink,
                expand: true,
                onPressed: () {
                  Navigator.pop(sheetContext);
                  context.push('/session/new');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openSession(BuildContext context, String sessionId, bool isWideWeb) {
    if (isWideWeb) {
      setState(() {
        _selectedWebSessionId = sessionId;
        _webShowRevisions = false;
        _webShowSettings = false;
      });
    } else {
      context.push('/session/$sessionId');
    }
  }

  Widget _buildSessionListPane({
    required BuildContext context,
    required AsyncValue<List<GuidanceSession>> sessionsAsync,
    required bool isWideWeb,
  }) {
    return sessionsAsync.when(
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: CircularProgressIndicator(),
        ),
      ),
      error: (err, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: BimoraEmptyState(
          title: BimoraStrings.loadErrorTitle,
          description: err.toString(),
          icon: Icons.cloud_off_outlined,
          color: BimoraColors.coral,
          action: BimoraButton(
            label: BimoraStrings.retryButton,
            compact: true,
            onPressed: () => ref.invalidate(sessionsStreamProvider),
          ),
        ),
      ),
      data: (sessions) {
        final dosenOptions = [
          BimoraStrings.allFilter,
          ...extractDistinctDosen(sessions),
        ];
        final babOptions = [
          BimoraStrings.allFilter,
          ...extractDistinctBab(sessions),
        ];

        final effectiveDosen = dosenOptions.contains(_dosenFilter)
            ? _dosenFilter
            : BimoraStrings.allFilter;
        final effectiveBab = babOptions.contains(_babFilter)
            ? _babFilter
            : BimoraStrings.allFilter;

        final filtered = filterSessions(
          sessions,
          query: _searchQuery,
          dosenFilter: effectiveDosen,
          babFilter: effectiveBab,
        );

        final pendingCount =
            collectAllRevisions(sessions, pendingOnly: true).length;

        return ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            14,
            16,
            widget.isWebReader ? 24 : 96,
          ),
          children: [
            BimoraCard(
              key: const Key('pending_revisions_banner'),
              color:
                  pendingCount > 0 ? BimoraColors.lemon : BimoraColors.mint,
              onTap: () {
                if (isWideWeb) {
                  setState(() {
                    _webShowRevisions = true;
                    _webShowSettings = false;
                  });
                } else {
                  setState(() => _mobileNavIndex = 1);
                }
              },
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          pendingCount > 0
                              ? BimoraStrings.pendingRevisionsHeader
                              : BimoraStrings.allRevisionsDoneHeader,
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          pendingCount > 0
                              ? '$pendingCount item aktif lintas sesi'
                              : BimoraStrings.allRevisionsDoneDesc,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.chevron_right,
                    color: BimoraColors.ink,
                    size: 26,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('sessions_search_field'),
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: BimoraStrings.searchHint,
                prefixIcon:
                    const Icon(Icons.search, color: BimoraColors.ink),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        tooltip: 'Hapus pencarian',
                        icon: const Icon(Icons.close, color: BimoraColors.ink),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
              ),
              onChanged: (value) => setState(() => _searchQuery = value),
            ),
            if (dosenOptions.length > 1) ...[
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final d in dosenOptions) ...[
                      BimoraFilterChip(
                        label: d,
                        selected: effectiveDosen == d,
                        onSelected: () => setState(() => _dosenFilter = d),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
            ],
            if (babOptions.length > 1) ...[
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final b in babOptions) ...[
                      BimoraFilterChip(
                        label: b,
                        selected: effectiveBab == b,
                        onSelected: () => setState(() => _babFilter = b),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (sessions.isEmpty)
              BimoraEmptyState(
                title: BimoraStrings.emptySessionsTitle,
                description: BimoraStrings.emptySessionsDesc,
                action: widget.isWebReader
                    ? null
                    : BimoraButton(
                        label: BimoraStrings.newSessionButton,
                        icon: Icons.add,
                        onPressed: () => _openNewSessionMenu(context),
                      ),
              )
            else if (filtered.isEmpty)
              BimoraEmptyState(
                title: BimoraStrings.emptySearchTitle,
                description: BimoraStrings.emptySearchDesc,
                icon: Icons.search_off_outlined,
                action: BimoraButton(
                  label: 'Reset Filter',
                  compact: true,
                  color: BimoraColors.white,
                  foregroundColor: BimoraColors.ink,
                  onPressed: () {
                    _searchCtrl.clear();
                    setState(() {
                      _searchQuery = '';
                      _dosenFilter = BimoraStrings.allFilter;
                      _babFilter = BimoraStrings.allFilter;
                    });
                  },
                ),
              )
            else
              for (final session in filtered) ...[
                GuidanceSessionCard(
                  session: session,
                  selected: isWideWeb &&
                      !_webShowRevisions &&
                      !_webShowSettings &&
                      (_selectedWebSessionId ?? filtered.first.id) ==
                          session.id,
                  showAudioBadge: !widget.isWebReader,
                  onTap: () => _openSession(context, session.id, isWideWeb),
                ),
                const SizedBox(height: 12),
              ],
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final sessionsAsync = ref.watch(sessionsStreamProvider);
    final sessions = sessionsAsync.asData?.value ?? const <GuidanceSession>[];
    final pendingCount =
        collectAllRevisions(sessions, pendingOnly: true).length;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWideWeb = widget.isWebReader && constraints.maxWidth >= 840;

        if (isWideWeb) {
          final activeId = _selectedWebSessionId ??
              (sessions.isNotEmpty ? sessions.first.id : null);
          final selectedSession = activeId == null
              ? null
              : sessions.where((s) => s.id == activeId).firstOrNull;

          return Scaffold(
            appBar: AppBar(
              title: const BimoraLogo(compact: true),
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: BimoraButton(
                    label: BimoraStrings.navSettings,
                    icon: Icons.settings_outlined,
                    compact: true,
                    color: _webShowSettings
                        ? BimoraColors.lemon
                        : BimoraColors.white,
                    foregroundColor: BimoraColors.ink,
                    onPressed: () => setState(() {
                      _webShowSettings = !_webShowSettings;
                      _webShowRevisions = false;
                    }),
                  ),
                ),
              ],
              bottom: const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child:
                    Divider(height: 2, thickness: 2, color: BimoraColors.ink),
              ),
            ),
            body: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 390,
                  child: _buildSessionListPane(
                    context: context,
                    sessionsAsync: sessionsAsync,
                    isWideWeb: true,
                  ),
                ),
                const VerticalDivider(
                  width: 2,
                  thickness: 2,
                  color: BimoraColors.ink,
                ),
                Expanded(
                  child: Container(
                    color: BimoraColors.white,
                    child: _webShowSettings
                        ? const SettingsContent(isWebReader: true)
                        : _webShowRevisions
                            ? PendingRevisionsContent(
                                sessions: sessions,
                                onOpenSession: (id) =>
                                    _openSession(context, id, true),
                              )
                            : selectedSession != null
                                ? SessionDetailContent(
                                    key: ValueKey(selectedSession.id),
                                    session: selectedSession,
                                    isWebReader: true,
                                  )
                                : const Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(24),
                                      child: BimoraEmptyState(
                                        title: 'Pilih catatan',
                                        description:
                                            'Pilih salah satu catatan di panel kiri untuk membaca ringkasan, transkrip, dan tindak lanjut.',
                                        color: BimoraColors.lavenderMist,
                                      ),
                                    ),
                                  ),
                  ),
                ),
              ],
            ),
          );
        }

        // Mobile and narrow web layout
        final Widget body;
        if (_mobileNavIndex == 1) {
          body = PendingRevisionsContent(
            sessions: sessions,
            onOpenSession: (id) => context.push('/session/$id'),
          );
        } else if (_mobileNavIndex == 2) {
          body = (!widget.isWebReader && widget.mobileSettingsContent != null)
              ? widget.mobileSettingsContent!
              : SettingsContent(isWebReader: widget.isWebReader);
        } else {
          body = _buildSessionListPane(
            context: context,
            sessionsAsync: sessionsAsync,
            isWideWeb: false,
          );
        }

        return Scaffold(
          appBar: AppBar(
            title: const BimoraLogo(compact: true),
            actions: [
              if (widget.isWebReader)
                const Padding(
                  padding: EdgeInsets.only(right: 14),
                  child: Center(
                    child: BimoraTagBadge(
                      label: 'WEB PEMBACA',
                      backgroundColor: BimoraColors.lavenderMist,
                    ),
                  ),
                ),
            ],
            bottom: const PreferredSize(
              preferredSize: Size.fromHeight(2),
              child: Divider(height: 2, thickness: 2, color: BimoraColors.ink),
            ),
          ),
          body: body,
          floatingActionButton: (!widget.isWebReader && _mobileNavIndex == 0)
              ? BimoraButton(
                  key: const Key('add_session_fab'),
                  label: BimoraStrings.newSessionButton,
                  icon: Icons.add,
                  onPressed: () => _openNewSessionMenu(context),
                )
              : null,
          bottomNavigationBar: Container(
            decoration: const BoxDecoration(
              color: BimoraColors.white,
              border: Border(
                top: BorderSide(color: BimoraColors.ink, width: 2),
              ),
            ),
            child: NavigationBar(
              backgroundColor: BimoraColors.white,
              indicatorColor: BimoraColors.lavender,
              selectedIndex: _mobileNavIndex,
              onDestinationSelected: (i) => setState(() => _mobileNavIndex = i),
              destinations: [
                const NavigationDestination(
                  icon: Icon(Icons.book_outlined, color: BimoraColors.ink),
                  selectedIcon: Icon(Icons.book, color: BimoraColors.ink),
                  label: BimoraStrings.navHome,
                ),
                NavigationDestination(
                  icon: Badge(
                    isLabelVisible: pendingCount > 0,
                    label: Text('$pendingCount'),
                    child: const Icon(
                      Icons.checklist_outlined,
                      color: BimoraColors.ink,
                    ),
                  ),
                  selectedIcon: Badge(
                    isLabelVisible: pendingCount > 0,
                    label: Text('$pendingCount'),
                    child: const Icon(Icons.checklist, color: BimoraColors.ink),
                  ),
                  label: BimoraStrings.navRevisions,
                ),
                const NavigationDestination(
                  icon: Icon(Icons.settings_outlined, color: BimoraColors.ink),
                  selectedIcon: Icon(Icons.settings, color: BimoraColors.ink),
                  label: BimoraStrings.navSettings,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
