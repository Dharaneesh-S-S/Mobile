import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:on_audio_query/on_audio_query.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../providers/music_library_provider.dart';
import '../providers/music_player_provider.dart';
import 'music_web_view.dart';

class MusicDashboardScreen extends ConsumerStatefulWidget {
  const MusicDashboardScreen({super.key});

  @override
  ConsumerState<MusicDashboardScreen> createState() =>
      _MusicDashboardScreenState();
}

class _MusicDashboardScreenState extends ConsumerState<MusicDashboardScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _favoritesOnly = false;
  bool _mixedOrder = false;
  bool _autoPlayOnNextLoad = false;
  String? _lastAutoPlayedFolder;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _formatDuration(int? durationMs) {
    if (durationMs == null || durationMs <= 0) return '0:00';
    final d = Duration(milliseconds: durationMs);
    final mins = d.inMinutes;
    final secs = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  String _formatClock(Duration d) {
    final total = d.inSeconds;
    if (total <= 0) return '0:00';
    final mins = total ~/ 60;
    final secs = (total % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  Future<void> _pickFolder() async {
    _autoPlayOnNextLoad = true;
    await ref.read(musicFolderStateProvider.notifier).pickFolder();
  }

  Future<void> _toggleFavorite(SongModel song) async {
    final db = ref.read(databaseProvider);
    final meta = await db.musicDao.getMetadata(song.data);
    final isFav = meta?.isFavorite ?? false;
    await db.musicDao.toggleFavorite(song.data, !isFav);
    ref.invalidate(favoriteSongsProvider);
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return Theme(
        data: AppTheme.darkTheme,
        child: const Scaffold(
          backgroundColor: AppColors.canvasBase,
          body: SafeArea(
            child: AuraBeatMusicWebView(),
          ),
        ),
      );
    }

    final folderState = ref.watch(musicFolderStateProvider);
    final songsAsync = ref.watch(songsProvider);
    final favoritesAsync = ref.watch(favoriteSongsProvider);
    final currentSong = ref.watch(currentSongProvider);
    final playerState = ref.watch(playerStateProvider).valueOrNull;
    final position = ref.watch(positionProvider).valueOrNull ?? Duration.zero;
    final searchQuery = ref.watch(musicSearchQueryProvider);
    final controller = ref.read(musicPlaybackControllerProvider);

    final folderPath = folderState.folderPath;
    final allSongs = songsAsync.valueOrNull ?? [];
    final favSongs = favoritesAsync.valueOrNull ?? [];
    final favPaths = favSongs.map((s) => s.data).toSet();

    // Auto-start playing when a folder is newly selected and songs load
    if (_autoPlayOnNextLoad &&
        folderPath != null &&
        allSongs.isNotEmpty &&
        _lastAutoPlayedFolder != folderPath) {
      _autoPlayOnNextLoad = false;
      _lastAutoPlayedFolder = folderPath;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          controller.playAll(allSongs, shuffle: _mixedOrder);
        }
      });
    }

    return Theme(
      data: AppTheme.darkTheme,
      child: Scaffold(
        backgroundColor: AppColors.canvasBase,
        body: SafeArea(
          child: folderPath == null
              ? _buildEmptyFolderPicker(folderState.isScanning)
              : _buildFolderPlayer(
                  folderPath: folderPath,
                  allSongs: allSongs,
                  favPaths: favPaths,
                  isScanning: folderState.isScanning || songsAsync.isLoading,
                  searchQuery: searchQuery,
                  currentSong: currentSong,
                  isPlaying: playerState?.playing ?? false,
                  position: position,
                  controller: controller,
                ),
        ),
      ),
    );
  }

  Widget _buildEmptyFolderPicker(bool isScanning) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 400),
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: AppColors.canvasSurface,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: AppColors.glassBorderGlow),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: AppColors.glowTealPrimary.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.glassBorderActive),
                ),
                child: isScanning
                    ? const Padding(
                        padding: EdgeInsets.all(18),
                        child: CircularProgressIndicator(
                          color: AppColors.glowTealPrimary,
                          strokeWidth: 2.5,
                        ),
                      )
                    : const Icon(
                        Icons.folder_open_rounded,
                        color: AppColors.glowTealPrimary,
                        size: 34,
                      ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Select Music Folder',
                style: TextStyle(
                  color: AppColors.textWhiteHeading,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Choose a folder from your local storage. Songs in that folder will start playing automatically, and the folder stays saved until you change it.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textTealBody,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: isScanning ? null : _pickFolder,
                  icon: const Icon(Icons.folder_open_rounded, size: 18),
                  label: Text(isScanning ? 'Scanning Folder...' : 'Choose Folder'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFolderPlayer({
    required String folderPath,
    required List<SongModel> allSongs,
    required Set<String> favPaths,
    required bool isScanning,
    required String searchQuery,
    required SongModel? currentSong,
    required bool isPlaying,
    required Duration position,
    required MusicPlaybackController controller,
  }) {
    final folderName = folderPath.split(Platform.pathSeparator).where((s) => s.isNotEmpty).lastOrNull ?? 'Music Folder';

    final filteredSongs = allSongs.where((s) {
      if (_favoritesOnly && !favPaths.contains(s.data)) return false;
      if (searchQuery.trim().isEmpty) return true;
      final q = searchQuery.trim().toLowerCase();
      return s.title.toLowerCase().contains(q) ||
          (s.artist ?? '').toLowerCase().contains(q) ||
          s.data.toLowerCase().contains(q);
    }).toList();

    final songDuration = Duration(milliseconds: currentSong?.duration ?? 0);
    final maxSec = songDuration.inSeconds > 0 ? songDuration.inSeconds.toDouble() : 1.0;
    final curSec = position.inSeconds.toDouble().clamp(0.0, maxSec);

    return Column(
      children: [
        // Top Header: Folder + Change Folder + Search + Filter & Order
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: const BoxDecoration(
            color: AppColors.canvasSurface,
            border: Border(
              bottom: BorderSide(color: AppColors.glassBorderFaint),
            ),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppColors.glowTealPrimary.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.glassBorderGlow),
                    ),
                    child: const Icon(Icons.music_note_rounded, color: AppColors.glowTealPrimary, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          folderName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textWhiteHeading,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '${allSongs.length} ${allSongs.length == 1 ? 'song' : 'songs'}',
                          style: const TextStyle(
                            color: AppColors.textTealBody,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _pickFolder,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.glowTealPrimary,
                      side: const BorderSide(color: AppColors.glassBorderGlow),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    icon: const Icon(Icons.drive_file_move_outline, size: 16),
                    label: const Text('Change Folder', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _searchController,
                style: const TextStyle(color: AppColors.textWhiteHeading, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Search songs in this folder...',
                  prefixIcon: const Icon(Icons.search, size: 18, color: AppColors.textTealMuted),
                  suffixIcon: searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            ref.read(musicSearchQueryProvider.notifier).state = '';
                          },
                        )
                      : null,
                  isDense: true,
                ),
                onChanged: (v) => ref.read(musicSearchQueryProvider.notifier).state = v,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  ChoiceChip(
                    label: Text('All (${allSongs.length})'),
                    selected: !_favoritesOnly,
                    onSelected: (_) => setState(() => _favoritesOnly = false),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    avatar: Icon(
                      Icons.favorite_rounded,
                      size: 14,
                      color: _favoritesOnly ? const Color(0xFF030707) : AppColors.accentRose,
                    ),
                    label: Text('Favorites (${favPaths.length})'),
                    selected: _favoritesOnly,
                    onSelected: (_) => setState(() => _favoritesOnly = true),
                  ),
                  const Spacer(),
                  ActionChip(
                    avatar: Icon(
                      _mixedOrder ? Icons.shuffle_rounded : Icons.format_list_numbered_rounded,
                      size: 15,
                      color: _mixedOrder ? AppColors.glowTealPrimary : AppColors.textTealBody,
                    ),
                    label: Text(
                      _mixedOrder ? 'Mixed' : 'In Order',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: _mixedOrder ? AppColors.glowTealPrimary : AppColors.textTealBody,
                      ),
                    ),
                    onPressed: () {
                      final next = !_mixedOrder;
                      setState(() => _mixedOrder = next);
                      controller.setMixedOrder(next, allSongs);
                    },
                  ),
                ],
              ),
            ],
          ),
        ),

        // Scrollable Song List
        Expanded(
          child: isScanning && allSongs.isEmpty
              ? const Center(
                  child: CircularProgressIndicator(color: AppColors.glowTealPrimary),
                )
              : filteredSongs.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          _favoritesOnly
                              ? 'No favorite songs yet. Tap the heart icon on any song.'
                              : 'No songs found in this folder.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.textTealMuted, fontSize: 13),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      itemCount: filteredSongs.length,
                      itemBuilder: (context, index) {
                        final song = filteredSongs[index];
                        final isActive = currentSong?.id == song.id;
                        final isFav = favPaths.contains(song.data);

                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            color: isActive ? AppColors.canvasElevated : AppColors.canvasSurface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isActive ? AppColors.glassBorderActive : AppColors.glassBorderFaint,
                            ),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                            leading: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: isActive ? AppColors.glowTealPrimary : AppColors.canvasElevated,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Center(
                                child: isActive && isPlaying
                                    ? const Icon(Icons.pause_rounded, color: Color(0xFF030707), size: 20)
                                    : Text(
                                        '${index + 1}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                          color: isActive ? const Color(0xFF030707) : AppColors.textTealBody,
                                        ),
                                      ),
                              ),
                            ),
                            title: Text(
                              song.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isActive ? AppColors.glowTealPrimary : AppColors.textWhiteHeading,
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                            subtitle: Text(
                              '${song.artist ?? 'Unknown Artist'} · ${_formatDuration(song.duration)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: AppColors.textTealBody, fontSize: 11),
                            ),
                            trailing: IconButton(
                              icon: Icon(
                                isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                color: isFav ? AppColors.accentRose : AppColors.textTealMuted,
                                size: 20,
                              ),
                              onPressed: () => _toggleFavorite(song),
                            ),
                            onTap: () => controller.playSong(song, filteredSongs, index: index),
                          ),
                        );
                      },
                    ),
        ),

        // Bottom Player Controls (Seek anywhere in the middle, Prev, Play/Pause, Next, Order)
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
            color: AppColors.canvasSurface,
            border: Border(
              top: BorderSide(color: AppColors.glassBorderGlow),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          currentSong?.title ?? 'Tap any song to play',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textWhiteHeading,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          currentSong?.artist ?? folderName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.textTealBody, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  if (currentSong != null)
                    IconButton(
                      icon: Icon(
                        favPaths.contains(currentSong.data)
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        color: favPaths.contains(currentSong.data)
                            ? AppColors.accentRose
                            : AppColors.textTealMuted,
                      ),
                      onPressed: () => _toggleFavorite(currentSong),
                    ),
                ],
              ),
              Row(
                children: [
                  Text(
                    _formatClock(position),
                    style: const TextStyle(fontSize: 10, color: AppColors.textTealBody),
                  ),
                  Expanded(
                    child: Slider(
                      value: curSec,
                      min: 0,
                      max: maxSec,
                      activeColor: AppColors.glowTealPrimary,
                      inactiveColor: AppColors.canvasElevated,
                      onChanged: currentSong == null
                          ? null
                          : (val) => controller.seek(Duration(seconds: val.round())),
                    ),
                  ),
                  Text(
                    _formatClock(songDuration),
                    style: const TextStyle(fontSize: 10, color: AppColors.textTealBody),
                  ),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    icon: Icon(
                      _mixedOrder ? Icons.shuffle_rounded : Icons.format_list_numbered_rounded,
                      color: _mixedOrder ? AppColors.glowTealPrimary : AppColors.textTealBody,
                    ),
                    tooltip: _mixedOrder ? 'Mixed Order' : 'In Order',
                    onPressed: () {
                      final next = !_mixedOrder;
                      setState(() => _mixedOrder = next);
                      controller.setMixedOrder(next, allSongs);
                    },
                  ),
                  const SizedBox(width: 12),
                  IconButton(
                    icon: const Icon(Icons.skip_previous_rounded, size: 30, color: AppColors.textWhiteHeading),
                    onPressed: controller.seekToPrevious,
                  ),
                  const SizedBox(width: 12),
                  Container(
                    decoration: const BoxDecoration(
                      color: AppColors.glowTealPrimary,
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      icon: Icon(
                        isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        color: const Color(0xFF030707),
                        size: 28,
                      ),
                      onPressed: () {
                        if (currentSong == null && allSongs.isNotEmpty) {
                          controller.playAll(allSongs, shuffle: _mixedOrder);
                        } else {
                          controller.togglePlayPause();
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  IconButton(
                    icon: const Icon(Icons.skip_next_rounded, size: 30, color: AppColors.textWhiteHeading),
                    onPressed: controller.seekToNext,
                  ),
                  const SizedBox(width: 44),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
