import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../../data/models/response/short_detail_response.dart';
import '../../../../provider/shorts_provider.dart';
import '../../../widget/content_details_kit.dart';

/// Cast and Crew of a Mini Series on its detail page, styled like the Movie
/// and Series detail pages (circular avatar, name, role).
///
/// Members come from the existing cast API for this series' ID (the records
/// Add / Edit Mini Series save, with image and role), split into Cast and
/// Crew by the series' `crewList`; names saved only on the series itself are
/// shown too. Reloads whenever the page's series detail is reloaded (e.g.
/// after Edit Mini Series), so it never shows outdated members.
class MiniSeriesCastCrewSection extends StatefulWidget {
  const MiniSeriesCastCrewSection({super.key, required this.detail});

  final ShortDetailModel detail;

  @override
  State<MiniSeriesCastCrewSection> createState() =>
      _MiniSeriesCastCrewSectionState();
}

class _MiniSeriesCastCrewSectionState extends State<MiniSeriesCastCrewSection> {
  List<Map<String, dynamic>>? _records;
  bool _loading = true;
  bool _failed = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didUpdateWidget(MiniSeriesCastCrewSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A reloaded detail (new object) or another series: fetch again.
    if (!identical(oldWidget.detail, widget.detail)) _load();
  }

  Future<void> _load() async {
    final id = widget.detail.id;
    final request = ++_request;
    if (id == null || id <= 0) {
      setState(() {
        _records = null;
        _loading = false;
        _failed = true;
      });
      return;
    }
    setState(() {
      _loading = true;
      _failed = false;
    });
    final records =
        await context.read<ShortProvider>().loadShortCastRecords(id);
    // Ignore a slower answer for an earlier request / another series.
    if (!mounted || request != _request) return;
    setState(() {
      _records = records;
      _loading = false;
      _failed = records == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final members = ShortProvider.castCrewForDisplay(
      records: _records,
      castNames: widget.detail.castList,
      crewNames: widget.detail.crewList,
    );
    return DetailsSection(
      key: const Key('miniSeriesCastCrew'),
      theme: theme,
      title: "Cast & Crew",
      icon: Icons.groups_2_outlined,
      trailing: _loading
          ? SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: theme.primaryColor),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_failed && !_loading)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded,
                      size: 18, color: theme.colorScheme.error),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      members.cast.isEmpty && members.crew.isEmpty
                          ? "Cast and crew could not be loaded."
                          : "Cast and crew details could not be loaded; showing saved names only.",
                      style: TextStyle(
                          color: theme.canvasColor.withValues(alpha: 0.75),
                          fontSize: 13),
                    ),
                  ),
                  TextButton(onPressed: _load, child: const Text("Retry")),
                ],
              ),
            ),
          LayoutBuilder(builder: (context, constraints) {
            final cast = _group(theme,
                key: const Key('miniSeriesCast'),
                title: "Cast",
                icon: Icons.theater_comedy_outlined,
                members: members.cast,
                empty: "No cast members added.");
            final crew = _group(theme,
                key: const Key('miniSeriesCrew'),
                title: "Crew",
                icon: Icons.movie_creation_outlined,
                members: members.crew,
                empty: "No crew members added.");
            // Cast and Crew side by side on wide screens, stacked otherwise.
            if (constraints.maxWidth >= 760) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: cast),
                  const SizedBox(width: 16),
                  Expanded(child: crew),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [cast, const SizedBox(height: 14), crew],
            );
          }),
        ],
      ),
    );
  }

  Widget _group(
    ThemeData theme, {
    required Key key,
    required String title,
    required IconData icon,
    required List<Map<String, String>> members,
    required String empty,
  }) {
    return Container(
      key: key,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.canvasColor.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.canvasColor.withValues(alpha: 0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: theme.primaryColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  members.isEmpty ? title : "$title (${members.length})",
                  style: TextStyle(
                    color: theme.canvasColor,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (members.isEmpty)
            Text(
              _loading ? "Loading..." : empty,
              style: TextStyle(
                  color: theme.canvasColor.withValues(alpha: 0.6),
                  fontSize: 13),
            )
          else
            LayoutBuilder(builder: (context, constraints) {
              const gap = 10.0;
              final width = constraints.maxWidth;
              final columns = width >= 560 ? 3 : (width >= 340 ? 2 : 1);
              final tileWidth = (width - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (var i = 0; i < members.length; i++)
                    SizedBox(
                      width: tileWidth,
                      child: _member(theme, members[i], i),
                    ),
                ],
              );
            }),
        ],
      ),
    );
  }

  Widget _member(ThemeData theme, Map<String, String> m, int index) {
    final name = (m['name'] ?? '').trim();
    final role = (m['role'] ?? '').trim();
    final image = (m['image'] ?? '').trim();
    final description = (m['description'] ?? '').trim();
    final initials = Text(
      _initials(name),
      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
    );
    final tile = Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.canvasColor.withValues(alpha: 0.06)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: _avatarColor(index),
            child: image.isEmpty
                ? initials
                : ClipOval(
                    child: Image.network(
                      image,
                      width: 44,
                      height: 44,
                      fit: BoxFit.cover,
                      // Missing/broken image: same initials fallback.
                      errorBuilder: (_, __, ___) => initials,
                    ),
                  ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: theme.canvasColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (role.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    role,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: theme.canvasColor.withValues(alpha: 0.6),
                        fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
    return description.isEmpty
        ? tile
        : Tooltip(message: description, child: tile);
  }

  static String _initials(String input) {
    final parts =
        input.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  /// Same avatar palette as the Movie and Series detail pages.
  static Color _avatarColor(int index) {
    const palette = [
      Color(0xFF2F80ED),
      Color(0xFF9B51E0),
      Color(0xFF27AE60),
      Color(0xFFF2994A),
      Color(0xFFEB5757),
      Color(0xFF56CCF2),
    ];
    return palette[index % palette.length];
  }
}
