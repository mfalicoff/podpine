import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/backend/podcast_backend.dart';
import '../../core/metadata_sanitizer.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../providers.dart';
import '../details/podcast_detail_screen.dart';
import '../shared/artwork.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  List<RemotePodcast> _results = const [];
  String _provider = 'podcast_index';
  bool _loading = false;
  bool _showingCache = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _controller.text.trim();
    if (query.isEmpty || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
      _showingCache = false;
    });
    final app = ref.read(appControllerProvider);
    final cached = await app.searchCachedPodcasts(query);
    if (mounted && cached.isNotEmpty) {
      setState(() {
        _results = cached;
        _showingCache = true;
      });
    }
    try {
      final results = await app.searchPodcasts(query, provider: _provider);
      if (mounted) {
        setState(() {
          _results = results;
          _showingCache = false;
        });
      }
    } catch (exception) {
      if (mounted) {
        setState(() {
          _error = cached.isEmpty
              ? exception.toString()
              : context.l10n.offlineSavedSearch;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Text(
              context.l10n.discover,
              style: Theme.of(context).textTheme.displaySmall,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    style: Theme.of(context).textTheme.titleLarge,
                    controller: _controller,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _search(),
                    decoration: InputDecoration(
                      hintText: context.l10n.searchPodcasts,
                      prefixIcon: const Icon(Icons.search_rounded),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                  ),
                  tooltip: context.l10n.search,
                  onPressed: _loading ? null : _search,
                  icon: const Icon(Icons.arrow_forward_rounded),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
            child: DropdownButtonFormField<String>(
              initialValue: _provider,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: context.l10n.searchProvider,
                isDense: true,
              ),
              items: [
                DropdownMenuItem(
                  value: 'podcast_index',
                  child: Text(context.l10n.podcastIndex),
                ),
                DropdownMenuItem(
                  value: 'itunes',
                  child: Text(context.l10n.itunes),
                ),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() => _provider = value);
                if (_controller.text.trim().isNotEmpty) _search();
              },
            ),
          ),
          if (_loading || _showingCache)
            const LinearProgressIndicator(minHeight: 2),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          Expanded(child: _content()),
        ],
      ),
    );
  }

  Widget _content() {
    if (_controller.text.trim().isEmpty && _results.isEmpty) {
      return SingleChildScrollView(
        child: EmptyState(
          icon: Icons.travel_explore_rounded,
          title: context.l10n.findSomething,
          body: context.l10n.searchBody,
        ),
      );
    }
    if (_loading && _results.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_results.isEmpty) {
      return SingleChildScrollView(
        child: EmptyState(
          icon: Icons.search_off_rounded,
          title: context.l10n.noPodcastsFound,
          body: context.l10n.tryDifferentSearch,
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 28),
      itemCount: _results.length,
      itemBuilder: (context, index) {
        final podcast = _results[index];
        final author = MetadataSanitizer.plainText(podcast.author);
        final title = MetadataSanitizer.plainText(podcast.title);
        final tokens = PodpineTokens.of(context);
        return InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => PodcastDetailScreen(podcast: podcast),
            ),
          ),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 20),
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: tokens.rule)),
            ),
            child: Row(
              children: [
                Artwork(
                  id: podcast.podcastIndexId,
                  title: podcast.title,
                  url: podcast.artworkUrl,
                  size: 64,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title.isEmpty ? context.l10n.untitledPodcast : title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (author.isNotEmpty) author,
                          if (podcast.episodeCount > 0)
                            context.l10n.episodeCount(podcast.episodeCount),
                        ].join(' — ').toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.mono(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
